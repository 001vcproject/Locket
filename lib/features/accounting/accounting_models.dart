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
    this.lowBalanceThresholdToman,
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

  /// Per-card low-balance threshold in Toman (R-111/R-128, D-143):
  /// the low-balance notification (Phase 3) fires once when the
  /// balance drops under it and re-arms only after the balance goes
  /// back above. Null means the default threshold applies
  /// (defaultLowBalanceThresholdToman). Editable in the card details.
  final int? lowBalanceThresholdToman;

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
      lowBalanceThresholdToman:
          (json['lowBalanceThresholdToman'] as num?)?.toInt(),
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
      if (lowBalanceThresholdToman != null)
        'lowBalanceThresholdToman': lowBalanceThresholdToman,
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
    int? lowBalanceThresholdToman,
    bool clearLowBalanceThreshold = false,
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
      lowBalanceThresholdToman: clearLowBalanceThreshold
          ? null
          : (lowBalanceThresholdToman ?? this.lowBalanceThresholdToman),
    );
  }
}

/// The low-balance threshold used when a card has none of its own
/// (D-143): 1,000,000 Toman, editable per card in the details view.
const int defaultLowBalanceThresholdToman = 1000000;

/// The threshold that applies to [account]: its own value when set,
/// otherwise the default (D-143).
int lowBalanceThresholdFor(BankAccount account) {
  return account.lowBalanceThresholdToman ?? defaultLowBalanceThresholdToman;
}

