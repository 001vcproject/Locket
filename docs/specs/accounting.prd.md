# PRD: Accounting Module (Bank SMS Tracking)

> Draft for owner review. Items under "Confirmed requirements" come from the owner.
> Everything under "Proposed design" is a proposal by Alder and becomes a
> requirement only after the owner approves it and it is recorded in
> `REQUIREMENTS.md`.

- **Status:** Draft
- **Date:** 2026-12-23
- **Related requirements:** R-006, R-010 to R-013, R-016, R-018, R-020 to R-029

## 1. Problem

Bank transactions arrive as SMS on the owner's phone, but they are scattered,
hard to search, and carry no explanation of why money moved. The owner wants
every inflow and outflow tracked automatically and in real time, with the
balance always current and a reason recorded for each transaction.

## 2. Who is it for?

Registered Locket users (R-018), primarily the owner. SMS reading happens on
the user's Android phone; Windows and other devices receive the parsed data
through Supabase sync (R-020).

## 3. Goal and hypothesis

If Locket detects bank SMS senders, gets the user's approval per sender, and
parses each new bank SMS as it arrives, then the user's accounts, balances,
and transaction history stay complete and current with near-zero manual entry,
and each transaction can carry the user's own reason note.

## 4. Confirmed requirements (from the owner)

- Inspect SMS senders, identify banks, and track an account only after the
  user's approval (R-010).
- Track every inflow/outflow in real time from bank SMS; balance moves
  accordingly; everything is recorded (R-011).
- The user can record a reason for each transaction (R-012).
- The module must be smart; details are designed with the owner (R-013).
- Debts, installments, and checks from the Notebook link to transactions
  (R-016).
- Works offline; syncs to Supabase in real time while online (R-006, R-020).
- Rejected senders are kept in a separate section for later reconsideration (R-021).
- The last 5 bank SMS are always considered together: order, dates/times, and
  discrepancies are analyzed and the final balance is recorded only when the
  app is confident; then the user is asked for reasons if needed (R-022).
- Predefined reasons (fee, daily shopping, bill payment, installment payment,
  ...) that can link to Notebook items (R-023).
- Smart reason/category suggestions learned from past choices (R-024, owner
  approved) and internal-transfer detection (R-025, owner approved).
- First setup imports the last 3 months of bank SMS (R-026).
- SMS only: no manual transactions, no cash accounts (R-027).
- A silent notification after each transaction; tapping it opens reason
  entry whenever the user wishes (R-028).
- Monthly Jalali reports, Asia/Tehran time, Toman only in the app with Rial
  SMS amounts converted (R-029).

## 5. Proposed design (awaiting owner approval)

### 5.1 Sender discovery and approval

1. On first use, the app explains why it needs SMS permission and asks for it.
2. It scans existing SMS senders and proposes likely bank senders, showing the
   bank name guess, sender ID, and a redacted sample message.
3. The user approves or rejects each sender. Rejected senders (including
   wrongly detected ones) are kept in a separate section where the user can
   reconsider and approve them later (R-021); they are not proposed again
   in the main flow.
4. For each approved sender, the user confirms which account(s) it belongs to
   (one sender can cover several accounts/cards of the same bank), names the
   account, and sets the opening balance if the SMS balance cannot be read.

### 5.2 Real-time capture and catch-up

- A background SMS listener parses each new message from approved senders as
  it arrives (real time).
- On every app start, the app also scans the SMS inbox for messages newer
  than the last processed one, so nothing is missed if the listener was
  stopped by the system or the phone was off.
- Each SMS gets a stable fingerprint (sender + timestamp + body hash) so the
  same message is never recorded twice, even after re-scans or reinstalls
  with restored data.
- Non-transaction messages from approved senders (OTP codes, promotions,
  balance-only notices) are classified and ignored as transactions, but the
  classification is visible in a review list so mistakes can be corrected.

### 5.3 Parsing

- Per-bank message templates extract: amount, direction (in/out), resulting
  balance, date/time, account/card tail, transaction type (purchase, transfer,
  fee, salary, etc.), and counterparty text when present.
- A generic fallback parser handles unknown formats. Anything it cannot parse
  with confidence goes to a "needs review" queue where the user confirms or
  corrects the fields; corrections teach the app a per-user rule.
