import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/features/more/data_backup_page.dart';
import 'package:locket/features/more/data_export.dart';
import 'package:material_ui/material_ui.dart';

/// Fake exporter: returns fixed bytes, throws on request, or waits
/// on a completer so the loading state can be observed.
class FakeExporter extends DataExporter {
  FakeExporter({this.bytes, this.throwError = false, this.gate});

  final List<int>? bytes;
  final bool throwError;
  final Completer<List<int>>? gate;
  var buildCount = 0;

  @override
  Future<List<int>> build({DateTime? exportedAt}) async {
    buildCount++;
    if (throwError) {
      throw StateError('store read failed');
    }
    final gate = this.gate;
    if (gate != null) {
      return gate.future;
    }
    return bytes ?? utf8.encode('{"format":"locket-export"}');
  }
}

/// Export flow in More -> Settings -> Data & backup (R-090, D-088;
/// R-142 R-D8 moved it onto the sub-page): the file is built
/// and shared only on an explicit tap, after a confirmation dialog
/// that shows the warning first. The real share sheet is never opened
/// in tests: a recording fake stands in for [shareFile].
void main() {
  Future<void> pumpDataBackup(
    WidgetTester tester, {
    required DataExporter exporter,
    required Future<bool> Function({
      required String fileName,
      required List<int> bytes,
    })
    shareFileFn,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DataBackupPage(
          locale: 'en',
          exporter: exporter,
          shareFileFn: shareFileFn,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// Opens the export confirmation dialog from the sub-page.
  Future<void> openConfirmDialog(WidgetTester tester) async {
    // The export card sits below the page warning: scroll it
    // into view before tapping, or the tap lands outside the page.
    // R-119 added the full-backup buttons below, so the export button
    // is the FIRST primary button on the page (the restore button is
    // a secondary one).
    final exportButton = find.byType(LocketPrimaryButton).first;
    await tester.ensureVisible(exportButton);
    await tester.pumpAndSettle();
    await tester.tap(exportButton);
    await tester.pumpAndSettle();
    expect(find.text('Export your data?'), findsOneWidget);
    // R-142 (R-D13): the full warning lives only in the dialog now;
    // the page carries the short dataBackupWarning line instead.
    expect(
      find.text(
        'This file contains your accounts, transactions and Notebook structure, but no passwords, secrets or CVV2 codes. Keep the file safe and do not send it to anyone you do not trust.',
      ),
      findsOneWidget,
    );
  }

  testWidgets('nothing is built or shared without an explicit tap',
      (WidgetTester tester) async {
    final exporter = FakeExporter();
    var shareCalls = 0;
    await pumpDataBackup(
      tester,
      exporter: exporter,
      shareFileFn: ({required fileName, required bytes}) async {
        shareCalls++;
        return true;
      },
    );

    expect(find.text('Export data'), findsWidgets);
    expect(exporter.buildCount, 0);
    expect(shareCalls, 0);
  });

  testWidgets('confirming the dialog shares the export file',
      (WidgetTester tester) async {
    final exporter = FakeExporter(
      bytes: utf8.encode('{"format":"locket-export","formatVersion":1}'),
    );
    String? sharedName;
    List<int>? sharedBytes;
    await pumpDataBackup(
      tester,
      exporter: exporter,
      shareFileFn: ({required fileName, required bytes}) async {
        sharedName = fileName;
        sharedBytes = bytes;
        return true;
      },
    );

    await openConfirmDialog(tester);
    await tester.tap(find.text('Export and share'));
    await tester.pumpAndSettle();

    expect(exporter.buildCount, 1);
    expect(sharedName, matches(r'^locket-export-\d{8}\.json$'));
    expect(
      jsonDecode(utf8.decode(sharedBytes!))['format'],
      'locket-export',
    );
    expect(find.text('Export shared.'), findsOneWidget);
  });

  testWidgets('cancelling the dialog shares nothing',
      (WidgetTester tester) async {
    final exporter = FakeExporter();
    var shareCalls = 0;
    await pumpDataBackup(
      tester,
      exporter: exporter,
      shareFileFn: ({required fileName, required bytes}) async {
        shareCalls++;
        return true;
      },
    );

    await openConfirmDialog(tester);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(exporter.buildCount, 0);
    expect(shareCalls, 0);
    expect(find.text('Export your data?'), findsNothing);
  });

  testWidgets('a dismissed or unavailable share shows the failure message',
      (WidgetTester tester) async {
    await pumpDataBackup(
      tester,
      exporter: FakeExporter(),
      shareFileFn: ({required fileName, required bytes}) async => false,
    );

    await openConfirmDialog(tester);
    await tester.tap(find.text('Export and share'));
    await tester.pumpAndSettle();

    expect(find.text('Export shared.'), findsNothing);
    expect(
      find.text('The export could not be shared. Please try again.'),
      findsOneWidget,
    );
  });

  testWidgets('a failed store read shares nothing and reports the failure',
      (WidgetTester tester) async {
    final exporter = FakeExporter(throwError: true);
    var shareCalls = 0;
    await pumpDataBackup(
      tester,
      exporter: exporter,
      shareFileFn: ({required fileName, required bytes}) async {
        shareCalls++;
        return true;
      },
    );

    await openConfirmDialog(tester);
    await tester.tap(find.text('Export and share'));
    await tester.pumpAndSettle();

    expect(shareCalls, 0);
    expect(
      find.text('Your data could not be read. Please try again.'),
      findsOneWidget,
    );
  });

  testWidgets('a loading state shows while the export is being built',
      (WidgetTester tester) async {
    final gate = Completer<List<int>>();
    await pumpDataBackup(
      tester,
      exporter: FakeExporter(gate: gate),
      shareFileFn: ({required fileName, required bytes}) async => true,
    );

    // R-119 added the full-backup buttons below: the export button
    // is the FIRST primary button on the page.
    final exportButton = find.byType(LocketPrimaryButton).first;
    await tester.ensureVisible(exportButton);
    await tester.pumpAndSettle();
    await tester.tap(exportButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Export and share'));
    // A few frames: the dialog closes, the export starts, and the
    // fake exporter is still waiting on the gate. (No pumpAndSettle
    // here: the progress spinner animates forever.)
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(find.text('Preparing your export…'), findsOneWidget);
    // The sub-page export button is replaced by the progress
    // row while building (the dialog's own button may still be
    // animating out, so match the button by its label).
    expect(
      find.widgetWithText(LocketPrimaryButton, 'Export data'),
      findsNothing,
    );

    gate.complete(utf8.encode('{"format":"locket-export"}'));
    await tester.pumpAndSettle();
    expect(find.text('Export shared.'), findsOneWidget);
  });
}
