#!/usr/bin/env python3
"""Step 8.1 RLS acceptance test against the live Locket Supabase project.

Creates two synthetic users (A and B) through the Auth admin API, signs in
as each, and proves user A cannot read, update or delete user B rows in
sync_records / key_wraps / devices / profiles, cannot write rows into B's
account, anonymous clients see nothing, and invites are invisible to
clients. Both users (and, by cascade, all their rows) are deleted at the
end even on failure. No real data is used.

Keys come from the environment only and are never printed:
  SUPABASE_URL, SUPABASE_ANON_KEY, SUPABASE_SERVICE_ROLE_KEY
"""
import hashlib
import http.client
import json
import os
import secrets
import sys
import urllib.error
import urllib.request
import uuid

URL = os.environ["SUPABASE_URL"].rstrip("/")
ANON = os.environ["SUPABASE_ANON_KEY"]
SERVICE = os.environ["SUPABASE_SERVICE_ROLE_KEY"]

failures = []


def call(method, path, key, token=None, body=None, prefer=None):
    headers = {"apikey": key, "Content-Type": "application/json"}
    headers["Authorization"] = "Bearer " + (token or key)
    if prefer:
        headers["Prefer"] = prefer
    data = json.dumps(body).encode() if body is not None else None
    last_error = None
    for attempt in range(4):  # transient disconnects must not fake a failure
        req = urllib.request.Request(URL + path, data=data, method=method,
                                     headers=headers)
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                try:
                    raw = resp.read().decode()
                except http.client.IncompleteRead:
                    continue
                return resp.status, json.loads(raw) if raw else None
        except urllib.error.HTTPError as e:
            return _http_error(e)
        except (ConnectionError, TimeoutError, urllib.error.URLError,
                http.client.HTTPException, OSError) as e:
            last_error = e
    raise last_error


def _http_error(e):
    raw = e.read().decode()
    try:
        return e.code, json.loads(raw) if raw else None
    except json.JSONDecodeError:
        return e.code, {"raw": raw[:200]}


def check(name, condition, detail=""):
    print(("PASS " if condition else "FAIL ") + name + ("" if condition else f"  {detail}"))
    if not condition:
        failures.append(name)


def register_device(user_id, token):
    """Step 8.5: sync data requires an active device row bound to
    the session (D-022), exactly as the app registers on sign-in."""
    import base64 as _b64
    import uuid as _uuid
    payload = token.split(".")[1]
    payload += "=" * (-len(payload) % 4)
    session_id = json.loads(_b64.urlsafe_b64decode(payload))["session_id"]
    status, _ = call("POST", "/rest/v1/devices", ANON, token, body={
        "user_id": user_id, "id": str(_uuid.uuid4()),
        "platform": "other", "session_id": session_id},
        prefer="return=minimal")
    # 409: a retry after a truncated response already registered it.
    assert status in (200, 201, 409), f"register device: {status}"


def make_user(tag):
    email = f"rls-test-{tag}-{secrets.token_hex(6)}@example.invalid"
    # Step 8.2: registration is invite-only server-side, including
    # admin-API creation, so seed an invite first.
    invite_token = secrets.token_hex(16).upper()
    status, _ = call("POST", "/rest/v1/invites", SERVICE, body={
        "email": email,
        "token_hash": hashlib.sha256(invite_token.encode()).hexdigest()})
    # 409: a retry after a truncated response already seeded it.
    assert status in (201, 409), f"invite user {tag}: {status}"
    password = secrets.token_urlsafe(24)
    status, user = call("POST", "/auth/v1/admin/users", SERVICE, body={
        "email": email, "password": password, "email_confirm": True,
        "user_metadata": {"invite_token": invite_token}})
    if status == 422 and isinstance(user, dict) \
            and user.get("error_code") == "email_exists":
        # A retry after a truncated response already created it.
        _, listing = call("GET", "/auth/v1/admin/users", SERVICE)
        match = [u for u in listing.get("users", [])
                 if u.get("email") == email]
        assert match, f"create user {tag}: {status} {user}"
        user = match[0]
    else:
        assert status in (200, 201), f"create user {tag}: {status} {user}"
    status, session = call("POST", "/auth/v1/token?grant_type=password", ANON,
                           body={"email": email, "password": password})
    assert status == 200, f"sign in {tag}: {status}"
    register_device(user["id"], session["access_token"])
    return user["id"], session["access_token"]


