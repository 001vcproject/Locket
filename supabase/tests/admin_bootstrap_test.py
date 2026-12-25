#!/usr/bin/env python3
"""R-073 admin-bootstrap acceptance test against the live project.

Proves the first-account rules (migration 20261225000005): with zero
accounts, two concurrent registrations without an invite produce
exactly one account and it is the admin; after that, registration
without an invite is rejected with invite_required; the admin can
create an invite through public.create_invite (code returned once,
only its hash stored), the invitee registers as a member, and both
a member and an anonymous caller are refused by the admin RPCs.

This is a pre-launch gate: it refuses to run unless the project has
zero users/invites/profiles, and it cleans up every synthetic user
and invite it created, verifying the counts return to zero so the
owner's real registration becomes the first admin account.

Keys come from the environment only and are never printed:
  SUPABASE_URL, SUPABASE_ANON_KEY, SUPABASE_SERVICE_ROLE_KEY
"""
import concurrent.futures
import http.client
import json
import os
import re
import secrets
import sys
import threading
import time
import urllib.error
import urllib.request

URL = os.environ["SUPABASE_URL"].rstrip("/")
ANON = os.environ["SUPABASE_ANON_KEY"]
SERVICE = os.environ["SUPABASE_SERVICE_ROLE_KEY"]

CODE_RE = re.compile(r"^[0-9A-F]{8}(-[0-9A-F]{8}){3}$")

failures = []


def call(method, path, key, token=None, body=None, prefer=None, attempts=8):
    headers = {"apikey": key, "Content-Type": "application/json"}
    headers["Authorization"] = "Bearer " + (token or key)
    if prefer:
        headers["Prefer"] = prefer
    data = json.dumps(body).encode() if body is not None else None
    last_error = None
    for attempt in range(attempts):  # transient disconnects must not fake a failure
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
                   payload.get("error_description") or payload.get("error") or
                   payload.get("hint") or "")
    return ""


def counts():
    _, users = call("GET", "/auth/v1/admin/users?per_page=1000", SERVICE)
    _, invites = call("GET", "/rest/v1/invites?select=email", SERVICE)
    _, profiles = call("GET", "/rest/v1/profiles?select=id", SERVICE)
    return (len(users.get("users", [])), len(invites or []),
            len(profiles or []))


def signup(email, password, token=None):
    # Retries are on (the signup endpoint drops connections
    # transiently); a retry after a lost success surfaces as
    # user_already_exists, so success checks fall back to sign-in.
    body = {"email": email, "password": password}
    if token is not None:
        body["data"] = {"invite_token": token}
    return call("POST", "/auth/v1/signup", ANON, body=body)


def signin(email, password):
    return call("POST", "/auth/v1/token?grant_type=password", ANON,
                body={"email": email, "password": password})


