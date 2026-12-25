import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;

/// Time-based one-time passwords (step 7.3, R-017): RFC 4226
/// HOTP and RFC 6238 TOTP with SHA-1/256/512, 6 or 8 digits and
/// a configurable period (30 seconds by default).
///
/// The seed is entered by hand as Base32 or pasted as a whole
/// `otpauth://totp/...` link (the text inside a QR code). The
/// seed lives only in the encrypted database; nothing here logs
/// it, and parse errors never echo it back. Codes come from the
/// device clock, so a wrong phone clock means wrong codes — the
/// UI says so.
enum TotpAlgorithm {
  sha1('SHA1'),
  sha256('SHA256'),
  sha512('SHA512');

  const TotpAlgorithm(this.label);

  final String label;

  crypto.Hash get _hash => switch (this) {
    TotpAlgorithm.sha1 => crypto.sha1,
    TotpAlgorithm.sha256 => crypto.sha256,
    TotpAlgorithm.sha512 => crypto.sha512,
  };

  static TotpAlgorithm? fromName(String? name) {
    final normalized = (name ?? '').toUpperCase().replaceAll('-', '');
    for (final algorithm in TotpAlgorithm.values) {
      if (algorithm.label == normalized) return algorithm;
    }
    return null;
  }
}

/// Why a seed or an otpauth link was rejected. The UI maps these
/// to Persian text; the rejected value is never included.
enum TotpParseError {
  emptySecret,
  invalidBase32,
  secretTooShort,
  notOtpAuthLink,
  hotpNotSupported,
  missingSecret,
  unsupportedAlgorithm,
  unsupportedDigits,
  invalidPeriod,
}

/// Thrown for an invalid seed or link. Carries only the reason.
class TotpFormatException implements Exception {
  const TotpFormatException(this.error);

  final TotpParseError error;

  @override
  String toString() => 'TotpFormatException(${error.name})';
}

/// Everything needed to generate codes for one item.
class TotpConfig {
  const TotpConfig({
    required this.secretBase32,
    this.algorithm = TotpAlgorithm.sha1,
    this.digits = 6,
    this.periodSeconds = 30,
    this.issuer,
    this.account,
  });

  /// Normalized Base32 seed (uppercase, no spaces or padding).
  final String secretBase32;
  final TotpAlgorithm algorithm;
  final int digits;
  final int periodSeconds;
  final String? issuer;
  final String? account;

  List<int> get secretBytes => decodeBase32(secretBase32);
}

/// A generated code plus its countdown state at that instant.
class TotpCode {
  const TotpCode({
    required this.code,
    required this.secondsRemaining,
    required this.fractionRemaining,
    required this.counter,
  });

  final String code;

  /// Whole seconds until the code rolls over (1..period).
  final int secondsRemaining;

  /// Smooth 0..1 share of the period still left, for the ring.
  final double fractionRemaining;
  final int counter;

  /// `123456` -> `123 456`, `12345678` -> `1234 5678`.
  String get grouped {
    final half = code.length ~/ 2;
    return '${code.substring(0, half)} ${code.substring(half)}';
  }
}

const _base32Alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';

/// Shortest accepted seed: 80 bits, the common authenticator
/// size. Shorter seeds are almost certainly a paste mistake.
const totpMinSecretBytes = 10;

/// Normalize a hand-typed seed: drop spaces and hyphens, upper
/// case, strip padding. Throws [TotpFormatException] on junk.
String normalizeBase32(String input) {
  final cleaned = input
      .replaceAll(RegExp(r'[\s-]'), '')
      .replaceAll('=', '')
      .toUpperCase();
  if (cleaned.isEmpty) {
    throw const TotpFormatException(TotpParseError.emptySecret);
  }
  for (final char in cleaned.split('')) {
    if (!_base32Alphabet.contains(char)) {
      throw const TotpFormatException(TotpParseError.invalidBase32);
    }
  }
  // Valid unpadded Base32 lengths mod 8 are 0, 2, 4, 5 and 7.
  if (!const {0, 2, 4, 5, 7}.contains(cleaned.length % 8)) {
    throw const TotpFormatException(TotpParseError.invalidBase32);
  }
  return cleaned;
}

/// Decode Base32 (RFC 4648), accepting lowercase, spaces,
/// hyphens and missing padding. Throws [TotpFormatException].
List<int> decodeBase32(String input) {
  final cleaned = normalizeBase32(input);
  final bytes = <int>[];
  var buffer = 0;
  var bits = 0;
  for (final char in cleaned.split('')) {
    buffer = (buffer << 5) | _base32Alphabet.indexOf(char);
    bits += 5;
    if (bits >= 8) {
      bits -= 8;
      bytes.add((buffer >> bits) & 0xff);
    }
  }
  if (bytes.length < totpMinSecretBytes) {
    throw const TotpFormatException(TotpParseError.secretTooShort);
  }
  return bytes;
}

/// True when [input] is a usable seed. Never throws.
bool isValidTotpSecret(String input) {
  try {
    decodeBase32(input);
    return true;
  } on TotpFormatException {
    return false;
  }
}

