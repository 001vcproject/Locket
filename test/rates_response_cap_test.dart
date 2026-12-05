import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/features/rates/daily_rates.dart';

/// Pinning tests for the S-S9 TGJU response size cap (docs/audits/AUDIT_R077.md).
///
/// These live in their own file on purpose: they talk to a real local
/// HttpServer, and TestWidgetsFlutterBinding.ensureInitialized()
/// starves real socket events under flutter_test's fake async, so the
/// responses arrive with an empty body when the binding is present.
/// Nothing here needs the widgets binding.
void main() {
  group('S-S9 TGJU response size cap', () {
    test('an oversized declared body is rejected', () async {
      final server = await HttpServer.bind('127.0.0.1', 0);
      addTearDown(server.close);
      server.listen((request) {
        request.response.headers.contentLength = 300 * 1024;
        request.response.write('x' * (300 * 1024));
        unawaited(request.response.close());
      });
      final client = HttpClient();
      addTearDown(client.close);
      final request = await client.getUrl(
        Uri.parse('http://127.0.0.1:${server.port}/'),
      );
      final response = await request.close();
      await expectLater(
        DailyRatesService.readCappedBodyForTest(response),
        throwsA(isA<RatesFetchException>()),
      );
    });

    test('an oversized chunked body is rejected while streaming',
        () async {
      final server = await HttpServer.bind('127.0.0.1', 0);
      addTearDown(server.close);
      server.listen((request) {
        request.response.headers.chunkedTransferEncoding = true;
        request.response.write('x' * (300 * 1024));
        unawaited(request.response.close());
      });
      final client = HttpClient();
      addTearDown(client.close);
      final request = await client.getUrl(
        Uri.parse('http://127.0.0.1:${server.port}/'),
      );
      final response = await request.close();
      await expectLater(
        DailyRatesService.readCappedBodyForTest(response),
        throwsA(isA<RatesFetchException>()),
      );
    });

    test('a small body passes through', () async {
      final server = await HttpServer.bind('127.0.0.1', 0);
      addTearDown(server.close);
      server.listen((request) {
        request.response.write('{"ok": true}');
        unawaited(request.response.close());
      });
      final client = HttpClient();
      addTearDown(client.close);
      final request = await client.getUrl(
        Uri.parse('http://127.0.0.1:${server.port}/'),
      );
      final response = await request.close();
      expect(
        await DailyRatesService.readCappedBodyForTest(response),
        '{"ok": true}',
      );
    });

    test('a multi-byte character split across chunks still decodes',
        () async {
      // R-096 S-S03: decoding each chunk separately threw
      // FormatException when a multi-byte UTF-8 character straddled
      // a chunk boundary, failing a valid response. The body is
      // sent in two chunks split one byte into a 2-byte Persian
      // digit, with a flush and a pause between them so the client
      // really sees two chunks on loopback.
      const body = '{"price":"۱۰۰"}';
      final bytes = utf8.encode(body);
      final split =
          utf8.encode(body.substring(0, body.indexOf('۱'))).length + 1;
      final server = await HttpServer.bind('127.0.0.1', 0);
      addTearDown(server.close);
      server.listen((request) async {
        request.response.headers.chunkedTransferEncoding = true;
        request.response.add(bytes.sublist(0, split));
        await request.response.flush();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        request.response.add(bytes.sublist(split));
        await request.response.close();
      });
      final client = HttpClient();
      addTearDown(client.close);
      final request = await client.getUrl(
        Uri.parse('http://127.0.0.1:${server.port}/'),
      );
      final response = await request.close();
      expect(
        await DailyRatesService.readCappedBodyForTest(response),
        body,
      );
    });

    test('an invalid UTF-8 body is a fetch error, not a raw throw',
        () async {
      final server = await HttpServer.bind('127.0.0.1', 0);
      addTearDown(server.close);
      server.listen((request) {
        request.response.add(const [0xFF, 0xFE, 0x41]);
        unawaited(request.response.close());
      });
      final client = HttpClient();
      addTearDown(client.close);
      final request = await client.getUrl(
        Uri.parse('http://127.0.0.1:${server.port}/'),
      );
      final response = await request.close();
      await expectLater(
        DailyRatesService.readCappedBodyForTest(response),
        throwsA(isA<RatesFetchException>()),
      );
    });
  });

}
