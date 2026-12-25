#!/usr/bin/env python3
"""Step 8.3 key-wrap acceptance test against the live project.

Proves the exact REST shape the app uses for `key_wraps` (R-040):
a signed-in user upserts password + recovery wraps, reads them
back (second-device unlock path), rotates the password wrap
(password change), and another user can neither read nor overwrite
them; anonymous clients get nothing. Wrap payloads here are opaque
synthetic strings — the cryptography itself is proven by the Dart
tests (app/test/sync_crypto_test.dart). Synthetic users/invites
are deleted at the end even on failure.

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
    # 409: a retry after a truncated response already seeded it.
    assert status in (201, 409), f"seed invite {email}: {status}"
    # Admin creation (invite still required by the server trigger);
    # public sign-up would burn the built-in mailer quota (8.2).
    status, payload = call("POST", "/auth/v1/admin/users", SERVICE, body={
        "email": email, "password": password, "email_confirm": True,
        "user_metadata": {"invite_token": invite_token}})
    if status == 422 and payload.get("error_code") == "email_exists":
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


def wrap_row(user_id, kind, marker):
    return {
        "user_id": user_id,
        "kind": kind,
        "salt": "c3ludGhldGljLXNhbHQtdmFsdWU=",
        "kdf_params": {"kdf": "argon2id" if kind == "password"
                       else "hkdf-sha256"},
        "wrapped_key": json.dumps({"v": 1, "n": "bm9uY2U=", "m": "bWFj",
                                   "c": marker}),
    }


def main():
    tag = secrets.token_hex(6)
    email_a = f"keywrap-a-{tag}@example.com"
    email_b = f"keywrap-b-{tag}@example.com"
    password = "Synthetic-" + secrets.token_hex(8) + "9"
    user_ids = []
    try:
        user_a, token_a = make_user(email_a, password)
        user_b, token_b = make_user(email_b, password)
        user_ids = [user_a, user_b]

        # Setup: upload both wraps exactly like the app does.
        for kind in ("password", "recovery"):
            status, _ = call(
                "POST", "/rest/v1/key_wraps?on_conflict=user_id,kind",
                ANON, token_a, body=wrap_row(user_a, kind, f"cipher-{kind}"),
                prefer="resolution=merge-duplicates,return=minimal")
            check(f"owner uploads {kind} wrap", status in (200, 201),
                  f"status={status}")

        # Second device: read wraps back.
        status, rows = call(
            "GET", "/rest/v1/key_wraps?select=kind,salt,kdf_params,wrapped_key",
            ANON, token_a)
        kinds = sorted(r["kind"] for r in rows) if isinstance(rows, list) else []
        check("owner reads both wraps back",
              status == 200 and kinds == ["password", "recovery"],
              f"status={status} kinds={kinds}")

        # Password change: rotate the password wrap in place.
        status, _ = call(
            "POST", "/rest/v1/key_wraps?on_conflict=user_id,kind",
            ANON, token_a, body=wrap_row(user_a, "password", "cipher-rotated"),
            prefer="resolution=merge-duplicates,return=minimal")
        check("owner rotates password wrap", status in (200, 201),
              f"status={status}")
        status, rows = call(
            "GET", "/rest/v1/key_wraps?select=kind,wrapped_key", ANON, token_a)
        rotated = [r for r in rows if r["kind"] == "password"]
        check("rotated wrap replaced, still one row per kind",
              len(rows) == 2 and len(rotated) == 1
              and "cipher-rotated" in rotated[0]["wrapped_key"],
              f"rows={rows}")

        # Another user sees nothing and cannot overwrite.
        status, rows = call("GET", "/rest/v1/key_wraps?select=kind",
                            ANON, token_b)
        check("other user cannot read wraps",
              status == 200 and rows == [], f"status={status} rows={rows}")
        status, _ = call(
            "POST", "/rest/v1/key_wraps?on_conflict=user_id,kind",
            ANON, token_b, body=wrap_row(user_a, "password", "cipher-evil"),
            prefer="resolution=merge-duplicates,return=minimal")
        check("other user cannot write into owner's wraps",
              status >= 400, f"status={status}")
        status, rows = call(
            "GET", "/rest/v1/key_wraps?select=wrapped_key&kind=eq.password",
            ANON, token_a)
        check("owner wrap unchanged after attack attempt",
              status == 200 and "cipher-rotated" in rows[0]["wrapped_key"],
              f"status={status} rows={rows}")

        # Anonymous gets nothing.
        status, rows = call("GET", "/rest/v1/key_wraps?select=kind", ANON)
        check("anonymous cannot read wraps",
              status >= 400 or rows == [], f"status={status} rows={rows}")
    finally:
        for user_id in user_ids:
            call("DELETE", f"/auth/v1/admin/users/{user_id}", SERVICE)
        for email in (email_a, email_b):
            call("DELETE", f"/rest/v1/invites?email=eq.{email}", SERVICE)
        status, rows = call("GET", "/rest/v1/key_wraps?select=user_id",
                            SERVICE)
        check("cleanup: no key wraps left", status == 200 and rows == [],
              f"status={status} rows={rows}")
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
