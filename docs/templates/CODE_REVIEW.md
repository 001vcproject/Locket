# Code Review Checklist and Report

Use this checklist immediately after writing or modifying code, before commits, and before pull requests. Written in English only.

## Review severity levels

| Level | Meaning | Action |
|---|---|---|
| `CRITICAL` | Security vulnerability or data loss risk | **BLOCK** -- must fix before commit/merge |
| `HIGH` | Real bug or significant quality flaw | **WARN** -- fix before merge |
| `MEDIUM` | Maintainability concern (e.g. unexplained file >800 lines) | **INFO** -- consider fixing |
| `LOW` | Minor style suggestion | **NOTE** -- optional |

## Security checklist

- [ ] No hardcoded secrets, keys, tokens, or passwords
- [ ] User/external inputs validated at boundaries
- [ ] Parameterized queries (no SQL injection)
- [ ] Untrusted output sanitized/escaped (no XSS)
- [ ] Path handling sanitized (no path traversal)
- [ ] Authentication and authorization enforced where needed
- [ ] Error messages do not leak sensitive data

## Code quality checklist

- [ ] Readable, descriptive names
- [ ] Functions are focused (<50 lines)
- [ ] Source files are cohesive (<800 lines soft ceiling, or reason noted)
- [ ] No deep nesting (>4 levels; early returns used)
- [ ] Errors handled explicitly (no silently swallowed errors)
- [ ] Immutable updates preferred (unless language idiom differs)
- [ ] No leftover debug logs (`console.log`, temporary `print`) or dead code
- [ ] Root cause fixed (not repeated symptom patches in multiple callers)
- [ ] New behavior has tests (aim for 80%+ coverage)
- [ ] All modified files are in English only

## Performance checklist (when applicable)

- [ ] No N+1 database queries
- [ ] Large lists or queries are paginated/bounded
- [ ] Expensive work is not repeated unnecessarily

## Review summary template

```text
CODE REVIEW SUMMARY
===================
Scope:    [files or diff reviewed]
Verdict:  [APPROVE / WARNING / BLOCK]

Findings:
- [CRITICAL / HIGH / MEDIUM / LOW] file:line -- [short issue and fix]
```
