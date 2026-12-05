/// Data models of the Accounting feature (docs/audits/AUDIT_R077.md C-S01).
///
/// [BankAccount] and [OtherAsset] used to live in the widget files
/// (bank_account_card.dart, other_assets_page.dart), so `core/sync`
/// imported a feature's presentation layer to get its models — the
/// dependency direction was inverted. The models live here now; the
/// widget files re-export this file so existing imports keep working.
library;

import 'package:material_ui/material_ui.dart';

/// The avatar letter for a bank display name. In Persian mode every
/// bank name starts with "بانک", so the first letter is always "ب"
/// and every card looks identical (U-M5). Use the first letter of the
/// distinctive word instead: "بانک تجارت" -> "ت", "Tejarat" -> "T".
String bankAvatarInitial(String displayName) {
  final words = displayName.trim().split(RegExp(r'\s+'));
  final distinctive = words.length > 1 && words.first == 'بانک'
      ? words[1]
      : words.first;
  return distinctive.isNotEmpty ? distinctive.characters.first : '?';
}

/// A bank account stored locally. Accounts are created only through SMS
/// detection, never by hand (R-033). [balanceToman] is a cached copy of
/// the ledger sum for display only: it is never written directly and is
/// updated only by the ledger functions in ledger_store.dart (R-032).
/// [expiry] is the card expiry date in MM/YY form and lives with the
/// account details. The CVV2 is deliberately NOT a field here: it is a
/// secret and lives only in the secure vault through [CvvStore] (R-063),
/// never in this JSON.
class BankAccount {
  BankAccount({
    required this.bankName,
    required this.cardNumber,
    required this.accountNumber,
    required this.iban,
    required this.balanceToman,
    this.expiry = '',
    this.id = '',
    this.sender = '',
    this.accountClue = '',
    this.ledgerAccountId = '',
    this.createdAtMillis = 0,
    this.lastSmsDateMillis,
    this.updatedAtMillis = 0,
  });

  final String bankName;
  final String cardNumber;
  final String accountNumber;
  final String iban;
  final int balanceToman;

  /// Card expiry date as MM/YY, empty when not entered. Stored in
  /// Latin digits; displayed localized like every other number (R-064).
  final String expiry;
  final String id;
  final String sender;
  final String accountClue;
  final String ledgerAccountId;
  final int createdAtMillis;

  /// Last local modification of the account details, the ordering key
  /// for last-write-wins synchronization merges (R-026). The balance
  /// is not part of this: it is the ledger sum and only the ledger
  /// moves it, per account, never as an edited field.
  final int updatedAtMillis;

  /// The newest SMS date that has actually been applied to this
  /// account's ledger. Messages strictly older than this are skipped
  /// (a late-arriving historical message must never create a stale
  /// transaction or drag the bank-wins adjustment back to an old
  /// balance). Null when no SMS has been applied yet.
  final int? lastSmsDateMillis;

  factory BankAccount.fromJson(Map<String, dynamic> json) {
    return BankAccount(
      bankName: json['bankName'] as String? ?? '',
      cardNumber: json['cardNumber'] as String? ?? '',
      accountNumber: json['accountNumber'] as String? ?? '',
      iban: json['iban'] as String? ?? '',
      balanceToman: (json['balanceToman'] as num?)?.toInt() ?? 0,
      expiry: json['expiry'] as String? ?? '',
      id: json['id'] as String? ?? '',
      sender: json['sender'] as String? ?? '',
      accountClue: json['accountClue'] as String? ?? '',
      ledgerAccountId: json['ledgerAccountId'] as String? ?? '',
      createdAtMillis: (json['createdAtMillis'] as num?)?.toInt() ?? 0,
      lastSmsDateMillis: (json['lastSmsDateMillis'] as num?)?.toInt(),
      updatedAtMillis: (json['updatedAtMillis'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'bankName': bankName,
      'cardNumber': cardNumber,
      'accountNumber': accountNumber,
      'iban': iban,
      'balanceToman': balanceToman,
      'expiry': expiry,
      'id': id,
      'sender': sender,
      'accountClue': accountClue,
      'ledgerAccountId': ledgerAccountId,
      'createdAtMillis': createdAtMillis,
      'updatedAtMillis': updatedAtMillis,
      if (lastSmsDateMillis != null) 'lastSmsDateMillis': lastSmsDateMillis,
    };
  }

  /// Copies the account with new details. There is deliberately no
  /// balanceToman parameter: the balance is the ledger sum and can only
  /// change through the ledger functions, never through an edit.
  BankAccount copyWith({
    String? bankName,
    String? cardNumber,
    String? accountNumber,
    String? iban,
    String? expiry,
    String? id,
    String? sender,
    String? accountClue,
    String? ledgerAccountId,
    int? createdAtMillis,
    int? lastSmsDateMillis,
    int? updatedAtMillis,
  }) {
    return BankAccount(
      bankName: bankName ?? this.bankName,
      cardNumber: cardNumber ?? this.cardNumber,
      accountNumber: accountNumber ?? this.accountNumber,
      iban: iban ?? this.iban,
      balanceToman: balanceToman,
      expiry: expiry ?? this.expiry,
      id: id ?? this.id,
      sender: sender ?? this.sender,
      accountClue: accountClue ?? this.accountClue,
      ledgerAccountId: ledgerAccountId ?? this.ledgerAccountId,
      createdAtMillis: createdAtMillis ?? this.createdAtMillis,
      lastSmsDateMillis: lastSmsDateMillis ?? this.lastSmsDateMillis,
      updatedAtMillis: updatedAtMillis ?? this.updatedAtMillis,
    );
  }
}

class OtherAsset {
  OtherAsset({
    required this.kind,
    required this.name,
    required this.amount,
    this.id = '',
    this.updatedAtMillis = 0,
  });

  final String kind;
  final String name;
  final double amount;

  /// Stable row id used by synchronization (R-026). Legacy rows saved
  /// without an id get one backfilled on load, so the field is never
  /// empty after a load/save round trip.
  final String id;

  /// Last local modification time, the ordering key for last-write-
  /// wins conflict resolution during synchronization.
  final int updatedAtMillis;

  factory OtherAsset.fromJson(Map<String, dynamic> json) {
    return OtherAsset(
      kind: json['kind'] as String? ?? 'cash',
      name: json['name'] as String? ?? '',
      amount: (json['amount'] as num?)?.toDouble() ?? 0,
      id: json['id'] as String? ?? '',
      updatedAtMillis: (json['updatedAtMillis'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'kind': kind,
      'name': name,
      'amount': amount,
      'id': id,
      'updatedAtMillis': updatedAtMillis,
    };
  }

  OtherAsset copyWith({
    String? kind,
    String? name,
    double? amount,
    String? id,
    int? updatedAtMillis,
  }) {
    return OtherAsset(
      kind: kind ?? this.kind,
      name: name ?? this.name,
      amount: amount ?? this.amount,
      id: id ?? this.id,
      updatedAtMillis: updatedAtMillis ?? this.updatedAtMillis,
    );
  }
}
