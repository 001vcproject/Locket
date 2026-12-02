# Manual device testing checklist

Automated tests cover every logic path that can run without a phone or
a desktop session (294 tests at the time of writing). Some behaviours
can only be confirmed on real devices. This checklist is for the owner:
tick items only after performing them yourself. Nothing here can be
claimed "done" by an assistant.

## 1. Android SMS pipeline (R-013, R-014, R-015, R-016, R-032, R-037)

Use a second phone (or a trusted test gateway) to send synthetic bank
SMS texts; never forward real messages with real account data.

- [ ] First launch: the SMS permission dialog appears; denying it shows
      the permission banner and the app stays usable.
- [ ] Granting the permission enables "Check SMS" and detected senders
      appear for messages containing bank keywords.
- [ ] Confirming a sender creates exactly one account with the newest
      stated balance as the opening balance.
- [ ] Re-scanning (pull to refresh) does not duplicate transactions
      from the same messages.
- [ ] A new incoming SMS from a monitored sender updates the balance
      without reopening the app (live listening; needs RECEIVE_SMS,
      requested together with READ_SMS).
- [ ] An OTP or advertising SMS from the same sender creates nothing.
- [ ] A message stated in Rial (…ریال) records one tenth of the value
      (Rial to Toman), a Toman message records the value as written.
- [ ] An older message arriving late does not move the balance back.
- [ ] Killing the app and reopening picks up SMS received while it was
      closed (inbox re-scan on page open).

## 2. Lock and fingerprint (R-024)

- [ ] With a PIN set: backgrounding the app (Home/recents) and
      returning shows the lock screen; the recents thumbnail shows the
      lock screen, not the data.
- [ ] Wrong PIN shows the error and keeps the keypad.
- [ ] On a device with enrolled fingerprints and the setting enabled:
      the biometric prompt appears on the lock screen; a successful
      scan unlocks; a failed scan shows the error; cancelling the
      prompt falls back to the PIN keypad.
- [ ] With the setting disabled or no fingerprints enrolled: no
      fingerprint UI appears.
- [ ] Removing the PIN also disables fingerprint unlock.

## 3. Synchronization (R-026)

Sign in with the same account on one Android device and one Windows
machine. The project is `swflxswhczakkqryxsoe` (eu-central-1).

- [ ] Sign-up on the first device works without an e-mail round trip
      (autoconfirm), and a first sync pushes the existing data.
- [ ] Signing in on the second device pulls the same data; totals,
      accounts, assets, and the Notebook structure match.
- [ ] An edit on device A (asset rename) reaches device B on the next
      sync, and vice versa.
- [ ] A delete on one device removes the row on the other (and does
      not come back on the following sync).
- [ ] Airplane-mode test: changes made offline on both devices merge
      on reconnect; no data is lost, and the sync page shows a clear
      error while offline and recovers automatically.
- [ ] A bank SMS processed on the phone produces the same ledger
      document on Windows after sync, and the Windows balance equals
      the phone balance.
- [ ] A Credential created with a value on the phone shows its title on
      Windows with no value (values never leave the device); entering
      the value locally on Windows works and stays local.
- [ ] Sign out on one device leaves the other device's data intact and
      the local data readable offline.
