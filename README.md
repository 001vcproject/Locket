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

The live status is in `STATUS.md`. v0.3.0 is released: the Notebook section now uses the approved email-profile model (Notebook → Email Profiles → Credentials) with an editable preset catalog, encrypted secret storage on Android and Windows, and a safe migration for the old entries. The app-wide UI/UX redesign under R-050 and R-052 is included. The third section is displayed as `دفترچه` in Persian and `Notebook` in English.

## How to run it

1. Install Flutter 3.50.1.
2. Run `flutter pub get` in the project root.
3. Run `flutter run` with an Android or Windows target.
4. Run `flutter analyze` and `flutter test` to check the code.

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
