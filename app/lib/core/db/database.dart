import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

part 'database.g.dart';

/// Sync-ready columns shared by every synced table (D-012, R-048):
/// client-generated UUID primary key, optional owner id, creation and
/// update timestamps, and soft delete instead of physical removal.
mixin SyncColumns on Table {
  TextColumn get id => text()();
  TextColumn get userId => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Small local key/value store for device-only metadata (schema markers,
/// device id, ...). Never synced.
class AppMeta extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {key};
}

/// Idempotent offline queue of pending sync operations (R-048).
/// Module tables arrive in phases 5-7; the queue shape is fixed now so
/// every later write can enqueue its sync operation in the same
/// transaction.
class SyncOutbox extends Table with SyncColumns {
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get operation => text()();
  TextColumn get payload => text()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
}

/// Persisted app settings (step 4.5): one row per setting key,
/// value encoded as text ('true'/'false', integer, or choice
/// label). Sync-ready like module tables so preferences can sync
/// in phase 8 and travel inside encrypted backups (step 4.4
/// exports every user table). The row id is deterministic
/// ('setting:' + key) so the same setting merges across devices.
class AppSettings extends Table with SyncColumns {
  TextColumn get settingKey => text()();
  TextColumn get value => text()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {settingKey},
  ];
}

/// Parsed bank-SMS items awaiting sender approval / reconciliation
/// (step 5.2). Raw SMS text is never stored (R-047): only parsed
/// fields, the masked tail and a one-way fingerprint for dedupe
/// (R-043). Status: pendingReview | ignored (non-transaction) |
/// converted (recorded as a transaction, step 5.3) | rejected
/// (sender rejected, held in the separate review section).
/// Sync-ready like module tables; raw text never syncs.
class SmsInboxItems extends Table with SyncColumns {
  TextColumn get sender => text()();
  TextColumn get bank => text()();
  TextColumn get kind => text()();
  TextColumn get fingerprint => text()();
  DateTimeColumn get receivedAt => dateTime()();
  TextColumn get status => text()();
  TextColumn get direction => text().nullable()();
  IntColumn get amountRial => integer().nullable()();
  IntColumn get balanceRial => integer().nullable()();
  IntColumn get feeRial => integer().nullable()();
  TextColumn get accountTail => text().nullable()();
  TextColumn get typeHint => text().nullable()();
  TextColumn get merchant => text().nullable()();
  TextColumn get description => text().nullable()();
  TextColumn get issues => text().nullable()();

  /// In-text Jalali stamp resolved to an instant (step 5.5,
  /// R-042 time authority); null when the SMS carried no stamp.
  DateTimeColumn get inTextAt => dateTime().nullable()();

  /// Channel text when the SMS carried one (step 5.7 detail +
  /// category seed rules, Appendix B).
  TextColumn get channel => text().nullable()();

  /// For OTP hints (step 5.9, R-030): the purchase transaction
  /// this hint enriched. Status becomes 'enriched' on a match or
  /// 'expired' (merchant/amount wiped) when no purchase matches
  /// in time. The OTP code itself has no column anywhere.
  TextColumn get linkedTransactionId => text().nullable()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {fingerprint},
  ];
}

/// SMS sender registry (step 5.3, R-010/R-021): one row per sender
/// ID ever seen. Status: pending | approved | rejected. Nothing is
/// tracked before approval; rejected senders stay in their own
/// section for later reconsideration and are never re-proposed.
/// [bank] is the parser's guess until the owner confirms by
/// approving. Sync-ready like module tables.
class SmsSenders extends Table with SyncColumns {
  TextColumn get senderId => text()();
  TextColumn get bank => text()();
  TextColumn get status => text()();
  DateTimeColumn get firstSeenAt => dateTime()();
  DateTimeColumn get lastSeenAt => dateTime()();
  IntColumn get messageCount => integer().withDefault(const Constant(0))();

  @override
  List<Set<Column>> get uniqueKeys => [
    {senderId},
  ];
}

/// Bank accounts derived from approved-sender SMS (step 5.3
/// minimal schema; the real accounts screen is step 5.6). Only the
/// masked tail is stored (R-047); a sender whose messages carry no
/// tail (Blu) routes to a sender-scoped account with a null tail.
/// Money is exact Rial (R-029/R-031).
class BankAccounts extends Table with SyncColumns {
  TextColumn get bank => text()();
  TextColumn get accountTail => text().nullable()();

