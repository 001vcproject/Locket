#!/usr/bin/env python3
"""Invite-only auth acceptance test against the live project.

Updated for R-073 (migration 20261225000005): the first account
ever registers without an invite and becomes the admin; everyone
after that still needs a tokenized invite (R-039, step 8.6). This
test bootstraps a synthetic admin first, then proves an uninvited
and an expired-invite email cannot register, an invited email can
register only with its code, wrong passwords are rejected, the
invited member signs in (email confirmation is autoconfirmed --
the built-in mailer cannot reach non-team addresses), gets a
member profile row, can refresh and sign out, and the consumed
invite cannot register a second account. Synthetic users/invites
are deleted at the end even on failure.

Pre-launch gate: refuses to run unless the project has zero
users/invites/profiles, and verifies the counts return to zero.

Keys come from the environment only and are never printed:
  SUPABASE_URL, SUPABASE_ANON_KEY, SUPABASE_SERVICE_ROLE_KEY
"""
import hashlib
import http.client
import json
import os
import secrets
import sys
import time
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
    for attempt in range(8):  # transient disconnects must not fake a failure
        req = urllib.request.Request(URL + path, data=data, method=method,
                                     headers=headers)
        try:
            with urllib.request.urlopen(req, timeout=30) as resp:
                try:
                    raw = resp.read().decode()
                except http.client.IncompleteRead as e:
                    last_error = e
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
            # Includes IncompleteRead/RemoteDisconnected mid-body.
            # A retried sign-up whose first attempt created the
            # account surfaces as user_already_exists; success
            # checks below fall back to sign-in for that case.
            last_error = e
        time.sleep(0.5 * (attempt + 1))
    raise last_error


def check(name, condition, detail=""):
    print(("PASS " if condition else "FAIL ") + name +
          ("" if condition else f"  {detail}"))
    if not condition:
        failures.append(name)


def err_text(payload):
    if isinstance(payload, dict):
        return str(payload.get("msg") or payload.get("message") or
                   payload.get("error_description") or payload.get("error") or "")
    return ""


def counts():
    _, users = call("GET", "/auth/v1/admin/users?per_page=1000", SERVICE)
    _, invites = call("GET", "/rest/v1/invites?select=email", SERVICE)
    _, profiles = call("GET", "/rest/v1/profiles?select=id", SERVICE)
    return (len(users.get("users", [])), len(invites or []),
            len(profiles or []))


def signup(email, password, token=None):
    body = {"email": email, "password": password}
    if token is not None:
        body["data"] = {"invite_token": token}
    return call("POST", "/auth/v1/signup", ANON, body=body)


def signin(email, password):
    return call("POST", "/auth/v1/token?grant_type=password", ANON,
                body={"email": email, "password": password})


def session_for(email, password, status, payload):
    """Session from a sign-up response, or by signing in when the
    sign-up response was lost and the retry hit user_already_exists."""
    if status == 200 and isinstance(payload, dict) \
            and payload.get("access_token"):
        return payload
    status, payload = signin(email, password)
    if status == 200 and isinstance(payload, dict) \
            and payload.get("access_token"):
        return payload
    return None


