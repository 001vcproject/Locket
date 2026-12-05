# Locket

This is the front page of the project. It says what the project is, why it exists and how to run it. It's written in English only, and I try to keep it short and accurate.

---

## What is this project?

Locket is a personal financial and digital accounting app. It helps the owner keep track of their money in one place.

## Goal

Build a simple, personal accounting app that can grow over time. It should be easy to add new features later, without rebuilding what already works. The UI uses Material Design 3.

## Who is it for?

The owner only. This is a personal app for one user, not a public product.

## Current status

The live status is in `STATUS.md`. v0.10.4 is released (2026-12-05): it adds the R-102 sync visibility and stale-list fixes and the R-103 realtime policy, on top of the v0.10.3 phone-sync fix (R-101). Earlier releases added real-time Supabase synchronization (live on the project), the More section with Settings, the app-wide language direction/number localization fix, the fixes from the pre-release audit (sync, SMS/ledger, PIN/security, Notebook, and UI overflow fixes), and the Authenticator section with standards-based TOTP (R-059). The Android APK is signed with the permanent release key from v0.5.0 onward, so future versions install over each other; v0.5.0 itself cannot install over v0.4.0 and earlier (those were signed with per-run debug keys), so the old app must be uninstalled once first — Notebook secrets must be copied out before uninstalling, because they are device-local and never synced, and Authenticator accounts must be re-added from each service's own QR code or secret. The third section is displayed as `دفترچه` in Persian and `Notebook` in English.

## How to run it

1. Install Flutter 3.50.1.
2. Run `flutter pub get` in the project root.
3. Run `flutter run` with an Android or Windows target.
4. Run `flutter analyze` and `flutter test` to check the code.
5. Synchronization builds need the project's client configuration:
   `--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...`
   (kept in GitHub Actions secrets; a build without them works fully
   offline and the sync page says it is not configured).

## Project structure

```
locket/
├── AGENTS.md        Rules for AI assistants
├── CLAUDE.md        Points to AGENTS.md
├── README.md        This file
├── REQUIREMENTS.md  What the owner has asked for
├── STATUS.md        Where the project is now
├── DECISIONS.md     Important choices and reasons
├── ROADMAP.md       Planned work
├── .gitignore       Files Git should ignore
├── .env.example     Fake example values for secrets
├── lib/             Main Dart code (added when the Flutter project is created)
└── test/            Tests (added when the Flutter project is created)
```

## Where to find things

| If you want to know... | Read |
|---|---|
| The rules for working on this project | `AGENTS.md` |
| What was requested | `REQUIREMENTS.md` |
| What is done and what is next | `STATUS.md` |
| Why something was built a certain way | `DECISIONS.md` |
| What is planned for the future | `ROADMAP.md` |