  /// Owner-chosen card name (step 5.6 rename); null shows the bank
  /// name from the registry.
  TextColumn get displayName => text().nullable()();
  IntColumn get balanceRial => integer().nullable()();
  DateTimeColumn get lastBalanceAt => dateTime().nullable()();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();

  /// Per-card settings (step 5.6): hidden cards leave the main
  /// list and the total; [countedInTotal] excludes a visible card
  /// from the total only; [notifyTransactions] gates the silent
  /// per-transaction notification for this account.
  BoolColumn get hidden => boolean().withDefault(const Constant(false))();
  BoolColumn get countedInTotal =>
      boolean().withDefault(const Constant(true))();
  BoolColumn get notifyTransactions =>
      boolean().withDefault(const Constant(true))();

  /// SMS sender that created this account (step 5.6 sender link);
  /// null for accounts created before the column existed, the
  /// settings sheet then derives it from transactions.
  TextColumn get senderId => text().nullable()();
}

/// Recorded transactions from approved-sender SMS (step 5.3
/// minimal schema; list/detail/categories are step 5.7,
/// reconciliation step 5.5). Exact Rial, masked tail only via the
/// account, stable SMS fingerprint for dedupe (R-043). Source is
/// 'sms' now; the system balance adjustment (R-041) joins later.
class BankTransactions extends Table with SyncColumns {
  TextColumn get accountId => text()();
  TextColumn get senderId => text()();
  TextColumn get fingerprint => text()();
  TextColumn get direction => text()();
  IntColumn get amountRial => integer()();
  IntColumn get balanceRial => integer().nullable()();
  IntColumn get feeRial => integer().nullable()();
  TextColumn get typeHint => text().nullable()();
  TextColumn get merchant => text().nullable()();
  TextColumn get description => text().nullable()();
  DateTimeColumn get occurredAt => dateTime()();
  TextColumn get source => text().withDefault(const Constant('sms'))();
  TextColumn get status => text().withDefault(const Constant('recorded'))();
  TextColumn get categoryId => text().nullable()();
  TextColumn get reason => text().nullable()();

  /// In-text stamp instant (step 5.5); [occurredAt] stays the
  /// arrival time. Ordering authority: balance chain, then
  /// in-text time, then arrival (R-042).
  DateTimeColumn get inTextAt => dateTime().nullable()();

  /// Position in the reconciled balance chain (step 5.5); null
  /// until the account has been reconciled.
  IntColumn get chainSeq => integer().nullable()();

  /// Channel text copied from the SMS (step 5.7).
  TextColumn get channel => text().nullable()();

  /// How [categoryId] was set (step 5.7): 'owner' (picked or
  /// accepted by the owner, teaches suggestions), 'internal'
  /// (internal-transfer marking), null when uncategorized.
  /// Suggestions are never written without owner confirmation
  /// (R-024).
  TextColumn get categorySource => text().nullable()();

  /// Internal-transfer pair id (step 5.7, R-025): both legs of a
  /// matched out/in pair across own accounts share one group id
  /// and leave income/expense totals.
  TextColumn get transferGroupId => text().nullable()();

  /// Owner unmarked this leg as an internal transfer; detection
  /// must not re-mark it (step 5.7).
  BoolColumn get transferRejected =>
      boolean().withDefault(const Constant(false))();

  /// Where [merchant] came from (step 5.9, R-030): 'otp' when
  /// enriched from a dynamic-password SMS (merchant + amount
  /// only, code discarded), null/'sms' otherwise. Drives the
  /// online-purchase category seed (Appendix B).
  TextColumn get merchantSource => text().nullable()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {fingerprint},
  ];
}

/// Transaction categories (step 5.7, R-032): the approved
/// Appendix B income/expense/neutral lists seeded with
/// deterministic ids ('category:slug'), plus owner-added rows.
/// The owner can add, rename or hide categories; hidden ones
/// keep their history. [name] is Persian user-facing text.
/// Sync-ready like module tables.
class TxCategories extends Table with SyncColumns {
  TextColumn get name => text()();

  /// income | expense | neutral.
  TextColumn get kind => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  BoolColumn get isSystem => boolean().withDefault(const Constant(false))();
  BoolColumn get hidden => boolean().withDefault(const Constant(false))();
}

