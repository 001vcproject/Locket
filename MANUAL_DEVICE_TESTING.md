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

## 4. Notifications and background (R-113, R-128, R-129; Phase 3 + Phase 4)

Real notification behaviour cannot be proven in a test host.

- [ ] A parsed bank SMS raises a "New transaction" notification with no
      amount in the text; tapping it opens the Dashboard, where the
      reason banner offers "Add reason".
- [ ] A due date approaching raises the 3-day/1-day/morning reminders
      at roughly the right times (Asia/Tehran); each notification
      carries the "Paid" and "Snooze 1 hour" action buttons.
- [ ] Tapping "Paid" on a reminder marks the due paid with the app in
      the foreground: the Reminders tab shows it paid and the balance
      moved once (never twice when the bank SMS arrives later).
- [ ] Tapping "Paid" with the app killed: the payment applies at the
      next app open (the queued-intent path); the due is paid and the
      reminders stop.
- [ ] Tapping "Snooze 1 hour" with the app alive: one reminder comes
      back an hour later. With the app killed it does not re-fire in
      one hour (documented limitation) — the daily sweep still
      re-reminds.
- [ ] An overdue due re-reminds daily until marked paid (sweep; leave
      the app closed overnight with workman running).
- [ ] The low-balance alert fires once per card under the threshold
      and does not repeat until the balance goes back above it.
- [ ] Quiet hours (default 22–07) silence the transaction category but
      not the due-morning reminder.
- [ ] Rebooting the phone: reminders still fire after boot (app-start
      reschedule + boot receiver).
- [ ] Android 13+ asks for POST_NOTIFICATIONS contextually; denying it
      shows the Permissions Center state with a Fix button.
- [ ] Exact alarms: revoking "Alarms & reminders" degrades to inexact
      schedules; the Permissions Center row reflects the state.
- [ ] Xiaomi/MIUI: the autostart deep link opens MIUI's Autostart
      screen (or the app-info fallback); the autostart row never
      shows a green tick.

## 5. FLAG_SECURE setting (R-130; Phase 4)

- [ ] Lock settings shows "Hide from screenshots & recents", default
      OFF; screenshots of the app work while it is off.
- [ ] Turning it on: the recent-apps preview shows a blank app card
      and screen capture refuses (the system blocks screenshots of
      Locket).
- [ ] Killing and reopening with the setting on: the app is still
      protected from the first frame.
- [ ] Turning it off again: screenshots work again without a restart.

## 6. Full backup and restore (R-119; Phase 4)

- [ ] Settings → Data & backup → Full backup: a password is asked
      (twice), the file is handed to the share sheet, and its name is
      `locket-full-backup-YYYYMMDD.json`.
- [ ] The file cannot be opened as plain JSON (it is an encrypted
      envelope; no secret value is readable in it).
- [ ] Restore full backup with a wrong password: an error is shown and
      NOTHING changes.
- [ ] Restore with the right password: the preview shows the counts
      (accounts, transactions, assets, dues, secrets); after confirm,
      the data matches the original device — including Notebook
      passwords, Authenticator codes and card CVV2s.
- [ ] Import (the standard export file): the preview shows the counts;
      after confirm, items merge by id and nothing is deleted; a file
      that is not a Locket export changes nothing.

## 7. Dashboard rebuild (R-131; Phase 4)

- [ ] The donut shows one slice per non-zero category (bank included);
      the legend rows never overflow at 320 px.
- [ ] The hero sparkline appears after at least two days with
      snapshots and stays hidden before that.
- [ ] The rates chips show a green/red arrow with the % change when a
      previous fetch exists, and no change line before that.
- [ ] "Quick actions": New transaction opens the manual-entry sheet
      (with the honest note when no accounts exist), New reminder opens
      the same add sheet as the Reminders tab, Check SMS opens the scan.
- [ ] The obligations card shows the 7-day pay/receive totals and the
      "after this month's obligations" line; in Persian mode the month
      is the Jalali month.

## 8. UI/UX audit fixes (R-133–R-138; branch fix-uiux-audit-2026-12-07)

- [ ] Total Balance: after the next real bank balance SMS arrives, the
      balance shows the right Toman value (a Rial balance that also
      mentions Toman is divided by 10 now). If the phone still holds a
      10x adjustment from before the fix, the next real balance SMS
      corrects it by itself — check the number, do not edit it by hand.
- [ ] Permissions Center: every Fix button opens its settings screen
      (Notifications → the permission request; Exact alarms → the exact
      alarm screen; SMS → app info; Battery → the exemption request;
      Autostart → the OEM screen or app info), and the two OEM guide
      buttons open Autostart / Battery saver. The statuses read true
      where the permission is granted. Opening the page asks for
      nothing by itself.
- [ ] Reminders: the filter chips sit on one row, the List/Calendar
      switch and one "+ New due" button share a row, the empty state
      shows the hint text with no button, and there is no floating
      button. The same single-add look holds on Other Assets, Notebook,
      Authenticator and Profile detail.
- [ ] Bank card: no line chart inside the card; the balance, number,
      eye and gear are unchanged.
- [ ] Notification icon: a small white "L" with a dot shows in the
      status bar and the notification shade (not a white box).

## 9. De-clutter round + Ocean Blue palette (R-142; branch declutter-r142-ocean)

- [ ] Palette: the app is blue in both themes — pale blue page with
      navy text in light, deep navy page with pale blue text in dark.
      The big buttons are blue (white label in light, navy label in
      dark). Nothing is black-on-white or white-on-black any more
      except the bank cards, which keep their own brand colours.
- [ ] Dashboard first paint: the hero is deep navy in both themes
      (in dark it blends into the page — only its content shows),
      the balance and the "Check SMS" button read clearly, the
      Overview section starts folded and opens on tap, and the
      quick actions are three tiles.
- [ ] Bank page: the cards keep their brand gradients (Mellat red,
      Tejarat blue, and so on) with white text; the card-number
      reveal eye still works; there is no balance eye on the card
      (the hero eye is the only one).
- [ ] Lock screen: the navy hero, the white keypad panel, the blue
      keypad circles with navy digits, and the "Unlock" pill — it
      stays muted until 4 PIN digits are entered, then turns blue.
- [ ] Notification diet: an overdue due produces one digest a day
      (not one notice per due), the day-before and morning-of
      reminders still fire, and the -3 day reminder fires only for
      dues with the opt-in turned on.
- [ ] Settings: "Data & backup" is one row that opens its own page;
      the Export/Import/Full backup rows are gone from the main
      page.