/// RFC 4226 HOTP for one counter value.
String hotp(
  List<int> secretBytes,
  int counter, {
  TotpAlgorithm algorithm = TotpAlgorithm.sha1,
  int digits = 6,
}) {
  final message = ByteData(8)..setUint64(0, counter);
  final digest = crypto.Hmac(
    algorithm._hash,
    secretBytes,
  ).convert(message.buffer.asUint8List()).bytes;
  final offset = digest.last & 0x0f;
  final binary =
      ((digest[offset] & 0x7f) << 24) |
      ((digest[offset + 1] & 0xff) << 16) |
      ((digest[offset + 2] & 0xff) << 8) |
      (digest[offset + 3] & 0xff);
  // Only 6 or 8 digits exist; anything else (crafted backup,
  // future caller) falls back to 6 so the padding always
  // matches the modulus (phase-7 audit).
  final effectiveDigits = digits == 8 ? 8 : 6;
  final modulus = effectiveDigits == 8 ? 100000000 : 1000000;
  return (binary % modulus).toString().padLeft(effectiveDigits, '0');
}

/// The live code for [config] at [at] (device clock), with the
/// countdown state the UI ring animates from.
TotpCode totpAt(TotpConfig config, DateTime at) {
  // A crafted backup row could carry a zero/negative period;
  // never divide by it (phase-7 audit). A device clock set
  // before 1970 clamps to counter 0 instead of throwing.
  final period = config.periodSeconds > 0 ? config.periodSeconds : 30;
  final millis = at.millisecondsSinceEpoch;
  final counter = millis < 0 ? 0 : (millis ~/ 1000) ~/ period;
  final elapsedMillis = millis < 0 ? 0 : millis - counter * period * 1000;
  final remainingMillis = period * 1000 - elapsedMillis;
  return TotpCode(
    code: hotp(
      config.secretBytes,
      counter,
      algorithm: config.algorithm,
      digits: config.digits,
    ),
    secondsRemaining: (remainingMillis / 1000).ceil(),
    fractionRemaining: remainingMillis / (period * 1000),
    counter: counter,
  );
}

/// Parse an `otpauth://totp/Issuer:account?secret=...` link (the
/// text a QR code carries). HOTP links are rejected: Locket
/// only does time-based codes. Errors never echo the link.
TotpConfig parseOtpAuthUri(String input) {
  final uri = Uri.tryParse(input.trim());
  if (uri == null || uri.scheme.toLowerCase() != 'otpauth') {
    throw const TotpFormatException(TotpParseError.notOtpAuthLink);
  }
  final type = uri.host.toLowerCase();
  if (type == 'hotp') {
    throw const TotpFormatException(TotpParseError.hotpNotSupported);
  }
  if (type != 'totp') {
    throw const TotpFormatException(TotpParseError.notOtpAuthLink);
  }
  final params = uri.queryParameters;
  final secret = params['secret'];
  if (secret == null || secret.trim().isEmpty) {
    throw const TotpFormatException(TotpParseError.missingSecret);
  }
  // Validates and normalizes; throws on a bad seed.
  final normalized = normalizeBase32(secret);
  decodeBase32(normalized);

  var algorithm = TotpAlgorithm.sha1;
  final algorithmParam = params['algorithm'];
  if (algorithmParam != null && algorithmParam.isNotEmpty) {
    final parsed = TotpAlgorithm.fromName(algorithmParam);
    if (parsed == null) {
      throw const TotpFormatException(TotpParseError.unsupportedAlgorithm);
    }
    algorithm = parsed;
  }

  var digits = 6;
  final digitsParam = params['digits'];
  if (digitsParam != null && digitsParam.isNotEmpty) {
    final parsed = int.tryParse(digitsParam);
    if (parsed != 6 && parsed != 8) {
      throw const TotpFormatException(TotpParseError.unsupportedDigits);
    }
    digits = parsed!;
  }

  var period = 30;
  final periodParam = params['period'];
  if (periodParam != null && periodParam.isNotEmpty) {
    final parsed = int.tryParse(periodParam);
    if (parsed == null || parsed < 10 || parsed > 300) {
      throw const TotpFormatException(TotpParseError.invalidPeriod);
    }
    period = parsed;
  }

  // Label is `Issuer:account` or just `account`. pathSegments
  // are already URL-decoded once; decoding again corrupted an
  // account that legitimately contains %XX text (phase-7 audit).
  final label = uri.pathSegments.isEmpty ? '' : uri.pathSegments.join('/');
  String? issuer = params['issuer']?.trim();
  // An empty issuer parameter must not shadow the label issuer.
  if (issuer != null && issuer.isEmpty) issuer = null;
  String? account;
  final colon = label.indexOf(':');
  if (colon >= 0) {
    issuer ??= label.substring(0, colon).trim();
    account = label.substring(colon + 1).trim();
  } else if (label.trim().isNotEmpty) {
    account = label.trim();
  }
  if (issuer != null && issuer.isEmpty) issuer = null;
  if (account != null && account.isEmpty) account = null;

  return TotpConfig(
    secretBase32: normalized,
    algorithm: algorithm,
    digits: digits,
    periodSeconds: period,
    issuer: issuer,
    account: account,
  );
}
