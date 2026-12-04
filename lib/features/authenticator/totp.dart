/// Time-based one-time passwords (RFC 6238), the standard behind
/// Google Authenticator, Microsoft Authenticator and Authy (R-059).
///
/// This file is pure Dart with no Flutter dependency, so every rule
/// here is unit testable on any host:
///
/// - HMAC-SHA1 (default), HMAC-SHA256 and HMAC-SHA512, from the
///   `crypto` package that the app already uses for the PIN hash.
/// - Base32 secret decoding, written by hand (a few lines) instead of
///   adding a package: case-insensitive, spaces and padding ignored.
/// - `otpauth://totp/` URI parsing: secret, issuer, account name,
///   algorithm, digits (6 by default, 8 supported) and period (30
///   seconds by default, other values supported).
///
/// Codes are identifiers: they are generated and returned as plain
/// Latin-digit strings and are never passed through the locale digit
/// formatter (R-055).
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;

/// Thrown when an otpauth:// URI or a TOTP secret cannot be used.
class TotpException implements Exception {
  TotpException(this.message);

  final String message;

  @override
  String toString() => 'TotpException: $message';
}

/// The HMAC hash algorithm of a TOTP account. The value comes from
/// the `algorithm` parameter of the otpauth:// URI and is honoured
/// exactly: SHA1 is the default when the URI says nothing, SHA256 and
/// SHA512 are used when the URI says so.
enum TotpAlgorithm {
  sha1('SHA1', 'SHA1'),
  sha256('SHA256', 'SHA256'),
  sha512('SHA512', 'SHA512');

  const TotpAlgorithm(this.uriName, this.displayName);

  /// The name as it appears in an otpauth:// URI.
  final String uriName;

  /// The name shown in the UI.
  final String displayName;

  /// Parses the `algorithm` query parameter of an otpauth:// URI:
  /// case-insensitive, with or without a dash ("SHA1" and "SHA-1"
  /// both work). Returns SHA1 for a missing or empty value.
  /// Throws [TotpException] for an unknown algorithm.
  static TotpAlgorithm parse(String? raw) {
    final parsed = tryParse(raw);
    if (parsed == null) {
      throw TotpException('Unsupported TOTP algorithm: $raw');
    }
    return parsed;
  }

  /// Like [parse], but returns null for an unknown algorithm instead
  /// of throwing, so trust-boundary callers (sync apply) can skip a
  /// bad remote row instead of wedging the run on it.
  static TotpAlgorithm? tryParse(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return TotpAlgorithm.sha1;
    }
    final normalized = raw.trim().toUpperCase().replaceAll('-', '');
    for (final algorithm in TotpAlgorithm.values) {
      if (algorithm.uriName == normalized) {
        return algorithm;
      }
    }
    return null;
  }

  crypto.Hash get hash {
    switch (this) {
      case TotpAlgorithm.sha1:
        return crypto.sha1;
      case TotpAlgorithm.sha256:
        return crypto.sha256;
      case TotpAlgorithm.sha512:
        return crypto.sha512;
    }
  }
}

/// The settings of one TOTP account: everything except the issuer and
/// account name, which live in the account model.
class TotpConfig {
  const TotpConfig({
    required this.secret,
    this.algorithm = TotpAlgorithm.sha1,
    this.digits = 6,
    this.period = 30,
  });

  /// The decoded secret bytes (from the base32 secret in the URI or
  /// typed by hand). Never stored in the JSON structure store.
  final Uint8List secret;

  final TotpAlgorithm algorithm;

  /// Number of code digits: 6 (default) or 8.
  final int digits;

  /// Code lifetime in seconds: 30 by default, other values supported.
  final int period;
}

/// The parsed result of an otpauth:// URI: the account identity plus
/// its TOTP settings. The raw secret text is kept as typed (base32),
/// so the store can save it verbatim in the secret vault.
class OtpauthAccount {
  const OtpauthAccount({
    required this.issuer,
    required this.accountName,
    required this.secretText,
    required this.config,
  });

  final String issuer;
  final String accountName;
  final String secretText;
  final TotpConfig config;
}

