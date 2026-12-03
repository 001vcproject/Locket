import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/features/rates/daily_rates.dart';

/// Pinning tests for the S-S9 TGJU response size cap (AUDIT_R077.md).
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
  });

}