/// Learned category suggestions (step 5.7, R-024): one row per
/// merchant/description token the owner categorized, with how
/// often that token meant that category. Learned rules override
/// the Appendix B seed rules. Tokens are normalized words only;
/// no raw SMS text is stored (R-047).
class CategoryLearnings extends Table with SyncColumns {
  TextColumn get token => text()();
  TextColumn get categoryId => text()();
  IntColumn get weight => integer().withDefault(const Constant(1))();
  DateTimeColumn get lastUsedAt => dateTime()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {token, categoryId},
  ];
}

/// Balance discrepancies found by reconciliation (step 5.5,
/// R-022/R-041): the chain expected one balance, the bank SMS
/// reported another (a missing SMS, a duplicate, a bundled fee).
/// Never fixed silently: status moves open -> reviewed/rejected
/// by the owner, or open -> adjusted only after the owner
/// confirms the system-computed adjustment transaction (R-041);
/// resolved means a later SMS closed the chain by itself.
/// Amounts are exact Rial. One row per discrepant transaction
/// (deterministic id), so re-reconciliation is idempotent.
class BalanceDiscrepancies extends Table with SyncColumns {
  TextColumn get accountId => text()();
  TextColumn get transactionId => text()();
  TextColumn get previousTransactionId => text().nullable()();
  TextColumn get kind => text()();
  IntColumn get expectedRial => integer()();
  IntColumn get actualRial => integer()();
  IntColumn get diffRial => integer()();
  TextColumn get status => text().withDefault(const Constant('open'))();
  TextColumn get adjustmentTransactionId => text().nullable()();
  DateTimeColumn get detectedAt => dateTime()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {transactionId},
  ];
}

/// Notebook notes (step 6.1, R-014/R-033/R-036): text notes and
/// checklists only, no attachments, no labels or colors. Kind is
/// 'text' or 'checklist'; checklist rows live in
/// [NoteChecklistItems]. Organization stays minimal: [pinned],
/// [archived], search and simple type filters. Trashing sets the
/// sync soft-delete column (deletedAt) so a trashed note can be
/// restored; permanent delete removes the row for real.
class Notes extends Table with SyncColumns {
  TextColumn get kind => text().withDefault(const Constant('text'))();
  TextColumn get title => text().withDefault(const Constant(''))();
  TextColumn get body => text().withDefault(const Constant(''))();
  BoolColumn get pinned => boolean().withDefault(const Constant(false))();
  BoolColumn get archived => boolean().withDefault(const Constant(false))();
}

/// One checklist row of a checklist note (step 6.1, R-033).
/// [sortOrder] is the owner-visible order (reorderable in the
/// editor); done rows keep their place, struck through.
class NoteChecklistItems extends Table with SyncColumns {
  TextColumn get noteId => text()();
  TextColumn get itemText => text().withDefault(const Constant(''))();
  BoolColumn get done => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}

/// Notebook reminders (step 6.2, R-034): broad life reminders
/// (birthday, appointment, anniversary, memorial, bill, rent,
/// document/insurance expiry, subscription, medication, car
/// service, travel, follow-up, custom). The anchor due date is
/// stored as Jalali fields plus Tehran wall-clock time so yearly
/// and monthly recurrence stays exact across month lengths and
/// leap years; occurrences are computed, never stored. Lunar and
/// Gregorian calendars are deferred by the owner. [amountToman]
/// is the optional owner-entered amount in integer Toman (bills);
/// it never touches Accounting. [birthYear] (Jalali) drives the
/// turning-age label for birthdays. [lastDoneAt] is the instant
/// of the latest completed occurrence, so a repeating reminder
/// advances instead of closing; [status] 'done' is terminal for
/// one-time reminders. [snoozedUntil] moves only the next
/// notification, never the due date.
class Reminders extends Table with SyncColumns {
  TextColumn get kind => text().withDefault(const Constant('custom'))();
  TextColumn get title => text()();
  TextColumn get personName => text().nullable()();
  TextColumn get note => text().nullable()();
  IntColumn get dueYear => integer()();
  IntColumn get dueMonth => integer()();
  IntColumn get dueDay => integer()();
  IntColumn get dueHour => integer().withDefault(const Constant(9))();
  IntColumn get dueMinute => integer().withDefault(const Constant(0))();

  /// none | daily | weekly | monthly | yearly (Jalali).
  TextColumn get repeat => text().withDefault(const Constant('none'))();