- Amounts are stored as integer Rials for exactness; the app displays Toman
  only, converting Rial SMS amounts (R-029). Dates are stored in UTC and
  shown as Jalali (fa-IR) in Asia/Tehran time.

#### Research note (checked 2026-12-23, proposal only)

An existing open-source project, `bank-sms-ir`
(https://github.com/Abolfazlrwm/bank-sms-ir, MIT license), already parses
Iranian bank SMS offline. It recognizes 31 banks and credit institutions,
19 with observed sender IDs, and 10 covered by a shared test corpus of
59 base cases (1,770 test inputs across text variants and sender modes).
It rejects OTP and other non-transaction messages, verifies the sender
before trusting an amount, and always reports amounts in Rials. It ships
Python, TypeScript, and Kotlin implementations from one shared spec; there
is no Dart implementation. The repository is very new (created 2026-12-08),
so it must be treated as a reference and test corpus first, not as a
blindly trusted dependency.

Options for Locket, to decide with the owner during planning:

1. Port the shared spec to Dart and reuse its test corpus as our parser
   tests (keeps one codebase for Android and Windows; most work, most
   control). Recommended starting point.
2. Use the Kotlin implementation on Android through a platform channel
   (less porting work, but parsing logic then lives outside Dart).
3. Write our own parser from scratch using the corpus only as test data.

Practical effect: the owner no longer needs to supply sample SMS up front.
Knowing which banks the owner uses is enough to check coverage; redacted
samples are only needed for a bank that is not covered, or to confirm a
format the corpus does not include.

### 5.4 Balance integrity

- Reconciliation window (R-022): the app always evaluates the last 5 bank SMS
  of an account together. SMS can arrive out of order, so it sorts by the
  message date/time, checks the balance chain across the window, and analyzes
  discrepancies before recording the final balance. If the window cannot be
  reconciled with confidence, the affected transactions go to the review
  queue and the final balance is not guessed. After the balance is recorded,
  the user is asked to add reasons where needed (silent notification, R-028).

- When an SMS contains the resulting balance, the app reconciles: previous
  balance +/- amount must equal the SMS balance. A mismatch flags a possible
  missed transaction and shows a clear warning instead of silently drifting.
- The user can set or correct an account balance manually; the correction is
  recorded as an explicit adjustment entry, never a silent edit.

### 5.5 Reasons, categories, and smart assistance

- After a transaction is recorded, a silent notification arrives; tapping it
  whenever the user wishes opens reason entry (R-012, R-028).
- Predefined reasons exist from the start (fee, daily shopping, bill
  payment, installment payment, ...; exact list TBD) and choosing one can
  link the transaction to the related Notebook item (R-023).
- Categories and tags for income/expense, with user-defined categories.
- Smart suggestions: the app learns from past reasons/categories for the same
  counterparty or similar amounts and proposes them; the user confirms.
- Transfer detection: an outflow from one tracked account matched with an
  inflow to another tracked account is marked as an internal transfer so it
  is not double-counted as expense and income.
- Notebook link (R-016): when a debt, installment, or check comes due, the
  app proposes matching it to a new transaction; confirming marks it paid.

### 5.6 Views and reports (proposal)

- Accounts list with current balances and total balance.
- Transaction list per account and combined, with search and filters
  (date range, category, amount, reason text).
- Monthly income/expense summary and per-category breakdown with simple
  charts; Jalali month boundaries.
- Export of transactions (for example CSV) if the owner wants it.

### 5.7 Manual entries: out of scope

The owner decided Accounting is based only on bank SMS: no manual
transactions and no cash accounts (R-027).

## 6. Data model sketch

- `bank_senders`: user, sender ID, bank name, status (proposed/approved/rejected)
- `accounts`: user, name, bank, account/card tail, currency, opening balance,
  current balance, source (SMS/manual), archived flag
- `transactions`: user, account, direction, amount (integer Rials), balance
  after, occurred at, type, counterparty, category, reason note, source
  (SMS/manual/adjustment), SMS fingerprint, review status
- `categories`: user, name, kind (income/expense), icon/color (light theme)
- `sms_rules`: per-user parsing corrections learned from the review queue

## 7. Privacy and security

- Raw SMS text is sensitive. Proposal: raw SMS stays on the phone only; only
  parsed transaction fields sync to Supabase. The review queue keeps the raw
  text locally until resolved.
- OTP and other non-transaction messages are never stored or synced.
- Sender verification: an amount is trusted only when the sender matches a
  known bank sender ID and the user approved that sender. A bank-shaped
  message from an unknown sender goes to the review queue, never straight
  into the ledger (spoofing protection).
- Distribution note: if Locket is ever published on Google Play, SMS
  permissions need a declared exception. Google lists "SMS-based money
  management" (apps that track and manage a budget) as an eligible
  exception for `READ_SMS`/`RECEIVE_SMS`, subject to review, and the app
  must never upload non-financial SMS. Source checked 2026-12-23:
  https://support.google.com/googleplay/android-developer/answer/10208820
- All synced rows are per-user with row-level security (R-018).
- Whether transaction data also needs end-to-end encryption like the Vault is
  part of the security design decision (see REQUIREMENTS.md open questions).

## 8. Edge cases

- Duplicate SMS delivery or re-scan: fingerprint deduplication.
- Delayed or out-of-order SMS: order by SMS timestamp; re-reconcile balances.
- Balance mismatch: warn and offer to find the gap (missed SMS, fee, manual
  entry) instead of guessing.
- Multiple accounts/cards under one sender: route by account/card tail in the
  message; ask the user when ambiguous.
- Reversed/refunded transactions: link the reversal to the original entry.
- Bank changes its SMS format: parser confidence drops, messages land in the
  review queue instead of being recorded wrongly.
- Phone replaced: new phone re-approves senders; history comes from Supabase;
  fingerprinting prevents duplicates if old SMS are restored.

## 9. Non-goals (for now)

- Direct bank API connections (SMS is the source).
- Reading SMS on Windows or iOS.
- Automatic payments or any money movement; Locket only records.
- Manual transactions and cash accounts (R-027).

## 10. Delivery milestones

| Milestone | Outcome | Status |
|---|---|---|
| M1 | Design approved by owner (this PRD) | Planned |
| M2 | Prototype screens: sender approval, accounts, transactions, reason entry, review queue | Planned |
| M3 | SMS capture + parsing for the owner's banks, offline storage | Planned |
| M4 | Supabase sync, balance reconciliation, categories/reasons | Planned |
| M5 | Smart features: suggestions, transfer detection, Notebook matching, reports | Planned |

## 11. Open questions for the owner

1. Screenshots received and analyzed (see Appendix A). The "Dima" sender is
   Bank Mellat's digital branch/app, confirmed from public sources on
   2026-12-23. Bank identification must rely on sender ID plus message
   structure, not only on a bank name inside the message body.
2. Resolved: default category list approved as proposed (Appendix B,
   R-032).
3. Reports beyond the monthly Jalali report (per-category totals, balance
   history chart, export): wanted or not?
4. When the last-5 reconciliation cannot resolve a discrepancy, how should
   the app present it, and may it record the transactions while flagging the
   balance as unconfirmed?
5. Resolved: Toman display truncates the final Rial digit (1,234 Rials
   shows as 123 Toman); internal values stay exact (R-031).

## Appendix A: Observed SMS formats (sanitized)

Analyzed from owner-provided screenshots on 2026-12-23. Real account numbers,
amounts, and one-time codes are intentionally not recorded here; the
screenshots themselves are kept outside the project repository. `<...>` marks
variable fields.

### A.1 Blu Bank (verbose)

- Transaction: brand line, then a deposit/withdrawal heading, a sentence with
  the owner's name and `<amount> Rial`, then a balance line
  (`balance: <balance> Rial`), then time and Jalali date lines using Persian
  digits and dot separators.
- No account identifier in the body: the sender maps to one account. If a
  user ever has several Blu accounts, routing needs another signal.
- Non-transaction messages from the same sender: welcome/login notices,
  campaign promotions with links and numbers (must never be parsed as
  transactions), and dynamic-password (OTP) purchase messages containing
  merchant name, amount, and a code. The code must be discarded immediately
  and never stored or synced. The owner approved using only the merchant
  name and amount from such a message, briefly and locally, to enrich the
  matching transaction's category suggestion (R-030).

### A.2 Bank Melli (compact, signed)

- Brand line (Arabic-script variants of letters), then
  `<type>: <signed amount>`, `account: <tail>`, `balance: <balance>`, and a
  `MMDD-HH:MM` stamp with no year.
- Observed types include withdrawal, transfer, and a named dividend credit,
  so the type label itself can seed the reason/category.
- Transfer amounts appear to bundle the fee into the total.

### A.3 Bank Tejarat (labeled)

- Brand line, `account: <full account number>`,
  `withdrawal/deposit: <amount> Rial`, `via: <channel>` (for example POS or
  Shetab), `balance: <balance> Rial`, full Jalali date and time on separate
  lines.
- Channel is useful metadata for categorization. Shetab amounts appear to
  bundle fees.
- Login notices from the same sender must be ignored.

### A.4 Bank Sepah (compact, typed)

- Brand line, `<type>: <amount>` (for example POS purchase, internet
  purchase), `account: <full account number>`, `balance: <balance>`, and an
  `M/DD-HH:MM` stamp with no year.
- Identical amounts can legitimately repeat minutes apart; deduplication
  must use timestamp and resulting balance, not amount alone.

### A.5 Bank Refah (compact, signed, optional description)

- Brand line (Arabic-script variants), `account <full account number>`,
  `<type> <signed amount>`, optional free-text description line (for example
  salary or pension-difference credits, including month/year in the text),
  `balance <balance>`, and stamps like `MM/DD-HH:MM` or `Y/MM/DD-HH:MM` with
  a one-digit year.
- Description lines can seed reason/category (salary, pension).

### A.6 Bank Mellat, including its Dima digital branch (compact, no brand in body)

- `account <full account number>`, `withdrawal <amount>`,
  `balance <balance>`, `YY/MM/DD-HH:MM`. No currency word, no channel, no
  counterparty.
- The Dima thread also contains welcome messages with full Jalali dates.
  Dima is Bank Mellat's digital branch/app (confirmed from public sources,
  2026-12-23), so one bank can appear under more than one sender identity;
  sender approval and account routing must handle that.
