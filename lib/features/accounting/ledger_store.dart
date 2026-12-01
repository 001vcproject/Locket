import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../../core/storage/local_store.dart';
import '../sms/sms_parser.dart';
import 'bank_account_card.dart';

/// One ledger document for a bank account. The balance shown on a card
/// is always the sum of its account's documents (R-032, R-039); there
/// is no other source of history and no way to set a balance directly.
class LedgerDocument {
  LedgerDocument({
    required this.id,
    required this.accountId,
    required this.kind,
    required this.amountToman,
    this.statedBalanceToman,
    this.smsDateMillis,
    required this.description,
    required this.createdAtMillis,
  });

  final String id;
  final String accountId;
  final String kind;
  final int amountToman;
  final int? statedBalanceToman;
  final int? smsDateMillis;
  final String description;
  final int createdAtMillis;

  factory LedgerDocument.fromJson(Map<String, dynamic> json) {
    return LedgerDocument(
      id: json['id'] as String? ?? '',
      accountId: json['accountId'] as String? ?? '',
      kind: json['kind'] as String? ?? '',
      amountToman: (json['amountToman'] as num?)?.toInt() ?? 0,
      statedBalanceToman: (json['statedBalanceToman'] as num?)?.toInt(),
      smsDateMillis: (json['smsDateMillis'] as num?)?.toInt(),
      description: json['description'] as String? ?? '',
      createdAtMillis: (json['createdAtMillis'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'accountId': accountId,
      'kind': kind,
      'amountToman': amountToman,
      'statedBalanceToman': statedBalanceToman,
      'smsDateMillis': smsDateMillis,
      'description': description,
      'createdAtMillis': createdAtMillis,
    };
  }
}

/// Ledger storage on top of the JSON store (SharedPreferences).
/// The store backend is injectable so tests can use an in-memory fake.
///
/// Balance rule (R-032, R-037): the balance of an account is the sum of
/// its ledger documents. It is never written directly. The only writes
/// are: an 'opening' document when an account is created, a
/// 'transaction' document per bank SMS, and an 'adjustment' document
/// when the stated bank balance differs from the ledger sum — the bank
/// balance wins. The account's balanceToman field is only a cached copy
/// of that sum, refreshed by these functions for display.
class LedgerStore {
  LedgerStore({LedgerBackend? backend})
      : _backend = backend ?? JsonStore();

  final LedgerBackend _backend;

  static const String accountsKey = 'bank_accounts';
  static const String documentsKey = 'ledger_documents';
  static const String processedSmsKey = 'processed_sms';
  static const String monitoredSendersKey = 'monitored_sms_senders';
  static const String ignoredSendersKey = 'ignored_sms_senders';

  String _newId(String prefix) {
    return '$prefix-${DateTime.now().millisecondsSinceEpoch}-'
        '${Random().nextInt(1 << 32)}';
  }

  Future<List<BankAccount>> loadAccounts() async {
    final list = await _backend.loadList(accountsKey);
    return list.map(BankAccount.fromJson).toList();
  }

  Future<void> saveAccounts(List<BankAccount> accounts) async {
    await _backend.saveList(
      accountsKey,
      accounts.map((a) => a.toJson()).toList(),
    );
  }

  Future<List<LedgerDocument>> loadDocuments() async {
    final list = await _backend.loadList(documentsKey);
    return list.map(LedgerDocument.fromJson).toList();
  }

  Future<void> saveDocuments(List<LedgerDocument> documents) async {
    await _backend.saveList(
      documentsKey,
      documents.map((d) => d.toJson()).toList(),
    );
  }

  /// Pure sum of one account's documents. This is the account balance.
  static int balanceOf(List<LedgerDocument> documents, String accountId) {
    var sum = 0;
    for (final doc in documents) {
      if (doc.accountId == accountId) {
        sum += doc.amountToman;
      }
    }
    return sum;
  }

  Future<int> accountBalance(String accountId) async {
    return balanceOf(await loadDocuments(), accountId);
  }

  Future<List<LedgerDocument>> documentsForAccount(String accountId) async {
    final docs = await loadDocuments();
    final own = docs.where((d) => d.accountId == accountId).toList();
    own.sort((a, b) => b.createdAtMillis.compareTo(a.createdAtMillis));
    return own;
  }

  Future<BankAccount?> findAccountByBankAndClue(
    String bankName,
    String? clue,
  ) async {
    final accounts = await loadAccounts();
    for (final account in accounts) {
      if (account.bankName == bankName &&
          account.accountClue == (clue ?? '')) {
        return account;
      }
    }
    return null;
  }

  Future<BankAccount?> findAccountBySender(String sender) async {
    final accounts = await loadAccounts();
    for (final account in accounts) {
      if (account.sender == sender) {
        return account;
      }
    }
    return null;
  }

  Future<List<String>> loadMonitoredSenders() async {
    return _backend.loadStringList(monitoredSendersKey);
  }

  Future<void> saveMonitoredSenders(List<String> senders) async {
    await _backend.saveStringList(monitoredSendersKey, senders);
  }

  Future<List<String>> loadIgnoredSenders() async {
    return _backend.loadStringList(ignoredSendersKey);
  }

  Future<void> saveIgnoredSenders(List<String> senders) async {
    await _backend.saveStringList(ignoredSendersKey, senders);
  }

  Future<List<String>> _loadProcessedSms() async {
    return _backend.loadStringList(processedSmsKey);
  }

  /// Creates the account for a confirmed bank sender, or returns the
  /// existing account when the same bank and account clue already exist
  /// (R-036: no duplicates; one bank can have several accounts when the
  /// clue differs). A matching ledger account entry is created at the
  /// same time (R-035) and the opening balance is recorded as an
  /// 'opening' document from the newest stated balance (R-037). Older
  /// transactions are never recorded.
  Future<BankAccount> createAccountFromSender({
    required String sender,
    required String bankName,
    String? clue,
    String? cardNumber,
    String? accountNumber,
    required int openingBalance,
    required int smsDateMillis,
  }) async {
    final existing = await findAccountByBankAndClue(bankName, clue);
    if (existing != null) {
      return existing;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final id = _newId('acc');
    final account = BankAccount(
      id: id,
      bankName: bankName,
      cardNumber: cardNumber ?? '',
      accountNumber: accountNumber ?? '',
      iban: '',
      balanceToman: openingBalance,
      sender: sender,
      accountClue: clue ?? '',
      ledgerAccountId: 'ledger-$id',
      createdAtMillis: now,
    );
    final opening = LedgerDocument(
      id: _newId('doc'),
      accountId: id,
      kind: 'opening',
      amountToman: openingBalance,
      statedBalanceToman: openingBalance,
      smsDateMillis: smsDateMillis,
      description: 'Opening balance from SMS',
      createdAtMillis: now,
    );
    final accounts = await loadAccounts();
    accounts.add(account);
    await saveAccounts(accounts);
    final documents = await loadDocuments();
    documents.add(opening);
    await saveDocuments(documents);
    return account;
  }

  String _smsHash(String sender, int smsDateMillis, String body) {
    final bytes = utf8.encode('$sender|$smsDateMillis|$body');
    return sha256.convert(bytes).toString();
  }

  /// Applies one bank SMS to an account. OTP and advertising messages
  /// are ignored and never create a transaction or an account. A message
  /// already processed (same sender, date and body) is skipped, so a
  /// re-scan never records a transaction twice. A transaction document
  /// carries the signed amount; when the stated bank balance differs
  /// from the new ledger sum, an 'adjustment' document corrects the
  /// difference so the ledger sum equals the bank balance (the bank
  /// wins, R-037). Returns the account with its cached balance
  /// refreshed to the new ledger sum.
  Future<BankAccount> applyBankSms({
    required BankAccount account,
    required String sender,
    required String body,
    required int smsDateMillis,
    int? parsedAmount,
    int? statedBalance,
  }) async {
    final processed = await _loadProcessedSms();
    final hash = _smsHash(sender, smsDateMillis, body);
    if (processed.contains(hash)) {
      return account;
    }
    processed.add(hash);
    await _backend.saveStringList(processedSmsKey, processed);
    if (isOtpOrAd(body)) {
      return account;
    }
    if (parsedAmount == null && statedBalance == null) {
      return account;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final documents = await loadDocuments();
    if (parsedAmount != null && parsedAmount != 0) {
      documents.add(
        LedgerDocument(
          id: _newId('doc'),
          accountId: account.id,
          kind: 'transaction',
          amountToman: parsedAmount,
          statedBalanceToman: statedBalance,
          smsDateMillis: smsDateMillis,
          description: 'Bank SMS',
          createdAtMillis: now,
        ),
      );
    }
    var sum = balanceOf(documents, account.id);
    if (statedBalance != null && statedBalance != sum) {
      documents.add(
        LedgerDocument(
          id: _newId('doc'),
          accountId: account.id,
          kind: 'adjustment',
          amountToman: statedBalance - sum,
          statedBalanceToman: statedBalance,
          smsDateMillis: smsDateMillis,
          description: 'Adjustment to stated bank balance',
          createdAtMillis: now + 1,
        ),
      );
      sum = statedBalance;
    }
    await saveDocuments(documents);
    final updated = BankAccount(
      id: account.id,
      bankName: account.bankName,
      cardNumber: account.cardNumber,
      accountNumber: account.accountNumber,
      iban: account.iban,
      balanceToman: sum,
      sender: account.sender,
      accountClue: account.accountClue,
      ledgerAccountId: account.ledgerAccountId,
      createdAtMillis: account.createdAtMillis,
    );
    final accounts = await loadAccounts();
    final index = accounts.indexWhere((a) => a.id == account.id);
    if (index >= 0) {
      accounts[index] = updated;
      await saveAccounts(accounts);
    }
    return updated;
  }
}