  /// Advance notice in minutes before the due instant.
  IntColumn get advanceMinutes => integer().withDefault(const Constant(0))();
  IntColumn get amountToman => integer().nullable()();
  IntColumn get birthYear => integer().nullable()();

  /// active | done.
  TextColumn get status => text().withDefault(const Constant('active'))();
  DateTimeColumn get lastDoneAt => dateTime().nullable()();
  DateTimeColumn get snoozedUntil => dateTime().nullable()();

  /// Bank transaction the owner confirmed as paying this
  /// reminder's occurrence (step 6.4, R-035), with the occurrence
  /// index it settled so a repeating reminder can link its next
  /// occurrence to a new transaction. Never set automatically.
  TextColumn get linkedTransactionId => text().nullable()();
  IntColumn get linkedOccurrenceIndex => integer().nullable()();

  /// Cash settlement without a bank link (step 6.5, R-046):
  /// when the owner settled an occurrence in cash, and which
  /// occurrence it was, so a repeating reminder's next
  /// occurrence can still be suggested/linked normally and the
  /// cash-settled one is never suggested again.
  DateTimeColumn get cashSettledAt => dateTime().nullable()();
  IntColumn get cashSettledOccurrenceIndex => integer().nullable()();
}

/// Notebook financial items (step 6.3): debts, installment
/// plans and checks. [kind] is 'debt' | 'installment' | 'check';
/// [direction] is 'owe' (I must pay: my debt, my installment
/// plan, a check I issued) or 'owed' (owed to me: a claim, a
/// check I received). Money is exact Rial (R-029/R-031); the
/// owner enters integer Toman. The due date is stored as Jalali
/// fields (Tehran): for installment plans it anchors the first
/// installment and later ones step [intervalMonths] Jalali
/// months, clamping to short months. [manualStatus] is only for
/// checks the owner marked 'bounced' or 'returned'; every other
/// status (open/partial/settled/overdue) is computed from
/// payments and the due date, never stored stale. [reminderId]
/// links the auto-created due-date reminder (step 6.2 reuse).
/// Only the check serial tail is kept, never a full serial.
class Obligations extends Table with SyncColumns {
  TextColumn get kind => text()();
  TextColumn get direction => text()();
  TextColumn get title => text()();
  TextColumn get personName => text().nullable()();
  IntColumn get totalRial => integer()();
  IntColumn get dueYear => integer()();
  IntColumn get dueMonth => integer()();
  IntColumn get dueDay => integer()();

  /// Installment plans only: number of installments and the
  /// Jalali-month interval between them.
  IntColumn get installmentCount => integer().nullable()();
  IntColumn get intervalMonths => integer().withDefault(const Constant(1))();

  /// Check bank or installment lender, free text (optional).
  TextColumn get bankName => text().nullable()();

  /// Last digits of the check serial (optional, tail only).
  TextColumn get serialTail => text().nullable()();
  TextColumn get note => text().nullable()();

  /// Checks only: 'bounced' | 'returned', owner-marked.
  TextColumn get manualStatus => text().nullable()();
  TextColumn get reminderId => text().nullable()();
}

/// One recorded payment against an obligation (step 6.3):
/// partial payments keep the remainder open. [settleKind] is
/// 'cash' for settlement without a bank link (step 6.5, R-046;
/// legacy 'manual' rows mean the same), and 'bank' when step 6.4
/// fills [linkedTransactionId] after owner confirmation
/// (R-035), never automatically.
/// [installmentIndex] records which installment the payment was
/// aimed at when known; remaining math is FIFO over the plan.
class ObligationPayments extends Table with SyncColumns {
  TextColumn get obligationId => text()();
  IntColumn get amountRial => integer()();
  DateTimeColumn get paidAt => dateTime()();
  TextColumn get settleKind => text().withDefault(const Constant('manual'))();
  TextColumn get linkedTransactionId => text().nullable()();
  IntColumn get installmentIndex => integer().nullable()();
  TextColumn get note => text().nullable()();
}

/// Owner-rejected transaction-link suggestions (step 6.4,
/// R-035): a near-amount pair the owner dismissed is never
/// suggested again. [targetKind] is 'obligation' or 'reminder'.
/// Confirming a link writes the payment/reminder link instead;
/// nothing here ever creates a link by itself.
class LinkRejections extends Table with SyncColumns {
  TextColumn get transactionId => text()();
  TextColumn get targetKind => text()();
  TextColumn get targetId => text()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {transactionId, targetKind, targetId},
  ];
}