def main():
    tag = secrets.token_hex(6)
    racer_a = f"bootstrap-a-{tag}@example.com"
    racer_b = f"bootstrap-b-{tag}@example.com"
    late = f"bootstrap-late-{tag}@example.com"
    invitee = f"bootstrap-invitee-{tag}@example.com"
    password = "Test-" + secrets.token_urlsafe(18)
    emails = [racer_a, racer_b, late, invitee]

    before = counts()
    if before != (0, 0, 0):
        print(f"ABORT: pre-launch gate needs 0 users/invites/profiles, "
              f"found {before}; refusing to touch a live project.")
        sys.exit(2)

    try:
        # Concurrent first registrations, neither with an invite:
        # exactly one may succeed, and it must be the admin.
        barrier = threading.Barrier(2)

        def race(email):
            barrier.wait(timeout=10)
            try:
                return email, signup(email, password)
            except Exception as e:  # lost response; sign-in decides below
                return email, (0, {"msg": f"transport: {type(e).__name__}"})

        with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
            results = list(pool.map(race, [racer_a, racer_b]))
        print("     (race signup results: "
              f"{[(e.split('@')[0], s, err_text(p)) for e, (s, p) in results]})")
        signup_ok = [e for e, (s, p) in results
                     if s == 200 and isinstance(p, dict)
                     and p.get("access_token")]
        # The invariant is exactly one account, whoever's response
        # survived: exactly one racer can sign in afterwards.
        signins = {e: signin(e, password) for e in (racer_a, racer_b)}
        winners = [(e, p) for e, (s, p) in signins.items()
                   if s == 200 and isinstance(p, dict)
                   and p.get("access_token")]
        check("concurrent bootstrap: exactly one first account succeeds",
              len(winners) == 1 and len(signup_ok) <= 1,
              f"signins={[(e, s) for e, (s, _) in signins.items()]}")
        loser_email = racer_b if winners and winners[0][0] == racer_a \
            else racer_a
        loser_status, loser_payload = dict(results)[loser_email]
        check("concurrent bootstrap: loser rejected at sign-up",
              loser_status >= 400 or loser_status == 0,
              f"loser_status={loser_status} err={err_text(loser_payload)}")
        admin_email, admin_session = winners[0]
        admin_token = admin_session["access_token"]
        admin_id = admin_session["user"]["id"]

        status, rows = call("GET", "/rest/v1/profiles?select=id,role",
                            ANON, admin_token)
        check("first account (no invite) is admin, session issued at once",
              status == 200 and rows == [{"id": admin_id, "role": "admin"}],
              f"status={status} rows={rows}")

        # Everyone after the first needs an invite.
        status, payload = signup(late, password)
        check("second account without invite rejected (invite_required)",
              status >= 400 and "invite" in err_text(payload).lower(),
              f"status={status} err={err_text(payload)}")

        # Anonymous callers cannot use the admin RPCs at all.
        status, payload = call("POST", "/rest/v1/rpc/create_invite", ANON,
                               body={"email": invitee})
        check("anon create_invite rejected", status >= 400,
              f"status={status} err={err_text(payload)}")
        status, payload = call("POST", "/rest/v1/rpc/list_my_invites", ANON,
                               body={})
        check("anon list_my_invites rejected", status >= 400,
              f"status={status} err={err_text(payload)}")

        # The admin creates an invite; the code comes back once, in
        # the documented grouped-hex format.
        status, code = call("POST", "/rest/v1/rpc/create_invite", ANON,
                            admin_token, body={"email": invitee})
        check("admin create_invite returns a grouped-hex code",
              status == 200 and isinstance(code, str)
              and bool(CODE_RE.match(code)),
              f"status={status} err={err_text(code) if isinstance(code, dict) else ''} code_shape="
              f"{type(code).__name__}:{len(code) if isinstance(code, str) else '-'}")

        status, rows = call("POST", "/rest/v1/rpc/list_my_invites", ANON,
                            admin_token, body={})
        check("admin list_my_invites shows the unused invite",
              status == 200 and isinstance(rows, list) and len(rows) == 1
              and rows[0]["email"] == invitee and rows[0]["used"] is False
              and rows[0]["expires_at"] is not None,
              f"status={status} rows={rows}")

        # Inviting an already-registered email is refused.
        status, payload = call("POST", "/rest/v1/rpc/create_invite", ANON,
                               admin_token, body={"email": admin_email})
        check("admin invite for existing account rejected",
              status >= 400, f"status={status} err={err_text(payload)}")

        # The invitee still needs the code, then joins as a member.
        # Entry is case/separator-insensitive (8.6 normalization).
        status, payload = signup(invitee, password, token="WRONGCODE")
        check("invitee with wrong code rejected",
              status >= 400 and "invite" in err_text(payload).lower(),
              f"status={status} err={err_text(payload)}")
        status, session = signup(invitee, password,
                                 token=code.replace("-", " ").lower())
        if not (status == 200 and isinstance(session, dict)
                and session.get("access_token")):
            # A lost sign-up response still created the account;
            # signing in proves registration either way.
            status, session = signin(invitee, password)
        check("invitee with code registers, session issued at once",
              status == 200 and isinstance(session, dict)
              and session.get("access_token"),
              f"status={status} err={err_text(session)}")
        member_token = session["access_token"]
        member_id = session["user"]["id"]
        status, rows = call("GET", "/rest/v1/profiles?select=id,role",
                            ANON, member_token)
        check("invitee role is member",
              status == 200 and rows == [{"id": member_id, "role": "member"}],
              f"status={status} rows={rows}")

        # The consumed invite cannot register anyone again.
        status, payload = signup(late, password, token=code)
        check("consumed invite cannot register another account",
              status >= 400 and "invite" in err_text(payload).lower(),
              f"status={status} err={err_text(payload)}")

        # A member cannot use the admin RPCs.
        status, payload = call("POST", "/rest/v1/rpc/create_invite", ANON,
                               member_token, body={"email": late})
        check("member create_invite rejected (admin_required)",
              status >= 400 and "admin" in err_text(payload).lower(),
              f"status={status} err={err_text(payload)}")
        status, payload = call("POST", "/rest/v1/rpc/list_my_invites", ANON,
                               member_token, body={})
        check("member list_my_invites rejected (admin_required)",
              status >= 400 and "admin" in err_text(payload).lower(),
              f"status={status} err={err_text(payload)}")

        # A member cannot promote itself by writing its profile.
        status, payload = call(
            "PATCH", f"/rest/v1/profiles?id=eq.{member_id}", ANON,
            member_token, body={"role": "admin"})
        status2, rows = call("GET", "/rest/v1/profiles?select=role",
                             ANON, member_token)
        check("member cannot self-promote via profiles update",
              status >= 400 and rows == [{"role": "member"}],
              f"patch_status={status} rows={rows}")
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
