# Notebook Module - Product Requirements (Draft)

Status: Draft for owner brainstorming. Confirmed requirements live in
`REQUIREMENTS.md` (R-014, R-015, R-016). Everything below is a proposal until
the owner approves it and it is recorded as a requirement.

## 1. Purpose

A fast capture notebook, similar in spirit to Google Keep, synced across the
owner's devices through Supabase, and smart enough to manage to-dos,
reminders, debts, installments, and checks, linked to Accounting
transactions.

## 2. Proposed note model

- Note types: plain text note, checklist (to-do), and structured financial
  items (debt, installment plan, check). A plain note can be converted into
  a checklist or a financial item.
- Organization is minimal by owner preference (R-036): pin, archive,
  full-text search, trash with restore, and simple type filters. No labels
  or colors by default. Jalali dates, Asia/Tehran time.
- Text and checklists only for now (R-033); image, voice, and file
  attachments are deferred.
- Smart capture: when the owner writes a date, time, or amount in a note,
  the app offers to turn it into a reminder or a financial item instead of
  forcing a form first.

## 3. Reminders (broad, per owner direction R-034)

Reminder kinds: birthday; appointment or meeting with a person; wedding
anniversary; death anniversary or memorial; bill due date; rent due date;
document expiry (passport, driving licence, insurance, warranty);
subscription renewal; medication; vehicle service; travel or ticket date;
follow-up call or task; custom.

- One-time and recurring reminders (daily, weekly, monthly Jalali, yearly
  Jalali for birthdays and anniversaries, custom).
- Advance notice chosen per reminder (for example 7 days, 3 days, 1 day,
  same day) and snooze.
- Person-linked reminders name the person; birthdays can show the age
  turning.
- Financial items remind before their due date by default.
- Upcoming and overdue reminders are listed on the Notebook home, not only
  sent as notifications.

## 4. Proposed financial items

- Debt: direction (I owe / owed to me), person, amount, due date, optional
  partial payments, status (open, settled, overdue).
- Installment plan: total, number of installments, amount per installment,
  first due date, interval; each installment tracked separately
  (paid, due, overdue), with remaining balance.
- Check: direction (issued / received), amount, due date, bank, check
  number tail, status (pending, cleared, bounced, returned).
- People: debts and checks can name a person, so the owner can see the net
  position per person.
- Proposed extra fields, all optional so entry stays minimal: lender or
  bank for an installment; counterparty and account for a check; a short
  note on any financial item; late-fee note on an installment. Required
  fields stay few: amount, due date, and direction or plan shape.

## 5. Proposed link to Accounting

- When a bank transaction amount is close to an open installment, check, or
  debt amount near its due date, the app suggests linking them; linking
  always requires owner confirmation and never happens automatically
  (R-035).
- Confirming marks the installment/debt/check as paid and sets the
  transaction category and reason automatically.
- Partial or different-amount payments can still be linked manually, with
  the remaining amount kept open.
- Overdue items surface in the Notebook home and in reminders, not buried
  in notes.

## 6. Owner decisions recorded

- Text and checklists only for now (R-033).
- Reminders are broad life-event reminders, not only financial (R-034).
- Transaction linking always needs owner confirmation, suggested on
  near-amount matches (R-035).
- Minimal organization: pin, archive, search, type filters (R-036).

## 7. Still open

- Confirm the proposed extra optional financial fields.
- Reminder advance-notice defaults per kind.