def main():
    tag = secrets.token_hex(6)
    admin = f"invite-admin-{tag}@example.com"
    invited = f"invite-test-{tag}@example.com"
    uninvited = f"uninvited-test-{tag}@example.com"
    expired = f"expired-test-{tag}@example.com"
    password = "Test-" + secrets.token_urlsafe(18)
    emails = [admin, invited, uninvited, expired]

    before = counts()
    if before != (0, 0, 0):
        print(f"ABORT: pre-launch gate needs 0 users/invites/profiles, "
              f"found {before}; refusing to touch a live project.")
        sys.exit(2)

    try:
        # R-073 bootstrap: the first account ever needs no invite
        # and becomes the admin, with a session issued at once
        # (mailer_autoconfirm; no confirmation mail is sent).
        status, payload = signup(admin, password)
        admin_session = session_for(admin, password, status, payload)
        check("first account registers without invite, session issued",
              admin_session is not None,
              f"status={status} err={err_text(payload)}")
        status, rows = call("GET", "/rest/v1/profiles?select=id,role",
                            ANON, admin_session["access_token"])
        check("first account role is admin",
              status == 200 and len(rows) == 1 and rows[0]["role"] == "admin",
              f"status={status} rows={rows}")

        # Done-check: after the bootstrap, an uninvited email
        # cannot register (server-side).
        status, payload = signup(uninvited, password)
        check("uninvited email cannot register (done-check)",
              status >= 400 and "invite" in err_text(payload).lower(),
              f"status={status} err={err_text(payload)}")

        # Expired invite cannot register either.
        expired_token = secrets.token_hex(16).upper()
        status, _ = call("POST", "/rest/v1/invites", SERVICE, body={
            "email": expired, "expires_at": "2020-01-01T00:00:00Z",
            "token_hash": hashlib.sha256(expired_token.encode()).hexdigest()})
        assert status in (201, 409), f"seed expired invite: {status}"
        status, payload = signup(expired, password, token=expired_token)
        check("expired invite cannot register",
              status >= 400 and "invite" in err_text(payload).lower(),
              f"status={status} err={err_text(payload)}")

        # Invited email can register only with the invite token
        # (step 8.6): knowing the email alone (squatting) and a
        # wrong token are both rejected.
        invite_token = secrets.token_hex(16).upper()
        status, _ = call("POST", "/rest/v1/invites", SERVICE, body={
            "email": invited,
            "token_hash": hashlib.sha256(invite_token.encode()).hexdigest()})
        assert status in (201, 409), f"seed invite: {status}"
        status, payload = signup(invited, password)
        check("invited email without token cannot squat (8.6)",
              status >= 400 and "invite" in err_text(payload).lower(),
              f"status={status} err={err_text(payload)}")
        status, payload = signup(invited, password,
                                 token="WRONGTOKENWRONGTOKEN")
        check("invited email with wrong token cannot register (8.6)",
              status >= 400 and "invite" in err_text(payload).lower(),
              f"status={status} err={err_text(payload)}")
        status, payload = signup(invited, password, token=invite_token)
        session = session_for(invited, password, status, payload)
        check("invited email + token registers, session issued at once",
              session is not None,
              f"status={status} err={err_text(payload)}")
        user_id = session["user"]["id"]

        # The consumed invite cannot register a second account.
        status, payload = signup(uninvited, password, token=invite_token)
        check("consumed invite cannot register again",
              status >= 400 and "invite" in err_text(payload).lower(),
              f"status={status} err={err_text(payload)}")

        status, payload = signin(invited, password + "-wrong")
        check("wrong password rejected", status >= 400,
              f"status={status} err={err_text(payload)}")

        status, session = signin(invited, password)
        check("invited member signs in",
              status == 200 and session.get("access_token")
              and session.get("refresh_token"),
              f"status={status}")
        access = session["access_token"]
        refresh = session["refresh_token"]

        status, rows = call("GET", "/rest/v1/profiles?select=id,role",
                            ANON, access)
        check("profile row created, role member, readable by owner",
              status == 200
              and rows == [{"id": user_id, "role": "member"}],
              f"status={status} rows={rows}")

        status, session2 = call("POST", "/auth/v1/token?grant_type=refresh_token",
                                ANON, body={"refresh_token": refresh})
        check("session refresh works",
              status == 200 and session2.get("access_token"),
              f"status={status}")
        access = session2["access_token"]
        refresh = session2["refresh_token"]

        logout_status, _ = call("POST", "/auth/v1/logout", ANON, access,
                                body={})
        status, payload = call("POST", "/auth/v1/token?grant_type=refresh_token",
                               ANON, body={"refresh_token": refresh})
        # A retried logout whose first attempt succeeded (lost
        # response) returns 403 session-not-found; the invariant
        # that matters is the refresh token being dead.
        check("sign out succeeds",
              logout_status in (200, 204)
              or (logout_status == 403 and status >= 400),
              f"logout_status={logout_status}")
        check("refresh token dead after sign out", status >= 400,
              f"status={status} err={err_text(payload)}")
    finally:
        _, users = call("GET", "/auth/v1/admin/users?per_page=1000", SERVICE)
        for user in users.get("users", []):
            if user.get("email") in emails:
                call("DELETE", f"/auth/v1/admin/users/{user['id']}", SERVICE,
                     body={"should_soft_delete": False})
        for email in emails:
            call("DELETE", f"/rest/v1/invites?email=eq.{email}", SERVICE)
        after = counts()
        check("cleanup: 0 users / 0 invites / 0 profiles",
              after == (0, 0, 0), f"counts={after}")

    if failures:
        print(f"\n{len(failures)} FAILURES")
        sys.exit(1)
    print("\nALL PASS")


if __name__ == "__main__":
    main()
