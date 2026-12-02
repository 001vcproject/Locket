import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/features/authenticator/totp.dart';

/// TOTP generation against the RFC 6238 Appendix B test vectors
/// (R-059): all three algorithms, the standard secrets and
/// timestamps, plus otpauth:// parsing and countdown math.
void main() {
  Uint8List asciiSecret(String text) =>
      Uint8List.fromList(utf8.encode(text));

  DateTime atSeconds(int seconds) =>
      DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);

  group('RFC 6238 Appendix B test vectors (8 digits)', () {
    const vectors = <TotpAlgorithm, Map<int, String>>{
      TotpAlgorithm.sha1: {
        59: '94287082',
        1111111109: '07081804',
        1111111111: '14050471',
        1234567890: '89005924',
        2000000000: '69279037',
        20000000000: '65353130',
      },
      TotpAlgorithm.sha256: {
        59: '46119246',
        1111111109: '68084774',
        1111111111: '67062674',
        1234567890: '91819424',
        2000000000: '90698825',
        20000000000: '77737706',
      },
      TotpAlgorithm.sha512: {
        59: '90693936',
        1111111109: '25091201',
        1111111111: '99943326',
        1234567890: '93441116',
        2000000000: '38618901',
        20000000000: '47863826',
      },
    };
    const secrets = <TotpAlgorithm, String>{
      TotpAlgorithm.sha1: '12345678901234567890',
      TotpAlgorithm.sha256: '12345678901234567890123456789012',
      TotpAlgorithm.sha512:
          '1234567890123456789012345678901234567890123456789012345678901234',
    };

    for (final entry in vectors.entries) {
      final algorithm = entry.key;
      for (final vector in entry.value.entries) {
        test('${algorithm.uriName} at ${vector.key} is ${vector.value}',
            () {
          final config = TotpConfig(
            secret: asciiSecret(secrets[algorithm]!),
            algorithm: algorithm,
            digits: 8,
          );
          expect(generateTotp(config, atSeconds(vector.key)),
              vector.value);
        });
      }
    }
  });

  test('6-digit codes are the 8-digit code modulo 1,000,000', () {
    // RFC 6238 vector for SHA1 at 59 seconds is 94287082; the
    // 6-digit form is its last six digits.
    final config = TotpConfig(
      secret: asciiSecret('12345678901234567890'),
      digits: 6,
    );
    expect(generateTotp(config, atSeconds(59)), '287082');
    expect(generateTotp(config, atSeconds(1111111109)), '081804');
  });

  test('codes are zero-padded to the requested digits', () {
    // A secret chosen so the code starts with zero: the result must
    // still be exactly 6 characters long.
    var found = '';
    for (var i = 0; i < 10000; i++) {
      final config = TotpConfig(
        secret: asciiSecret('padding-probe-$i'),
        digits: 6,
      );
      final code = generateTotp(config, atSeconds(1234567890));
      if (code.startsWith('0')) {
        found = code;
        break;
      }
    }
    expect(found, isNotEmpty);
    expect(found.length, 6);
    expect(found, matches(RegExp(r'^\d{6}$')));
  });

  group('base32 decoding', () {
    test('decodes the RFC 4648 examples', () {
      expect(utf8.decode(decodeBase32('MY======')), 'f');
      expect(utf8.decode(decodeBase32('MZXW6===')), 'foo');
      expect(
        utf8.decode(decodeBase32('GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ')),
        '12345678901234567890',
      );
    });

    test('is case-insensitive and ignores spaces', () {
      final upper = decodeBase32('GEZDGNBVGY3TQOJQ');
      final lowerSpaced = decodeBase32('gezd gnbv gy3t qojq');
      expect(lowerSpaced, upper);
    });

    test('rejects an empty secret and invalid characters', () {
      expect(() => decodeBase32(''), throwsA(isA<TotpException>()));
      expect(() => decodeBase32('   '), throwsA(isA<TotpException>()));
      expect(
        () => decodeBase32('JBSWY3DPEHPK3PX1'),
        throwsA(isA<TotpException>()),
      );
      expect(
        () => decodeBase32('JBSW!3DP'),
        throwsA(isA<TotpException>()),
      );
    });
  });

  group('otpauth:// parsing', () {
    test('parses all parameters', () {
      final parsed = parseOtpauthUri(
        'otpauth://totp/GitHub:meelad@example.com'
        '?secret=JBSWY3DPEHPK3PXP&issuer=GitHub'
        '&algorithm=SHA256&digits=8&period=60',
      );
      expect(parsed.issuer, 'GitHub');
      expect(parsed.accountName, 'meelad@example.com');
      expect(parsed.config.algorithm, TotpAlgorithm.sha256);
      expect(parsed.config.digits, 8);
      expect(parsed.config.period, 60);
      expect(
        parsed.config.secret,
        Uint8List.fromList([
          ...utf8.encode('Hello!'),
          0xDE,
          0xAD,
          0xBE,
          0xEF,
        ]),
      );
    });

    test('defaults are SHA1, 6 digits, 30 seconds', () {
      final parsed = parseOtpauthUri(
        'otpauth://totp/Example:alice@example.com'
        '?secret=JBSWY3DPEHPK3PXP',
      );
      expect(parsed.issuer, 'Example');
      expect(parsed.accountName, 'alice@example.com');
      expect(parsed.config.algorithm, TotpAlgorithm.sha1);
      expect(parsed.config.digits, 6);
      expect(parsed.config.period, 30);
    });

    test('issuer query parameter wins over the label prefix', () {
      final parsed = parseOtpauthUri(
        'otpauth://totp/Old:alice@example.com'
        '?secret=JBSWY3DPEHPK3PXP&issuer=New',
      );
      expect(parsed.issuer, 'New');
      expect(parsed.accountName, 'alice@example.com');
    });

    test('label without an issuer prefix leaves the issuer empty', () {
      final parsed = parseOtpauthUri(
        'otpauth://totp/alice@example.com?secret=JBSWY3DPEHPK3PXP',
      );
      expect(parsed.issuer, '');
      expect(parsed.accountName, 'alice@example.com');
    });

    test('URL-encoded labels are decoded', () {
      final parsed = parseOtpauthUri(
        'otpauth://totp/Acme%20Co:alice%40example.com'
        '?secret=JBSWY3DPEHPK3PXP',
      );
      expect(parsed.issuer, 'Acme Co');
      expect(parsed.accountName, 'alice@example.com');
    });

    test('secret is case-insensitive and ignores spaces', () {
      final parsed = parseOtpauthUri(
        'otpauth://totp/Service:user?secret=jbsw y3dp ehpk 3pxp',
      );
      expect(parsed.config.secret, decodeBase32('JBSWY3DPEHPK3PXP'));
    });

    test('algorithm names are case-insensitive and accept a dash', () {
      expect(
        parseOtpauthUri(
          'otpauth://totp/S:u?secret=JBSWY3DPEHPK3PXP&algorithm=sha512',
        ).config.algorithm,
        TotpAlgorithm.sha512,
      );
      expect(
        parseOtpauthUri(
          'otpauth://totp/S:u?secret=JBSWY3DPEHPK3PXP&algorithm=SHA-256',
        ).config.algorithm,
        TotpAlgorithm.sha256,
      );
    });

    test('rejects malformed URIs', () {
      const malformed = [
        // Wrong scheme.
        'https://totp/Service:user?secret=JBSWY3DPEHPK3PXP',
        // HOTP is not TOTP.
        'otpauth://hotp/Service:user?secret=JBSWY3DPEHPK3PXP',
        // Missing secret.
        'otpauth://totp/Service:user?issuer=Service',
        // Invalid base32 secret.
        'otpauth://totp/Service:user?secret=JBSW!3DP',
        // Unknown algorithm.
        'otpauth://totp/Service:user?secret=JBSWY3DPEHPK3PXP&algorithm=MD5',
        // Digits other than 6 or 8.
        'otpauth://totp/Service:user?secret=JBSWY3DPEHPK3PXP&digits=7',
        'otpauth://totp/Service:user?secret=JBSWY3DPEHPK3PXP&digits=abc',
        // Non-positive period.
        'otpauth://totp/Service:user?secret=JBSWY3DPEHPK3PXP&period=0',
        'otpauth://totp/Service:user?secret=JBSWY3DPEHPK3PXP&period=-5',
        'otpauth://totp/Service:user?secret=JBSWY3DPEHPK3PXP&period=soon',
        // No account name.
        'otpauth://totp/?secret=JBSWY3DPEHPK3PXP',
        // Not a URI at all.
        'not a uri',
      ];
      for (final raw in malformed) {
        expect(
          () => parseOtpauthUri(raw),
          throwsA(isA<TotpException>()),
          reason: raw,
        );
      }
    });

    test('round-trips through buildOtpauthUri', () {
      const raw =
          'otpauth://totp/GitHub:meelad@example.com?secret=JBSWY3DPEHPK3PXP&issuer=GitHub&algorithm=SHA256&digits=8&period=60';
      final first = parseOtpauthUri(raw);
      final rebuilt = buildOtpauthUri(
        issuer: first.issuer,
        accountName: first.accountName,
        secretText: first.secretText,
        algorithm: first.config.algorithm,
        digits: first.config.digits,
        period: first.config.period,
      );
      final second = parseOtpauthUri(rebuilt);
      expect(second.issuer, first.issuer);
      expect(second.accountName, first.accountName);
      expect(second.config.algorithm, first.config.algorithm);
      expect(second.config.digits, first.config.digits);
      expect(second.config.period, first.config.period);
      expect(second.config.secret, first.config.secret);
    });

    test('a code from a parsed URI matches the direct generation', () {
      final parsed = parseOtpauthUri(
        'otpauth://totp/GitHub:meelad@example.com'
        '?secret=JBSWY3DPEHPK3PXP&issuer=GitHub&algorithm=SHA1',
      );
      final direct = TotpConfig(
        secret: decodeBase32('JBSWY3DPEHPK3PXP'),
      );
      expect(
        generateTotp(parsed.config, atSeconds(1234567890)),
        generateTotp(direct, atSeconds(1234567890)),
      );
    });
  });

  group('counter and countdown', () {
    test('counter is whole periods since the epoch', () {
      expect(totpCounter(atSeconds(0)), 0);
      expect(totpCounter(atSeconds(29)), 0);
      expect(totpCounter(atSeconds(30)), 1);
      expect(totpCounter(atSeconds(59)), 1);
      expect(totpCounter(atSeconds(60), period: 60), 1);
      expect(totpCounter(atSeconds(119), period: 60), 1);
      expect(totpCounter(atSeconds(120), period: 60), 2);
    });

    test('remaining seconds count down to the next period', () {
      expect(totpRemainingSeconds(atSeconds(0)), 30);
      expect(totpRemainingSeconds(atSeconds(29)), 1);
      expect(totpRemainingSeconds(atSeconds(30)), 30);
      expect(totpRemainingSeconds(atSeconds(59)), 1);
      expect(totpRemainingSeconds(atSeconds(0), period: 60), 60);
      expect(totpRemainingSeconds(atSeconds(59), period: 60), 1);
    });

    test('the code changes exactly at the period boundary', () {
      final config = TotpConfig(
        secret: asciiSecret('12345678901234567890'),
      );
      final before = generateTotp(config, atSeconds(29));
      final atBoundary = generateTotp(config, atSeconds(30));
      final after = generateTotp(config, atSeconds(59));
      expect(atBoundary, after);
      expect(atBoundary, isNot(before));
    });
  });
}