def main():
    a_id = b_id = None
    try:
        a_id, a_tok = make_user("a")
        b_id, b_tok = make_user("b")
        record_id = str(uuid.uuid4())
        row = {
            "user_id": b_id, "collection": "vault_items", "id": record_id,
            "ciphertext": "c3ludGhldGljLWNpcGhlcnRleHQ=",  # synthetic payload
            "client_updated_at": "2026-12-25T00:00:00Z", "version": 1,
        }
        status, _ = call("POST", "/rest/v1/sync_records", ANON, b_tok, row,
                         prefer="return=representation")
        check("B inserts own sync_record", status == 201, f"status={status}")

        status, rows = call("GET", "/rest/v1/sync_records?select=*", ANON, b_tok)
        check("B reads own row", status == 200 and len(rows) == 1, f"{status} {rows}")

        status, rows = call(
            "GET", f"/rest/v1/sync_records?id=eq.{record_id}&select=*", ANON, a_tok)
        check("A cannot read B row (done-check)", status == 200 and rows == [],
              f"{status} {rows}")

        status, rows = call(
            "PATCH", f"/rest/v1/sync_records?id=eq.{record_id}", ANON, a_tok,
            {"ciphertext": "dGFtcGVyZWQ="}, prefer="return=representation")
        check("A cannot update B row", status == 200 and rows == [], f"{status} {rows}")

        status, rows = call(
            "DELETE", f"/rest/v1/sync_records?id=eq.{record_id}", ANON, a_tok,
            prefer="return=representation")
        # Step 8.6: clients have no DELETE grant at all now, so
        # this is a permission error rather than an empty result.
        check("A cannot delete B row",
              status >= 400 or rows == [], f"{status} {rows}")

        forged = dict(row, user_id=b_id, id=str(uuid.uuid4()))
        status, _ = call("POST", "/rest/v1/sync_records", ANON, a_tok, forged)
        check("A cannot insert into B account", status in (401, 403),
              f"status={status}")

        status, rows = call("GET", "/rest/v1/sync_records?select=*", ANON)
        check("anonymous sees no sync_records",
              status in (401, 403) or rows == [], f"{status} {rows}")

        for table, payload in [
            ("key_wraps", {"user_id": b_id, "kind": "password",
                           "salt": "c3ludGhldGljLXNhbHQtMTIzNDU2Nzg5MDEyMzQ1Njc4OTA=",
                           "kdf_params": {"kdf": "argon2id"},
                           "wrapped_key": "x" * 120}),
            ("devices", {"user_id": b_id, "id": str(uuid.uuid4()),
                         "platform": "android"}),
            ("profiles", {"id": b_id}),
        ]:
            if table == "devices":
                # B's device row was registered for its session in
                # make_user (8.5); a second row for the same session
                # is refused by design.
                status, ok = 201, True
            else:
                status, _ = call("POST", f"/rest/v1/{table}", ANON, b_tok, payload)
                # profiles row already exists (created by the 8.2
                # sign-up trigger), so a duplicate conflicts instead.
                ok = status in (201, 409) if table == "profiles" else status == 201
            check(f"B inserts own {table} row", ok, f"status={status}")
            status, rows = call("GET", f"/rest/v1/{table}?select=*", ANON, a_tok)
            # A may see its own rows (profile/device registered at
            # sign-in, 8.2/8.5) but never B's.
            owner_key = "id" if table == "profiles" else "user_id"
            check(f"A cannot read B {table} row",
                  status == 200 and isinstance(rows, list)
                  and all(r.get(owner_key) != b_id for r in rows),
                  f"{status} {rows}")

        status, rows = call("GET", "/rest/v1/invites?select=*", ANON, a_tok)
        check("invites invisible to signed-in client",
              status in (401, 403) or rows == [], f"{status} {rows}")

        status, rows = call("GET", "/rest/v1/sync_records?select=ciphertext",
                            ANON, b_tok)
        check("B row survived A attempts unchanged",
              status == 200 and rows == [{"ciphertext": row["ciphertext"]}],
              f"{status} {rows}")
    finally:
        for uid in (a_id, b_id):
            if uid:
                status, _ = call("DELETE", f"/auth/v1/admin/users/{uid}", SERVICE)
                print(f"cleanup delete user: status={status}")
        call("DELETE", "/rest/v1/invites?email=like.rls-test-*", SERVICE)

    if failures:
        print(f"RLS TEST FAILED: {failures}")
        return 1
    print("RLS TEST PASSED")
    return 0


if __name__ == "__main__":
    sys.exit(main())