class OtherAsset {
  OtherAsset({
    required this.kind,
    required this.name,
    required this.amount,
    this.id = '',
    this.updatedAtMillis = 0,
    this.symbol = '',
    this.unit = '',
    this.rateKey = '',
    this.purchasePriceToman,
    this.purchaseAtMillis,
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

  /// The asset's symbol for kinds that have one: 'USD' for fiat
  /// currency, 'BTC'/'SOL' for crypto, '' for plain cash and gold
  /// (R-132). Legacy rows get a value inferred from their name on
  /// load (see [fromLegacyJson]) so old data prices itself the same
  /// way new data does.
  final String symbol;

  /// The measuring unit: 'toman' (plain cash), 'gram' (gold),
  /// 'coin', 'fiat', 'crypto'. Empty on legacy rows and derived from
  /// [kind] by [unitOrNull]; new rows always store it explicitly.
  final String unit;

  /// Which rate prices this asset: 'gold', 'dollar', 'emami',
  /// 'bahar', 'half', 'quarter', 'btc', 'sol', or '' for plain Toman
  /// cash (R-112: the link is a chosen field, never guessed from the
  /// name at display time). Legacy rows get it inferred on load.
  final String rateKey;

  /// Optional purchase price in Toman for the profit/loss figure
  /// (R-132). Null = unknown: no P/L is shown, never a fake 0.
  final int? purchasePriceToman;

  /// When it was purchased, epoch millis. Null = unknown.
  final int? purchaseAtMillis;

  factory OtherAsset.fromJson(Map<String, dynamic> json) {
    return OtherAsset.fromLegacyJson(
      kind: json['kind'] as String? ?? 'cash',
      name: json['name'] as String? ?? '',
      amount: (json['amount'] as num?)?.toDouble() ?? 0,
      id: json['id'] as String? ?? '',
      updatedAtMillis: (json['updatedAtMillis'] as num?)?.toInt() ?? 0,
      symbol: json['symbol'] as String?,
      unit: json['unit'] as String?,
      rateKey: json['rateKey'] as String?,
      purchasePriceToman: (json['purchasePriceToman'] as num?)?.toInt(),
      purchaseAtMillis: (json['purchaseAtMillis'] as num?)?.toInt(),
    );
  }

  /// The single load path for stored rows, legacy and new (the lazy
  /// migration, R-132): a row saved before the Phase 2 fields existed
  /// carries no symbol/unit/rateKey, so they are derived here by rule
  /// from the legacy [kind] and [name] — never guessed at display
  /// time. New rows carry the fields and pass them through. A legacy
  /// crypto row whose name names no known symbol keeps an empty
  /// symbol and rateKey: it shows "no rate" until the owner picks the
  /// symbol once in the edit sheet.
  factory OtherAsset.fromLegacyJson({
    required String kind,
    required String name,
    required double amount,
    required String id,
    required int updatedAtMillis,
    String? symbol,
    String? unit,
    String? rateKey,
    int? purchasePriceToman,
    int? purchaseAtMillis,
  }) {
    var resolvedSymbol = symbol ?? '';
    var resolvedUnit = unit ?? '';
    var resolvedRateKey = rateKey ?? '';
    if (rateKey == null || unit == null) {
      switch (kind) {
        case 'cash':
          resolvedUnit = resolvedUnit.isNotEmpty ? resolvedUnit : 'toman';
          resolvedRateKey = resolvedRateKey.isNotEmpty ? resolvedRateKey : '';
          break;
        case 'dollar':
          resolvedUnit = resolvedUnit.isNotEmpty ? resolvedUnit : 'fiat';
          resolvedSymbol = resolvedSymbol.isNotEmpty ? resolvedSymbol : 'USD';
          resolvedRateKey = resolvedRateKey.isNotEmpty ? resolvedRateKey : 'dollar';
          break;
        case 'gold':
          resolvedUnit = resolvedUnit.isNotEmpty ? resolvedUnit : 'gram';
          resolvedRateKey = resolvedRateKey.isNotEmpty ? resolvedRateKey : 'gold';
          break;
        case 'cryptocurrency':
          resolvedUnit = resolvedUnit.isNotEmpty ? resolvedUnit : 'crypto';
          if (resolvedSymbol.isEmpty) {
            resolvedSymbol = inferCryptoSymbol(name);
          }
          resolvedRateKey = resolvedRateKey.isNotEmpty
              ? resolvedRateKey
              : cryptoRateKeyForSymbol(resolvedSymbol);
          break;
      }
    }
    return OtherAsset(
      kind: kind,
      name: name,
      amount: amount,
      id: id,
      updatedAtMillis: updatedAtMillis,
      symbol: resolvedSymbol,
      unit: resolvedUnit,
      rateKey: resolvedRateKey,
      purchasePriceToman: purchasePriceToman,
      purchaseAtMillis: purchaseAtMillis,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'kind': kind,
      'name': name,
      'amount': amount,
      'id': id,
      'updatedAtMillis': updatedAtMillis,
      'symbol': symbol,
      'unit': unit,
      'rateKey': rateKey,
      if (purchasePriceToman != null)
        'purchasePriceToman': purchasePriceToman,
      if (purchaseAtMillis != null) 'purchaseAtMillis': purchaseAtMillis,
    };
  }

  OtherAsset copyWith({
    String? kind,
    String? name,
    double? amount,
    String? id,
    int? updatedAtMillis,
    String? symbol,
    String? unit,
    String? rateKey,
    int? purchasePriceToman,
    bool clearPurchasePrice = false,
    int? purchaseAtMillis,
    bool clearPurchaseAt = false,
  }) {
    return OtherAsset(
      kind: kind ?? this.kind,
      name: name ?? this.name,
      amount: amount ?? this.amount,
      id: id ?? this.id,
      updatedAtMillis: updatedAtMillis ?? this.updatedAtMillis,
      symbol: symbol ?? this.symbol,
      unit: unit ?? this.unit,
      rateKey: rateKey ?? this.rateKey,
      purchasePriceToman: clearPurchasePrice
          ? null
          : (purchasePriceToman ?? this.purchasePriceToman),
      purchaseAtMillis: clearPurchaseAt
          ? null
          : (purchaseAtMillis ?? this.purchaseAtMillis),
    );
  }
}

/// Best-effort symbol inference for legacy crypto rows, from the
/// free-text name (R-132 migration): 'sol'/'solana' -> SOL, 'btc'/
/// 'bitcoin' -> BTC. Anything else keeps '' — the edit sheet asks
/// the owner once. Never used for new rows (they store the symbol).
String inferCryptoSymbol(String name) {
  final lowered = name.toLowerCase();
  if (lowered.contains('sol')) {
    return 'SOL';
  }
  if (lowered.contains('btc') || lowered.contains('bitcoin')) {
    return 'BTC';
  }
  return '';
}

/// Maps a crypto symbol to its rateKey ('BTC' -> 'btc'). Unknown
/// symbols map to '' (no rate).
String cryptoRateKeyForSymbol(String symbol) {
  switch (symbol.toUpperCase()) {
    case 'BTC':
      return 'btc';
    case 'SOL':
      return 'sol';
    default:
      return '';
  }
}