/// Decodes a base32 secret (RFC 4648 alphabet A-Z2-7). The input is
/// case-insensitive; spaces and '=' padding are ignored, so a secret
/// typed by hand with spaces or in lowercase works. Throws
/// [TotpException] for an empty secret or any character outside the
/// alphabet.
Uint8List decodeBase32(String input) {
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  final cleaned = input
      .toUpperCase()
      .replaceAll(RegExp(r'[\s=]'), '');
  if (cleaned.isEmpty) {
    throw TotpException('TOTP secret is empty.');
  }
  var buffer = 0;
  var bitsLeft = 0;
  final bytes = <int>[];
  for (var i = 0; i < cleaned.length; i++) {
    final value = alphabet.indexOf(cleaned[i]);
    if (value < 0) {
      throw TotpException(
        'Invalid character in TOTP secret: ${cleaned[i]}',
      );
    }
    buffer = (buffer << 5) | value;
    bitsLeft += 5;
    if (bitsLeft >= 8) {
      bitsLeft -= 8;
      bytes.add((buffer >> bitsLeft) & 0xFF);
      // Keep only the leftover bits: without this mask the buffer
      // grows past 64 bits on long secrets and high bits are lost.
      buffer &= (1 << bitsLeft) - 1;
    }
  }
  if (bytes.isEmpty) {
    throw TotpException('TOTP secret is empty.');
  }
  return Uint8List.fromList(bytes);
}

/// Valid TOTP code lengths: 6 (default) or 8. Anything else fails
/// closed at the trust boundary instead of producing a code no other
/// authenticator would accept (or, for negative values, dividing by
/// zero in [generateTotp]).
bool isValidTotpDigits(int digits) => digits == 6 || digits == 8;

/// Valid TOTP periods in seconds: 1..86400 (one day). Zero or
/// negative divides by zero in [totpCounter] and
/// [totpRemainingSeconds]; larger values are not real TOTP periods.
bool isValidTotpPeriod(int period) => period >= 1 && period <= 86400;

/// The moving factor (counter) for [time]: the number of whole
/// periods since the Unix epoch. Throws [TotpException] for a
/// non-positive period instead of dividing by zero.
int totpCounter(DateTime time, {int period = 30}) {
  if (!isValidTotpPeriod(period)) {
    throw TotpException('Invalid TOTP period: $period');
  }
  return time.millisecondsSinceEpoch ~/ 1000 ~/ period;
}

/// Seconds left in the current period at [time]: 1..period. The code
/// changes when this reaches 0. Throws [TotpException] for a
/// non-positive period instead of dividing by zero.
int totpRemainingSeconds(DateTime time, {int period = 30}) {
  if (!isValidTotpPeriod(period)) {
    throw TotpException('Invalid TOTP period: $period');
  }
  final elapsed = (time.millisecondsSinceEpoch ~/ 1000) % period;
  return period - elapsed;
}

/// Generates the TOTP code for [config] at [time] (RFC 6238 section
/// 5.2): HMAC over the 8-byte big-endian counter, dynamic truncation,
/// then the value modulo 10^digits, zero-padded to [TotpConfig.digits]
/// digits. The returned string is always Latin digits. Fails closed
/// ([TotpException]) for digits other than 6 or 8 or a period outside
/// 1..86400, so a bad config can never divide by zero or produce a
/// code no other authenticator would accept.
String generateTotp(TotpConfig config, DateTime time) {
  if (!isValidTotpDigits(config.digits)) {
    throw TotpException('Unsupported TOTP digits: ${config.digits}');
  }
  if (!isValidTotpPeriod(config.period)) {
    throw TotpException('Invalid TOTP period: ${config.period}');
  }
  final counter = totpCounter(time, period: config.period);
  final message = Uint8List(8);
  final view = ByteData.view(message.buffer);
  view.setUint64(0, counter);
  final hmac = crypto.Hmac(config.algorithm.hash, config.secret);
  final hash = hmac.convert(message).bytes;
  // Dynamic truncation: the offset comes from the low nibble of the
  // last hash byte (byte 19 for SHA1, 31 for SHA256, 63 for SHA512).
  final offset = hash[hash.length - 1] & 0x0F;
  final binary = ((hash[offset] & 0x7F) << 24) |
      ((hash[offset + 1] & 0xFF) << 16) |
      ((hash[offset + 2] & 0xFF) << 8) |
      (hash[offset + 3] & 0xFF);
  final code = binary % math.pow(10, config.digits).toInt();
  return code.toString().padLeft(config.digits, '0');
}