/// Vault items (step 7.1, R-017/R-037): passwords, service
/// tokens and TOTP seeds (live codes are step 7.3; the kind is
/// stored ready). No separate vault lock: app PIN/fingerprint
/// entry is enough (R-037). Secrets live only inside this
/// encrypted database (and therefore inside encrypted backups);
/// they are never logged, never put in notifications and never
/// searchable. Trashing is the sync soft delete (deletedAt) so
/// restore is exact; permanent delete removes the row.
class VaultItems extends Table with SyncColumns {
  /// password | token | totp.
  TextColumn get kind => text().withDefault(const Constant('password'))();
  TextColumn get title => text()();
  TextColumn get username => text().nullable()();
  TextColumn get secret => text()();
  TextColumn get url => text().nullable()();
  TextColumn get notes => text().nullable()();
  BoolColumn get favorite => boolean().withDefault(const Constant(false))();

  /// TOTP parameters (step 7.3); defaults are the common
  /// SHA1 / 6 digits / 30 seconds. Ignored for other kinds.
  TextColumn get totpAlgorithm => text().withDefault(const Constant('sha1'))();
  IntColumn get totpDigits => integer().withDefault(const Constant(6))();
  IntColumn get totpPeriod => integer().withDefault(const Constant(30))();
  TextColumn get totpIssuer => text().nullable()();
}

/// Last-synced state per record (step 8.4, R-006/R-020/R-048):
/// the hash of the payload this device last pushed or applied,
/// its sync version and edit stamp. Change tracking diffs the
/// live tables against this shadow, so offline edits, hard
/// deletes and backup restores are all detected without triggers
/// and remote applies never echo back. Device-only: no sync
/// collection (D-018), cleared on backup restore so restored
/// state re-pushes idempotently.
class SyncShadow extends Table {
  TextColumn get collection => text()();
  TextColumn get entityId => text()();
  TextColumn get payloadHash => text()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get clientUpdatedAt => dateTime()();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {collection, entityId};
}

@DriftDatabase(
  tables: [
    AppMeta,
    SyncOutbox,
    SyncShadow,
    AppSettings,
    SmsInboxItems,
    SmsSenders,
    BankAccounts,
    BankTransactions,
    BalanceDiscrepancies,
    TxCategories,
    CategoryLearnings,
    Notes,
    NoteChecklistItems,
    Reminders,
    Obligations,
    ObligationPayments,
    LinkRejections,
    VaultItems,
  ],
)
class LocketDatabase extends _$LocketDatabase {
  LocketDatabase(super.executor);

  /// In-memory database for tests that do not exercise encryption.
  LocketDatabase.memory() : super(NativeDatabase.memory());

