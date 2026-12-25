#!/usr/bin/env python3
"""Step 8.6 security-gate hardening test against the live project.

Proves the fixes from the adversarial phase-8 review (D-023):
a revoked session cannot list or revoke other devices; clients
cannot hard-delete sync_records/key_wraps; a forged
server_updated_at is ignored and a future client stamp is
rejected; overwriting a key wrap archives the old one where only
the service role can read it; invites and helper functions are
not client-reachable. Synthetic user/invite are deleted at the
end even on failure.

Keys come from the environment only and are never printed:
  SUPABASE_URL, SUPABASE_ANON_KEY, SUPABASE_SERVICE_ROLE_KEY
"""
import base64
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
    for attempt in range(4):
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


def session_id_of(token):
    payload = token.split(".")[1]
    payload += "=" * (-len(payload) % 4)
    return json.loads(base64.urlsafe_b64decode(payload))["session_id"]


def register_device(user_id, token):
    status, _ = call("POST", "/rest/v1/devices", ANON, token, body={
        "user_id": user_id, "id": str(uuid.uuid4()),
        "platform": "other", "session_id": session_id_of(token)},
        prefer="return=minimal")
    assert status in (200, 201, 409), f"register device: {status}"


def sign_in(email, password):
    status, session = call("POST", "/auth/v1/token?grant_type=password",
                           ANON, body={"email": email, "password": password})
    assert status == 200, f"sign in: {status}"
    return session["access_token"]