/// Parses an `otpauth://totp/` URI as produced by Google, GitHub,
/// Microsoft and other standard services (RFC 6238, Google
/// Authenticator "Key Uri Format").
///
/// Accepted form:
/// `otpauth://totp/[issuer:]account?secret=BASE32&issuer=...`
/// `&algorithm=SHA1|SHA256|SHA512&digits=6|8&period=30`
///
/// - The label (path) may carry the issuer as an `issuer:account`
///   prefix; the `issuer` query parameter wins when both are present.
/// - The secret is base32, case-insensitive, spaces ignored.
/// - `algorithm` defaults to SHA1, `digits` to 6, `period` to 30.
/// - Throws [TotpException] for anything malformed: a non-otpauth
///   scheme, a non-totp type (for example `hotp`), a missing or
///   invalid secret, an unknown algorithm, digits other than 6 or 8,
///   or a non-positive period.
OtpauthAccount parseOtpauthUri(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null || uri.scheme.toLowerCase() != 'otpauth') {
    throw TotpException('Not an otpauth:// URI.');
  }
  if (uri.host.toLowerCase() != 'totp') {
    throw TotpException('Only totp otpauth:// URIs are supported.');
  }
  // The label is the path without the leading slash, URL-decoded.
  final label = uri.pathSegments.isEmpty
      ? ''
      : uri.pathSegments.map(Uri.decodeComponent).join('/');
  final params = uri.queryParameters;

  final secretText = (params['secret'] ?? '').trim();
  if (secretText.isEmpty) {
    throw TotpException('The otpauth:// URI has no secret.');
  }
  late final Uint8List secret;
  try {
    secret = decodeBase32(secretText);
  } on TotpException {
    rethrow;
  }

  final algorithm = TotpAlgorithm.parse(params['algorithm']);

  var digits = 6;
  final digitsRaw = params['digits'];
  if (digitsRaw != null && digitsRaw.trim().isNotEmpty) {
    final parsed = int.tryParse(digitsRaw.trim());
    if (parsed == null || (parsed != 6 && parsed != 8)) {
      throw TotpException('Unsupported TOTP digits: $digitsRaw');
    }
    digits = parsed;
  }

  var period = 30;
  final periodRaw = params['period'];
  if (periodRaw != null && periodRaw.trim().isNotEmpty) {
    final parsed = int.tryParse(periodRaw.trim());
    if (parsed != null && parsed > 86400) {
      throw TotpException('Invalid TOTP period: $periodRaw');
    }
    if (parsed == null || parsed <= 0) {
      throw TotpException('Invalid TOTP period: $periodRaw');
    }
    period = parsed;
  }

  // Issuer: the query parameter wins; otherwise the label prefix
  // before the first ':'. The account name is always the label with
  // any issuer prefix stripped.
  var issuer = (params['issuer'] ?? '').trim();
  var accountName = label.trim();
  if (label.contains(':')) {
    final split = label.indexOf(':');
    final labelIssuer = label.substring(0, split).trim();
    accountName = label.substring(split + 1).trim();
    if (issuer.isEmpty) {
      issuer = labelIssuer;
    }
  }
  if (accountName.isEmpty) {
    throw TotpException('The otpauth:// URI has no account name.');
  }

  return OtpauthAccount(
    issuer: issuer,
    accountName: accountName,
    secretText: secretText,
    config: TotpConfig(
      secret: secret,
      algorithm: algorithm,
      digits: digits,
      period: period,
    ),
  );
}

/// Builds the standard otpauth:// URI for an account, so a code
/// generated by Locket can be checked against the same rules any
/// standard service applies when it issues a QR code. Used only in
/// tests and diagnostics; the app never shows a secret.
String buildOtpauthUri({
  required String issuer,
  required String accountName,
  required String secretText,
  TotpAlgorithm algorithm = TotpAlgorithm.sha1,
  int digits = 6,
  int period = 30,
}) {
  final label = issuer.isEmpty
      ? accountName
      : '$issuer:$accountName';
  final query = <String, String>{
    'secret': secretText.replaceAll(RegExp(r'\s'), '').toUpperCase(),
    if (issuer.isNotEmpty) 'issuer': issuer,
    if (algorithm != TotpAlgorithm.sha1)
      'algorithm': algorithm.uriName,
    if (digits != 6) 'digits': digits.toString(),
    if (period != 30) 'period': period.toString(),
  };
  return Uri(
    scheme: 'otpauth',
    host: 'totp',
    path: '/$label',
    queryParameters: query,
  ).toString();
}
