import 'package:locket/core/app_lock.dart';
import 'package:drift/drift.dart' show Value;
import 'package:locket/core/db/database.dart';
import 'package:locket/main.dart';

/// App wired to an in-memory secure store with PIN 1234 already set
/// (cheap test KDF) and an in-memory database, so shell tests enter
/// through the real unlock flow instead of the old any-PIN shell.
Future<LocketApp> testLockApp({
  String pin = '1234',
  bool seedAccounts = false,
}) async {
  final service = AppLockService(
    MemorySecureStore(),
    kdfParams: PinKdfParams.test,
  );
  await service.setupPin(pin);
  return LocketApp(
    onboardingGate: false,
    lockService: service,
    openDatabase: (_) async {
      final db = LocketDatabase.memory();
      if (seedAccounts) await seedSyntheticAccounts(db);
      return db;
    },
  );
}

AppLockService testLockService(MemorySecureStore store) =>
    AppLockService(store, kdfParams: PinKdfParams.test);

/// Seeds three synthetic bank accounts (Blu/Mellat/Melli) with
/// current-month transactions into a test database, so shell and
/// Home tests exercise the real accounts surfaces (step 5.6)
/// instead of the removed sample cards. Balances sum to
/// 501,150,000 Rial; month income 185,000,000, expense 64,200,000.
Future<void> seedSyntheticAccounts(LocketDatabase db) async {
  final now = DateTime.now().toUtc();
  Future<void> account(String id, String bank, String tail, int balanceRial) =>
      db
          .into(db.bankAccounts)
          .insert(
            BankAccountsCompanion.insert(
              id: id,
              createdAt: now,
              updatedAt: now,
              bank: bank,
              accountTail: Value(tail),
              balanceRial: Value(balanceRial),
              lastBalanceAt: Value(now),
              senderId: Value('sender-$bank'),
            ),
          );
  await account('account:blu:0001', 'blu', '0001', 284500000);
  await account('account:mellat:0002', 'mellat', '0002', 166500000);
  await account('account:melli:0003', 'melli', '0003', 50150000);
  Future<void> tx(
    String id,
    String accountId,
    String direction,
    int amountRial, {
    String? typeHint,
    String? merchant,
    int hoursAgo = 1,
  }) => db
      .into(db.bankTransactions)
      .insert(
        BankTransactionsCompanion.insert(
          id: id,
          createdAt: now,
          updatedAt: now,
          accountId: accountId,
          senderId: 'sender',
          fingerprint: id,
          direction: direction,
          amountRial: amountRial,
          typeHint: Value(typeHint),
          merchant: Value(merchant),
          occurredAt: now.subtract(Duration(hours: hoursAgo)),
        ),
      );
  await tx(
    'tx-seed-salary',
    'account:blu:0001',
    'credit',
    185000000,
    typeHint: 'salary',
  );
  await tx(
    'tx-seed-shop',
    'account:blu:0001',
    'debit',
    64200000,
    typeHint: 'purchase',
    hoursAgo: 2,
  );
}