- Amounts can bundle a small fee suffix into the total.

### A.7 Cross-bank parsing rules derived from the samples

- Every observed transaction SMS includes the resulting balance, which makes
  the last-5 balance-chain reconciliation (R-022) practical.
- Normalize before parsing: Persian/Arabic-Indic/Latin digits, Arabic vs
  Persian letter variants, thousands separators, and the several date
  formats above. The Android SMS arrival timestamp is the authoritative
  time; the body date is a cross-check, especially for year-less stamps.
- Full account numbers appear in SMS bodies. Proposal: keep only a masked
  tail plus a one-way hash for routing; never sync full account numbers to
  Supabase.
- Balances frequently end in non-round Rials. Owner decision: Toman
  display truncates the final Rial digit; internal values stay exact
  (R-031).
- Fees are often bundled into the transaction amount and cannot always be
  split reliably; internal-transfer matching must tolerate a fee difference
  between the outgoing and incoming legs.

## Appendix B: Approved default categories and reasons (R-032)

A category answers "what kind of money movement is this" and drives reports.
A reason is the owner's own short explanation, free text or a predefined
label, and can link to a Notebook item (R-023). One category per transaction;
reasons and links are optional and can be added later from the silent
notification (R-028). The owner can add, rename, or hide categories; hidden
categories keep their history.

### Income categories

Salary; Pension; Dividend (including Edalat shares); Bank profit/interest;
Refund; Received from a person; Loan received; Other income.

### Expense categories

Daily shopping and groceries; Food and restaurant; Transport and fuel;
Bills and utilities (water, electricity, gas, internet, mobile);
Housing and rent; Health and medicine; Clothing; Education;
Entertainment and subscriptions; Installment payment (linkable);
Debt repayment (linkable); Check payment (linkable); Bank fee;
Tax and insurance; Gift and charity; Transfer to a person;
Online purchase; Other expense.

### Neutral (excluded from income/expense totals)

Internal transfer between own accounts (R-025); Opening balance from the
initial import.

### Automatic suggestion rules seeded from the SMS samples

- SMS type/description naming salary, pension, or Edalat dividend suggests
  the matching income category.
- POS channel suggests Daily shopping; internet-purchase type or a merchant
  name from the OTP message (R-030) suggests Online purchase or the learned
  category for that merchant.
- Shetab/transfer channel suggests Transfer to a person, unless an equal
  incoming leg on another own account makes it an Internal transfer.
- Small round-suffix amounts bundled into a transfer suggest a fee split
  only as a suggestion, never silently.
- Learned rules from the owner's confirmations override these seeds (R-024).