def main():
    tag = secrets.token_hex(6)
    email = f"hardening-{tag}@example.com"
    password = "Test-" + secrets.token_urlsafe(18)
    user_id = None
    try:
        invite_token = secrets.token_hex(16).upper()
        status, _ = call("POST", "/rest/v1/invites", SERVICE, body={
            "email": email,
            "token_hash": hashlib.sha256(invite_token.encode()).hexdigest()})
        assert status in (201, 409), f"seed invite: {status}"
        status, payload = call("POST", "/auth/v1/admin/users", SERVICE, body={
            "email": email, "password": password, "email_confirm": True,
            "user_metadata": {"invite_token": invite_token}})
        if status == 422 and isinstance(payload, dict) \
                and payload.get("error_code") == "email_exists":
            _, listing = call("GET", "/auth/v1/admin/users", SERVICE)
            match = [u for u in listing.get("users", [])
                     if u.get("email") == email]
            assert match, f"create user: {status} {payload}"
            payload = match[0]
        else:
            assert status in (200, 201), f"create user: {status} {payload}"
        user_id = payload["id"]

        token_a = sign_in(email, password)
        register_device(user_id, token_a)
        token_b = sign_in(email, password)
        register_device(user_id, token_b)

        # Seed one sync record + one key wrap from device A.
        record_id = str(uuid.uuid4())
        status, rows = call(
            "POST", "/rest/v1/sync_records", ANON, token_a, body=[{
                "user_id": user_id, "collection": "notes", "id": record_id,
                "ciphertext": "c3ludGhldGlj",
                "client_updated_at": "2026-12-25T10:00:00Z",
                "deleted_at": None, "version": 1,
                # Forged server stamp must be ignored (8.6).
                "server_updated_at": "2999-01-01T00:00:00Z"}],
            prefer="return=representation")
        check("insert sync record", status in (200, 201), f"{status} {rows}")
        stamp = rows[0]["server_updated_at"] if isinstance(rows, list) and rows else ""
        check("forged server_updated_at ignored",
              not stamp.startswith("2999"), f"stamp={stamp}")

        status, _ = call(
            "POST", "/rest/v1/sync_records", ANON, token_a, body=[{
                "user_id": user_id, "collection": "notes",
                "id": str(uuid.uuid4()), "ciphertext": "c3ludGhldGlj",
                "client_updated_at": "2999-01-01T00:00:00Z",
                "deleted_at": None, "version": 1}],
            prefer="return=minimal")
        check("future client stamp rejected", status >= 400, f"{status}")

        wrap = {"user_id": user_id, "kind": "password",
                "salt": "c3ludGhldGljLXNhbHQtMTIzNDU2Nzg5MDEyMzQ1Njc4OTA=",
                "kdf_params": {"kdf": "argon2id", "memoryKiB": 65536,
                               "iterations": 3, "parallelism": 1},
                "wrapped_key": "x" * 120}
        status, _ = call("POST", "/rest/v1/key_wraps", ANON, token_a,
                         body=wrap, prefer="return=minimal")
        check("insert key wrap", status in (200, 201), f"{status}")

        # Hard deletes are refused for clients (8.6).
        status, _ = call("DELETE", "/rest/v1/sync_records", ANON, token_a)
        check("client cannot hard-delete sync_records",
              status >= 400, f"{status}")
        status, _ = call("DELETE", "/rest/v1/key_wraps", ANON, token_a)
        check("client cannot hard-delete key_wraps",
              status >= 400, f"{status}")
        status, rows = call("GET", "/rest/v1/sync_records?select=id",
                            ANON, token_a)
        check("record survives delete attempt",
              status == 200 and len(rows) == 1, f"{status} {rows}")

        # Overwriting a wrap archives the old one (service-only).
        wrap2 = dict(wrap, wrapped_key="y" * 120)
        status, _ = call(
            "POST", "/rest/v1/key_wraps?on_conflict=user_id,kind",
            ANON, token_a, body=wrap2,
            prefer="resolution=merge-duplicates,return=minimal")
        check("overwrite key wrap", status in (200, 201), f"{status}")
        status, rows = call(
            "GET", f"/rest/v1/key_wrap_history?select=wrapped_key"
                   f"&user_id=eq.{user_id}", SERVICE)
        check("old wrap archived for service role",
              status == 200 and any(r["wrapped_key"] == "x" * 120
                                    for r in rows),
              f"{status} {rows}")
        status, rows = call("GET", "/rest/v1/key_wrap_history?select=id",
                            ANON, token_a)
        check("wrap history invisible to client",
              status >= 400 or rows == [], f"{status} {rows}")

        # Invites + helper RPC are not client-reachable.
        status, rows = call("GET", "/rest/v1/invites?select=email",
                            ANON, token_a)
        check("invites not readable by signed-in client",
              status >= 400 or rows == [], f"{status} {rows}")
        status, _ = call("POST", "/rest/v1/rpc/device_session_active",
                         ANON, body={})
        check("anon cannot call device_session_active RPC",
              status >= 400, f"{status}")

        # Revoke B from A; B must not manage devices afterwards.
        status, rows = call(
            "GET", "/rest/v1/devices?select=id,session_id,revoked_at",
            ANON, token_a)
        assert status == 200 and len(rows) == 2, f"devices: {status} {rows}"
        row_b = [r for r in rows
                 if r["session_id"] == session_id_of(token_b)][0]
        row_a = [r for r in rows
                 if r["session_id"] == session_id_of(token_a)][0]
        status, _ = call(
            "PATCH", f"/rest/v1/devices?id=eq.{row_b['id']}"
                     "&revoked_at=is.null",
            ANON, token_a, body={"revoked_at": "2026-12-25T11:00:00Z"},
            prefer="return=representation")
        check("A revokes B", status == 200, f"{status}")

        status, rows = call(
            "GET", "/rest/v1/devices?select=id,session_id",
            ANON, token_b)
        check("revoked B sees only its own device row",
              status == 200 and len(rows) == 1
              and rows[0]["session_id"] == session_id_of(token_b),
              f"{status} {rows}")
        status, rows = call(
            "PATCH", "/rest/v1/devices?revoked_at=is.null",
            ANON, token_b, body={"revoked_at": "2026-12-25T12:00:00Z"},
            prefer="return=representation")
        check("revoked B cannot revoke A (8.6)",
              status >= 400 or rows == [], f"{status} {rows}")
        status, rows = call(
            "GET", f"/rest/v1/devices?select=revoked_at&id=eq.{row_a['id']}",
            ANON, token_a)
        check("A still active after B's attempt",
              status == 200 and rows and rows[0]["revoked_at"] is None,
              f"{status} {rows}")
    finally:
        if user_id:
            call("DELETE", f"/auth/v1/admin/users/{user_id}", SERVICE)
            call("DELETE", f"/rest/v1/key_wrap_history?user_id=eq.{user_id}",
                 SERVICE)
        call("DELETE", f"/rest/v1/invites?email=eq.{email}", SERVICE)
        status, rows = call("GET", "/rest/v1/invites?select=email", SERVICE)
        check("cleanup: no invites left", status == 200 and rows == [],
              f"{status} {rows}")
        status, rows = call("GET", "/rest/v1/sync_records?select=id", SERVICE)
        check("cleanup: no sync records left",
              status == 200 and rows == [], f"{status} {rows}")

    if failures:
        print(f"{len(failures)} FAILURES")
        sys.exit(1)
    print("ALL PASS")


if __name__ == "__main__":
    main()