  @override
  int get schemaVersion => 17;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await _createIndexes();
    },
    onUpgrade: (m, from, to) async {
      // Step-by-step migrations; never drop user data.
      if (from < 1) {
        await m.createAll();
      } else {
        if (from < 2) {
          // Step 4.5: persisted settings table.
          await m.createTable(appSettings);
        }
        if (from < 3) {
          // Step 5.2: parsed SMS inbox / pending-review items.
          await m.createTable(smsInboxItems);
        }
        if (from < 4) {
          // Step 5.3: sender registry + minimal accounts/transactions.
          await m.createTable(smsSenders);
          await m.createTable(bankAccounts);
          await m.createTable(bankTransactions);
        }
        if (from < 5) {
          // Step 5.5: in-text stamp instants, chain order and
          // discrepancy records (R-022/R-041/R-042). Columns are
          // added only when their table already existed; a fresh
          // v3-or-older upgrade created the tables above with the
          // new columns already present.
          if (from >= 3) {
            await m.addColumn(smsInboxItems, smsInboxItems.inTextAt);
          }
          if (from >= 4) {
            await m.addColumn(bankTransactions, bankTransactions.inTextAt);
            await m.addColumn(bankTransactions, bankTransactions.chainSeq);
          }
          await m.createTable(balanceDiscrepancies);
        }
        if (from < 6) {
          // Step 5.6: per-card settings + sender link on accounts.
          // A pre-v4 upgrade created bank_accounts above with the
          // new columns already present.
          if (from >= 4) {
            await m.addColumn(bankAccounts, bankAccounts.hidden);
            await m.addColumn(bankAccounts, bankAccounts.countedInTotal);
            await m.addColumn(bankAccounts, bankAccounts.notifyTransactions);
            await m.addColumn(bankAccounts, bankAccounts.senderId);
          }
        }
        if (from < 7) {
          // Step 5.7: categories + learned suggestions (R-024,
          // R-032), internal-transfer marking (R-025) and the
          // SMS channel on inbox items + transactions. Tables
          // created by an older upgrade above already carry the
          // new columns.
          if (from >= 3) {
            await m.addColumn(smsInboxItems, smsInboxItems.channel);
          }
          if (from >= 4) {
            await m.addColumn(bankTransactions, bankTransactions.channel);
            await m.addColumn(
              bankTransactions,
              bankTransactions.categorySource,
            );
            await m.addColumn(
              bankTransactions,
              bankTransactions.transferGroupId,
            );
            await m.addColumn(
              bankTransactions,
              bankTransactions.transferRejected,
            );
          }
          await m.createTable(txCategories);
          await m.createTable(categoryLearnings);
        }
        if (from < 8) {
          // Step 5.9: OTP merchant enrichment link + source
          // (R-030). Tables created by an older upgrade above
          // already carry the new columns.
          if (from >= 3) {
            await m.addColumn(smsInboxItems, smsInboxItems.linkedTransactionId);
          }
          if (from >= 4) {
            await m.addColumn(
              bankTransactions,
              bankTransactions.merchantSource,
            );
          }
        }
        if (from < 9) {
          // Step 6.1: notebook notes + checklist items
          // (R-014/R-033/R-036).
          await m.createTable(notes);
          await m.createTable(noteChecklistItems);
        }
        if (from < 10) {
          // Step 6.2: notebook reminders (R-034).
          await m.createTable(reminders);
        }
        if (from < 11) {
          // Step 6.3: debts, installments, checks + payments.
          await m.createTable(obligations);
          await m.createTable(obligationPayments);
        }
        if (from < 12) {
          // Step 6.4: transaction linking with owner confirmation
          // (R-035): rejected-suggestion memory + reminder link
          // columns. A pre-v10 upgrade created reminders above
          // with the new columns already present.
          if (from >= 10) {
            final hasReminders = await customSelect(
              "SELECT name FROM sqlite_master "
              "WHERE type = 'table' AND name = 'reminders'",
            ).get();
            if (hasReminders.isNotEmpty) {
              await m.addColumn(reminders, reminders.linkedTransactionId);
              await m.addColumn(reminders, reminders.linkedOccurrenceIndex);
            }
          }
          await m.createTable(linkRejections);
        }
        if (from < 14) {
          // Step 7.1: vault items (R-017/R-037).
          await m.createTable(vaultItems);
        }
        if (from < 15) {
          // Step 7.3: TOTP parameters on vault items. A pre-v14
          // upgrade created the table above with them present.
          if (from >= 14) {
            await m.addColumn(vaultItems, vaultItems.totpAlgorithm);
            await m.addColumn(vaultItems, vaultItems.totpDigits);
            await m.addColumn(vaultItems, vaultItems.totpPeriod);
            await m.addColumn(vaultItems, vaultItems.totpIssuer);
          }
        }
        if (from < 16) {
          // Step 8.4: last-synced shadow for change tracking.
          await m.createTable(syncShadow);
        }
        if (from < 17) {
          // Step 10.2: secondary indexes for hot predicates.
          await _createIndexes();
        }
        if (from < 13) {
          // Step 6.5: cash settlement stamp on reminders (R-046).
          // A pre-v10 upgrade created reminders above with the
          // new columns already present.
          if (from >= 10) {
            final hasReminders = await customSelect(
              "SELECT name FROM sqlite_master "
              "WHERE type = 'table' AND name = 'reminders'",
            ).get();
            if (hasReminders.isNotEmpty) {
              await m.addColumn(reminders, reminders.cashSettledAt);
              await m.addColumn(
                reminders,
                reminders.cashSettledOccurrenceIndex,
              );
            }
          }
        }
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON;');
    },
  );

  /// Step 10.2: indexes for the predicates/orderings the lists,
  /// badge refresh and sync actually run. IF NOT EXISTS keeps
  /// fresh-create and upgrade paths identical.
  Future<void> _createIndexes() async {
    const statements = [
      'CREATE INDEX IF NOT EXISTS idx_tx_account_time '
          'ON bank_transactions (account_id, deleted_at, occurred_at)',
      'CREATE INDEX IF NOT EXISTS idx_tx_time '
          'ON bank_transactions (deleted_at, occurred_at)',
      'CREATE INDEX IF NOT EXISTS idx_tx_category '
          'ON bank_transactions (category_id)',
      'CREATE INDEX IF NOT EXISTS idx_tx_transfer '
          'ON bank_transactions (transfer_group_id)',
      'CREATE INDEX IF NOT EXISTS idx_sms_sender_status '
          'ON sms_inbox_items (sender, status, received_at)',
      'CREATE INDEX IF NOT EXISTS idx_checklist_note '
          'ON note_checklist_items (note_id)',
      'CREATE INDEX IF NOT EXISTS idx_payments_obligation '
          'ON obligation_payments (obligation_id)',
      'CREATE INDEX IF NOT EXISTS idx_payments_tx '
          'ON obligation_payments (linked_transaction_id)',
      'CREATE INDEX IF NOT EXISTS idx_notes_pinned '
          'ON notes (pinned, updated_at)',
      'CREATE INDEX IF NOT EXISTS idx_vault_fav '
          'ON vault_items (favorite, updated_at)',
      'CREATE INDEX IF NOT EXISTS idx_outbox_entity '
          'ON sync_outbox (entity_type, entity_id)',
      'CREATE INDEX IF NOT EXISTS idx_discrepancy_account '
          'ON balance_discrepancies (account_id, status)',
    ];
    for (final sql in statements) {
      // Guard by table/columns: a partially-migrated or stub
      // schema must not fail the whole upgrade over an index.
      final match = RegExp(r'ON (\w+) \(([^)]+)\)').firstMatch(sql)!;
      final table = match.group(1)!;
      final needed = match.group(2)!.split(',').map((c) => c.trim()).toSet();
      final info = await customSelect('PRAGMA table_info("$table");').get();
      final have = {for (final c in info) c.read<String>('name')};
      if (!have.containsAll(needed)) continue;
      await customStatement(sql);
    }
  }

  Future<int> schemaVersionQuery() async {
    final row = await customSelect('PRAGMA user_version;').getSingle();
    return row.read<int>('user_version');
  }
}

