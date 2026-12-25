#!/usr/bin/env python3
"""Step 8.5 device-revocation acceptance test against the live project.

Proves the server-side rules (R-019, R-020, D-022): each session
registers a device row, sync data requires an active device for
the caller's session, revoking a device immediately blocks its
push/pull/key-wrap access, a revoked row cannot be un-revoked,
deleted or re-registered by the same session, and sign-out
everywhere (revoke all rows + global logout) kills every refresh
token. Synthetic user/invite are deleted at the end even on
failure.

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
    return user_id, session["access_token"], session["refresh_token"]



def session_id_of(token):
    import base64 as _b64
    payload = token.split(".")[1]
    payload += "=" * (-len(payload) % 4)
    return json.loads(_b64.urlsafe_b64decode(payload))["session_id"]


def sign_in(email, password):
    status, session = call("POST", "/auth/v1/token?grant_type=password",
                           ANON, body={"email": email, "password": password})
    assert status == 200, f"sign in: {status}"
    return session["access_token"], session["refresh_token"]


def device_row(token):
    status, rows = call(
        "GET", "/rest/v1/devices?select=id,session_id,revoked_at"
        f"&session_id=eq.{session_id_of(token)}", ANON, token)
    assert status == 200 and len(rows) == 1, f"device row: {status} {rows}"
    return rows[0]


def push(token, user_id, marker):
    return call(
        "POST", "/rest/v1/sync_records?on_conflict=user_id,collection,id",
        ANON, token, body=[{
            "user_id": user_id, "collection": "notes",
            "id": "11111111-1111-5111-8111-111111111111",
            "ciphertext": json.dumps({"v": 1, "c": marker}),
            "client_updated_at": "2026-12-25T10:00:00.000Z",
            "deleted_at": None, "version": 1}],
        prefer="resolution=merge-duplicates,return=minimal")


def pull(token):
    return call("GET", "/rest/v1/sync_records?select=id", ANON, token)


def main():
    tag = secrets.token_hex(6)
    email = f"devices-{tag}@example.com"
    password = "synthetic-" + secrets.token_hex(8)
    user_id = None
    try:
        user_id, token_a, refresh_a = make_user(email, password)
        # Second device: same account, second session, registered.
        token_b, refresh_b = sign_in(email, password)
        register_device(user_id, token_b)
        row_a, row_b = device_row(token_a), device_row(token_b)
        check("two devices registered for two sessions",
              row_a["id"] != row_b["id"]
              and row_a["revoked_at"] is None
              and row_b["revoked_at"] is None)

        status, _ = push(token_b, user_id, "cipher-from-b")
        check("device B pushes before revocation", status in (200, 201),
              f"status={status}")
        status, rows = pull(token_a)
        check("device A pulls B record", status == 200 and len(rows) == 1,
              f"status={status} rows={rows}")

        # A revokes B (the app PATCH shape).
        status, _ = call(
            "PATCH", f"/rest/v1/devices?id=eq.{row_b['id']}&revoked_at=is.null",
            ANON, token_a, body={"revoked_at": "2026-12-25T11:00:00.000Z"},
            prefer="return=minimal")
        check("device A revokes device B", status in (200, 204),
              f"status={status}")

        status, rows = pull(token_b)
        check("revoked device B pull is empty (done-check)",
              status == 200 and rows == [], f"status={status} rows={rows}")
        status, _ = push(token_b, user_id, "cipher-after-revoke")
        check("revoked device B push refused", status >= 400,
              f"status={status}")
        status, rows = call("GET", "/rest/v1/key_wraps?select=kind",
                            ANON, token_b)
        check("revoked device B cannot read key wraps",
              status == 200 and rows == [], f"status={status} rows={rows}")

        # B cannot resurrect itself: un-revoke, delete, re-register.
        # Step 8.6: the UPDATE policy now requires an active
        # session, so the revoked row matches nothing (204/empty)
        # instead of reaching the guard trigger.
        status, rows = call(
            "PATCH", f"/rest/v1/devices?id=eq.{row_b['id']}",
            ANON, token_b, body={"revoked_at": None},
            prefer="return=representation")
        check("revoked device cannot un-revoke itself",
              status >= 400 or rows == [],
              f"status={status} rows={rows}")
        status, _ = call(
            "DELETE", f"/rest/v1/devices?id=eq.{row_b['id']}",
            ANON, token_b, prefer="return=minimal")
        check("revoked device cannot delete its row", status >= 400,
              f"status={status}")
        import uuid as _uuid
        status, _ = call("POST", "/rest/v1/devices", ANON, token_b, body={
            "user_id": user_id, "id": str(_uuid.uuid4()),
            "platform": "other", "session_id": session_id_of(token_b)},
            prefer="return=minimal")
        check("same session cannot re-register", status >= 400,
              f"status={status}")

        # A still syncs normally.
        status, _ = push(token_a, user_id, "cipher-from-a")
        check("device A still pushes after revoking B",
              status in (200, 201), f"status={status}")

        # Sign out everywhere from A: revoke all rows, global logout.
        status, _ = call(
            "PATCH", "/rest/v1/devices?revoked_at=is.null",
            ANON, token_a, body={"revoked_at": "2026-12-25T12:00:00.000Z"},
            prefer="return=minimal")
        check("sign-out-everywhere revokes all device rows",
              status in (200, 204), f"status={status}")
        status, rows = pull(token_a)
        check("access token alone no longer reads sync data",
              status == 200 and rows == [], f"status={status} rows={rows}")
        status, _ = call("POST", "/auth/v1/logout?scope=global",
                         ANON, token_a)
        check("global logout accepted", status in (200, 204),
              f"status={status}")
        for name, refresh in (("A", refresh_a), ("B", refresh_b)):
            status, _ = call(
                "POST", "/auth/v1/token?grant_type=refresh_token",
                ANON, body={"refresh_token": refresh})
            check(f"refresh token {name} dead after sign-out everywhere",
                  status >= 400, f"status={status}")
    finally:
        if user_id:
            status, payload = call(
                "DELETE", f"/auth/v1/admin/users/{user_id}", SERVICE,
                body={"should_soft_delete": False})
            print(f"cleanup delete user: status={status}")
        call("DELETE", f"/rest/v1/invites?email=eq.{email}", SERVICE)
        for table in ("sync_records", "devices", "invites"):
            status, rows = call("GET", f"/rest/v1/{table}?select=*", SERVICE)
            check(f"cleanup: no {table} left",
                  status == 200 and rows == [],
                  f"status={status} rows={len(rows) if isinstance(rows, list) else rows}")
        status, users = call("GET", "/auth/v1/admin/users", SERVICE)
        left = [u for u in users.get("users", [])
                if u.get("email", "").endswith("@example.com")]
        check("cleanup: no synthetic users left", left == [],
              f"left={len(left)}")

    if failures:
        print(f"DEVICE REVOCATION TEST FAILED: {failures}")
        return 1
    print("DEVICE REVOCATION TEST PASSED")
    return 0


if __name__ == "__main__":
    sys.exit(main())
