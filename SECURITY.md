# SECURITY.md: Project Security Checklist and Response Guide

This document applies **only to this project's own source code and configuration**. Follow these checks before commits and whenever working on user data, authentication, files, payments, or external APIs. Written in English only.

> **Scope note:** Never inspect, bundle, or report files from the AI assistant's runtime, home directory, or unrelated projects. Keep all checks strictly inside this project repository.

---

## Mandatory pre-commit checklist

- [ ] **No hardcoded secrets** (API keys, passwords, tokens, private keys, database URLs) in code, docs, tests, or logs.
- [ ] **Environment variables only** for secrets; `.env` is ignored by Git and `.env.example` keeps values blank.
- [ ] **All external input validated** at system boundaries using strict rules/schemas (user forms, APIs, webhooks, file contents, external responses).
- [ ] **Database safety:** parameterized queries / ORM methods only -- never build SQL or query strings by gluing user text together.
- [ ] **Web safety:** escape/sanitize untrusted HTML to prevent XSS; protect state-changing requests against CSRF.
- [ ] **Authentication and authorization:** verify identity AND verify the user is allowed to access the requested record.
- [ ] **Rate limiting and abuse protection** on public, login, and expensive endpoints.
- [ ] **Safe file uploads:** verify real file type from content (not just filename/browser MIME type), enforce size limits, and sanitize paths.
- [ ] **Safe error messages:** show friendly messages to users; never leak stack traces, internal paths, tokens, or secrets.
- [ ] **Minimal permissions:** request only the access, scopes, and keys the project truly needs.

## Security review triggers

Perform a dedicated security review (see `docs/templates/CODE_REVIEW.md`) whenever changing:

- Login, logout, password reset, sessions, or permissions
- User input parsing or rendering
- Database queries or migrations
- File reading, writing, or uploads
- External API calls or webhooks
- Encryption, hashing, or signing
- Payment, billing, or financial logic

## Secret management rules

1. Store real secrets in local `.env` files (never committed) or the hosting provider's secret manager.
2. Validate that required environment variables exist when the app starts (fail fast with a clear message naming the missing variable, not its value).
3. Never paste real keys or passwords into AI chats, issues, PRs, screenshots, or `STATUS.md`.
4. Never print matching secret text during checks -- report file paths and line numbers only.

## Incident response guide (if a project secret leaks or a critical flaw is found)

1. **STOP** adding features immediately.
2. **Assess and isolate** the problem (mark severity `CRITICAL` in `STATUS.md`).
3. **Rotate or revoke** any exposed key, token, or password immediately in the provider's dashboard. Deleting a secret from a file or Git history alone does NOT revoke it.
4. **Fix** the vulnerability and verify with a focused test or check.
5. **Check** the rest of this project repository for similar leaks or patterns.
6. **Record** a sanitized summary (without the secret value) in `STATUS.md` or `DECISIONS.md` and tell the owner in plain words what happened and what to rotate.

## Reporting a vulnerability

[TBD: Fill in owner contact email or private security advisory link once the project is public.]
