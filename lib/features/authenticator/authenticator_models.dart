/// Data model for the Authenticator section (R-059).
///
/// One account is one TOTP entry: an issuer, an account name, and the
/// TOTP settings (algorithm, digits, period). The secret itself is
/// never part of this model or of the JSON structure store; it lives
/// only in the secret vault (see authenticator_store.dart), exactly
/// like Notebook secrets (D-027).
library;

import 'dart:math';
import 'dart:typed_data';

import 'totp.dart';

/// One Authenticator account. The secret is not stored here; the
/// vault holds it under the account id (see [AuthenticatorStore]).
class AuthenticatorAccount {
  AuthenticatorAccount({
    required this.id,
    required this.issuer,
    required this.accountName,
    this.algorithm = TotpAlgorithm.sha1,
    this.digits = 6,
    this.period = 30,
    this.updatedAtMillis = 0,
    this.secretUpdatedAtMillis = 0,
  });

  final String id;

  /// Who issued the account, for example "Google" or "GitHub".
  /// May be empty when the QR code carried no issuer.
  final String issuer;

  /// The account name, usually an email or username.
  final String accountName;

  /// The HMAC algorithm, from the otpauth:// URI (default SHA1).
  final TotpAlgorithm algorithm;

  /// Code digits: 6 (default) or 8.
  final int digits;

  /// Code lifetime in seconds: 30 by default.
  final int period;

  /// Last local modification, the ordering key for display order.
  final int updatedAtMillis;

  /// Last local change of the TOTP secret itself (R-070): the
  /// ordering key for the separate `authenticator_secret` sync row,
  /// kept apart from [updatedAtMillis] so a metadata edit must not
  /// make an old secret look newer than a secret edited on another
  /// device. Zero means the secret was never changed on this device
  /// (for example data created before R-070); the sync then falls
  /// back to [updatedAtMillis].
  final int secretUpdatedAtMillis;

  /// The TOTP settings for code generation. The secret bytes come
  /// from the vault, never from this model.
  TotpConfig toConfig(List<int> secretBytes) {
    return TotpConfig(
      secret: Uint8List.fromList(secretBytes),
      algorithm: algorithm,
      digits: digits,
      period: period,
    );
  }

  /// Parses a stored account. Fails closed ([TotpException]) for an
  /// unknown algorithm, digits other than 6 or 8, or a period outside
  /// 1..86400: a stored or synced account with bad TOTP settings must
  /// refuse to load rather than crash the Authenticator tab with a
  /// division by zero when a code is generated.
  factory AuthenticatorAccount.fromJson(Map<String, dynamic> json) {
    final digits = (json['digits'] as num?)?.toInt() ?? 6;
    if (!isValidTotpDigits(digits)) {
      throw TotpException('Unsupported TOTP digits: $digits');
    }
    final period = (json['period'] as num?)?.toInt() ?? 30;
    if (!isValidTotpPeriod(period)) {
      throw TotpException('Invalid TOTP period: $period');
    }
    return AuthenticatorAccount(
      id: json['id'] as String? ?? '',
      issuer: json['issuer'] as String? ?? '',
      accountName: json['accountName'] as String? ?? '',
      algorithm: TotpAlgorithm.parse(json['algorithm'] as String?),
      digits: digits,
      period: period,
      updatedAtMillis: (json['updatedAtMillis'] as num?)?.toInt() ?? 0,
      secretUpdatedAtMillis:
          (json['secretUpdatedAtMillis'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'issuer': issuer,
      'accountName': accountName,
      'algorithm': algorithm.uriName,
      'digits': digits,
      'period': period,
      'updatedAtMillis': updatedAtMillis,
      'secretUpdatedAtMillis': secretUpdatedAtMillis,
    };
  }

  AuthenticatorAccount copyWith({
    String? issuer,
    String? accountName,
    TotpAlgorithm? algorithm,
    int? digits,
    int? period,
    int? updatedAtMillis,
    int? secretUpdatedAtMillis,
  }) {
    return AuthenticatorAccount(
      id: id,
      issuer: issuer ?? this.issuer,
      accountName: accountName ?? this.accountName,
      algorithm: algorithm ?? this.algorithm,
      digits: digits ?? this.digits,
      period: period ?? this.period,
      updatedAtMillis: updatedAtMillis ?? this.updatedAtMillis,
      secretUpdatedAtMillis:
          secretUpdatedAtMillis ?? this.secretUpdatedAtMillis,
    );
  }
}
/// Generates a short unique identifier for authenticator accounts.
/// Random and timestamp based, so parallel saves cannot collide and
/// no counter state is needed.
String newAuthenticatorId() {
  final random = Random.secure();
  final suffix = List.generate(6, (_) {
    return random.nextInt(36).toRadixString(36);
  }).join();
  return DateTime.now().microsecondsSinceEpoch.toRadixString(36) + suffix;
}

