#!/usr/bin/env python3
"""Step 8.4 sync-transport acceptance test against the live project.

Proves the exact REST shape the sync engine uses for
`sync_records` (R-006, R-020, D-021): two sessions of one account
(two devices) batch-upsert encrypted records, pull since a
server watermark, propagate an edit and a tombstone, and another
user can neither read nor write them; anonymous clients get
nothing. Ciphertexts here are opaque synthetic strings — the
encryption and conflict rule are proven by the Dart tests
(app/test/sync_engine_test.dart). Synthetic users/invites are
deleted at the end even on failure.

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
import urllib.parse
import urllib.request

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
            try:
                raw = e.read().decode()
            except http.client.IncompleteRead as partial:
                raw = partial.partial.decode(errors="replace")
            try:
                return e.code, json.loads(raw) if raw else None
            except json.JSONDecodeError:
                return e.code, {"raw": raw[:200]}
        except (ConnectionError, TimeoutError, urllib.error.URLError,
                http.client.HTTPException, OSError) as e:
            last_error = e
    raise last_error


def check(name, condition, detail=""):
    print(("PASS " if condition else "FAIL ") + name +
          ("" if condition else f"  {detail}"))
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


def make_user(email, password):
    invite_token = secrets.token_hex(16).upper()
    status, _ = call("POST", "/rest/v1/invites", SERVICE, body={
        "email": email,
        "token_hash": hashlib.sha256(invite_token.encode()).hexdigest()})
    # 409 = a retry after a truncated response already seeded it.
    assert status in (201, 409), f"seed invite {email}: {status}"
    # Admin creation (invite still required by the server trigger);
    # public sign-up would burn the built-in mailer quota (8.2).
    status, payload = call("POST", "/auth/v1/admin/users", SERVICE, body={
        "email": email, "password": password, "email_confirm": True,
        "user_metadata": {"invite_token": invite_token}})
    if status == 422 and payload.get("error_code") == "email_exists":
        # A retry after a truncated response already created it.
        _, listing = call("GET", "/auth/v1/admin/users", SERVICE)
        match = [u for u in listing.get("users", [])
                 if u.get("email") == email]
        assert match, f"create user {email}: {status} {payload}"
        user_id = match[0]["id"]
    else:
        assert status in (200, 201), f"create user {email}: {status} {payload}"
        user_id = payload["id"]
    status, session = call("POST", "/auth/v1/token?grant_type=password",
                           ANON, body={"email": email, "password": password})
    assert status == 200, f"sign in {email}: {status}"
    register_device(user_id, session["access_token"])
    return user_id, session["access_token"]



def record(user_id, collection, rid, marker, version=1, deleted=False):
    return {
        "user_id": user_id,
        "collection": collection,
        "id": rid,
        "ciphertext": json.dumps({"v": 1, "n": "bm9uY2U=", "m": "bWFj",
                                  "c": marker}),
        "client_updated_at": "2026-12-25T10:00:00.000Z",
        "deleted_at": "2026-12-25T10:05:00.000Z" if deleted else None,
        "version": version,
    }


def push(token, rows):
    return call(
        "POST", "/rest/v1/sync_records?on_conflict=user_id,collection,id",
        ANON, token, body=rows,
        prefer="resolution=merge-duplicates,return=minimal")


def pull(token, since=None):
    path = ("/rest/v1/sync_records?select=collection,id,ciphertext,"
            "client_updated_at,deleted_at,version,server_updated_at"
            "&order=server_updated_at.asc&limit=500")
    if since:
        path += "&server_updated_at=gt." + urllib.parse.quote(since)
    return call("GET", path, ANON, token)


def main():
    tag = secrets.token_hex(6)
    email_a = f"sync-a-{tag}@example.com"
    email_b = f"sync-b-{tag}@example.com"
    password = "Synthetic-" + secrets.token_hex(8)
    user_ids = []
    try:
        user_a, token_a1 = make_user(email_a, password)
        user_b, token_b = make_user(email_b, password)
        user_ids = [user_a, user_b]
        # Second device: same account, second session.
        status, session = call(
            "POST", "/auth/v1/token?grant_type=password", ANON,
            body={"email": email_a, "password": password})
        assert status == 200, f"second device sign in: {status}"
        token_a2 = session["access_token"]
        register_device(user_a, token_a2)

        # Device 1 initial upload: one batch, several collections.
        status, _ = push(token_a1, [
            record(user_a, "notes", "11111111-1111-5111-8111-111111111111", "cipher-note-1"),
            record(user_a, "vault_items", "22222222-2222-5222-8222-222222222222", "cipher-vault-1"),
            record(user_a, "bank_transactions", "33333333-3333-5333-8333-333333333333", "cipher-tx-1"),
        ])
        check("device 1 batch upload accepted", status in (200, 201),
              f"status={status}")

        # Device 2 initial pull sees all three, ciphertext only.
        status, rows = pull(token_a2)
        ids = sorted(r["id"] for r in rows) if isinstance(rows, list) else []
        check("device 2 pulls initial upload",
              status == 200 and len(ids) == 3,
              f"status={status} ids={ids}")
        watermark = max(r["server_updated_at"] for r in rows)

        # Device 2 edits + deletes; device 1 pulls only the delta.
        status, _ = push(token_a2, [
            record(user_a, "notes", "11111111-1111-5111-8111-111111111111", "cipher-note-2", version=2),
            record(user_a, "vault_items", "22222222-2222-5222-8222-222222222222", "cipher-tomb",
                   version=2, deleted=True),
        ])
        check("device 2 edit + tombstone accepted",
              status in (200, 201), f"status={status}")
        status, rows = pull(token_a1, since=watermark)
        by_id = {r["id"]: r for r in rows} if isinstance(rows, list) else {}
        check("device 1 delta pull has edit and tombstone only",
              status == 200 and len(by_id) == 2
              and "cipher-note-2" in by_id["11111111-1111-5111-8111-111111111111"]["ciphertext"]
              and by_id["22222222-2222-5222-8222-222222222222"]["deleted_at"] is not None
              and by_id["11111111-1111-5111-8111-111111111111"]["version"] == 2,
              f"status={status} rows={rows}")

        # Re-pull from the new watermark is empty (idempotent).
        watermark = max(r["server_updated_at"] for r in rows)
        status, rows = pull(token_a1, since=watermark)
        check("pull at watermark is empty",
              status == 200 and rows == [], f"status={status} rows={rows}")

        # Phone-only collections are refused by the allow-list.
        status, _ = push(token_a1, [
            record(user_a, "sms_inbox_items", "44444444-4444-5444-8444-444444444444", "cipher-sms")])
        check("raw-SMS collection refused by server allow-list",
              status >= 400, f"status={status}")

        # Another user sees nothing and cannot write into the account.
        status, rows = pull(token_b)
        check("other user cannot read sync records",
              status == 200 and rows == [], f"status={status} rows={rows}")
        status, _ = push(token_b, [
            record(user_a, "notes", "55555555-5555-5555-8555-555555555555", "cipher-evil")])
        check("other user cannot write into owner's records",
              status >= 400, f"status={status}")

        # Anonymous gets nothing.
        status, rows = call("GET", "/rest/v1/sync_records?select=id", ANON)
        check("anonymous cannot read sync records",
              status >= 400 or rows == [], f"status={status} rows={rows}")
    finally:
        for user_id in user_ids:
            call("DELETE", f"/auth/v1/admin/users/{user_id}", SERVICE)
        for email in (email_a, email_b):
            call("DELETE", f"/rest/v1/invites?email=eq.{email}", SERVICE)
        status, rows = call("GET", "/rest/v1/sync_records?select=user_id",
                            SERVICE)
        check("cleanup: no sync records left",
              status == 200 and rows == [], f"status={status} rows={rows}")
        status, rows = call("GET", "/rest/v1/invites?select=email", SERVICE)
        check("cleanup: no invites left", status == 200 and rows == [],
              f"status={status} rows={rows}")
        status, users = call("GET", "/auth/v1/admin/users", SERVICE)
        left = [u for u in users.get("users", [])
                if u.get("email", "").endswith("@example.com")]
        check("cleanup: no synthetic users left", left == [],
              f"left={len(left)}")

    if failures:
        print(f"\n{len(failures)} FAILURES")
        sys.exit(1)
    print("\nALL PASS")


if __name__ == "__main__":
    main()