/// Applies SQLCipher-format encryption to a raw sqlite3 database handle.
///
/// Fails closed: if the bundled SQLite build has no cipher support
/// (sqlite3mc hook missing), this throws instead of silently writing a
/// plaintext database.
void applySqlCipherKey(sqlite.Database db, String passphrase) {
  if (passphrase.isEmpty) {
    throw ArgumentError.value(passphrase, 'passphrase', 'must not be empty');
  }
  if (db.select('PRAGMA cipher;').isEmpty) {
    throw StateError(
      'Encrypted SQLite (sqlite3mc) is not available in this build; '
      'refusing to open an unencrypted database.',
    );
  }
  final escaped = passphrase.replaceAll("'", "''");
  db.execute("PRAGMA cipher = 'sqlcipher';");
  db.execute('PRAGMA legacy = 4;');
  db.execute("PRAGMA key = '$escaped';");
}

/// Encrypted file executor. The passphrase is injected by the caller;
/// step 4.2 supplies the device key from secure storage. There is no
/// hardcoded production key anywhere in the app.
QueryExecutor encryptedExecutor(File file, String passphrase) {
  if (passphrase.isEmpty) {
    throw ArgumentError.value(passphrase, 'passphrase', 'must not be empty');
  }
  return NativeDatabase(
    file,
    setup: (rawDb) => applySqlCipherKey(rawDb, passphrase),
  );
}

/// Opens the production database in the app support directory, in a
/// background isolate so queries never block the UI.
Future<LocketDatabase> openLocketDatabase(String passphrase) async {
  if (passphrase.isEmpty) {
    throw ArgumentError.value(passphrase, 'passphrase', 'must not be empty');
  }
  final dir = await getApplicationSupportDirectory();
  final file = File(p.join(dir.path, 'locket.db'));
  return LocketDatabase(
    NativeDatabase.createInBackground(
      file,
      setup: (rawDb) => applySqlCipherKey(rawDb, passphrase),
    ),
  );
}
