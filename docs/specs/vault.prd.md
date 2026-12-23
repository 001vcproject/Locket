# Vault Module - Product Requirements (Draft)

Status: Draft. Confirmed requirements live in `REQUIREMENTS.md` (R-017,
R-037, R-040).

## 1. Purpose

A professional, personalized password manager for passwords, TOTP secrets,
and service tokens, accessible on all of the owner's devices after sign-in
(R-037).

## 2. Owner direction

- No separate Vault lock or extra password prompt: entering the app with
  the device PIN or fingerprint is enough to open the Vault (R-037).
- Everything in the Vault must be accessible across all devices.

## 3. Security problem to solve

The PIN only locks one device. Vault data syncs through Supabase, so the
question is what form the secrets take on the server:

- Option A, readable on server: secrets stored readable, protected only by
  account sign-in and per-user database rules. Simplest and fully
  recoverable, but anyone who obtains the database or the account password
  can read every password and token.
- Option B, encrypted on device (recommended): secrets are encrypted on
  the device before sync, with a key derived from the account password.
  No extra password to remember and no extra prompt in daily use: sign-in
  with the account password unlocks the key on a new device, and the PIN
  or fingerprint unlocks it locally afterwards. The server only ever holds
  unreadable data. Trade-off: if the account password is forgotten and
  reset by email, the old key is lost, so a one-time recovery key must be
  saved by the owner at setup.

## 4. Proposed Vault contents

- Login items: service name, username, password, website/app, notes.
- TOTP items: secret seed, generating the current code with countdown.
- Token items: service tokens and API keys with label and notes.
- Password generator, copy with automatic clipboard clearing, search,
  favorites, trash with restore.
- Optional later: secure notes, card details, identity documents.

## 5. Owner decision

The owner first chose Option A (R-038), then reconsidered on 2026-12-23
and chose Option B for all three modules (R-040, D-009): device-side
encryption with a key derived from the account password, no extra prompt
in daily use, and a one-time recovery key issued at setup for the
forgotten-password case. The other mitigations still apply: strong
account-password policy, per-user row-level security on every table, PIN
attempt limits with increasing delay, session management per device,
secrets never written to logs, and clipboard auto-clear after copying a
secret.

Low-friction requirement (owner, 2026-12-23): encryption must not add
daily hassle. Daily entry stays PIN/fingerprint only; a new device needs
one sign-in; changing the account password while signed in re-wraps the
key automatically; the recovery key appears once at setup (shown as text
and QR, with a save confirmation) and is only needed after a forgotten
password reset.
