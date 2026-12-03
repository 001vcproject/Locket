/// Shares a file through the platform share/save sheet (R-090, D-088).
///
/// The single place the app hands a file to the owner: data export
/// (R-090) and the encrypted Authenticator backup (R-091) both use
/// this function, so the share behaviour is implemented once.
///
/// The file is handed to the platform share sheet (Android share
/// sheet, Windows share UI via share_plus) and nothing is uploaded
/// anywhere: the owner picks where the file goes, or dismisses the
/// sheet and nothing leaves the device.
///
/// Returns true when the sheet was shown and the owner picked a
/// target, false when sharing is unavailable, the sheet was
/// dismissed, or anything failed. [fileName] must be a plain file
/// name (no path separators): callers pass names such as
/// `locket-export-20261204.json`.
library;

import 'dart:io';

import 'package:share_plus/share_plus.dart';

/// A share function with the same shape as [shareFile], so callers
/// (and tests) can inject a fake without touching the platform sheet.
typedef ShareFileFunction =
    Future<bool> Function({
      required String fileName,
      required List<int> bytes,
    });

/// Shares [bytes] as a file named [fileName] via the platform
/// share/save sheet.
Future<bool> shareFile({
  required String fileName,
  required List<int> bytes,
}) async {
  try {
    // share_plus shares a file from a path, so the bytes are written
    // to a temporary file first. The temp file is left for the OS to
    // clean up: deleting it as soon as the share call returns could
    // break the receiving app, which reads the file after the sheet
    // closes.
    final file = File('${Directory.systemTemp.path}/$fileName');
    await file.writeAsBytes(bytes, flush: true);
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        fileNameOverrides: [fileName],
      ),
    );
    return result.status == ShareResultStatus.success;
  } catch (_) {
    // No share sheet, no plugin, or a failed write: the caller
    // reports the failure instead of acting as if the file was shared.
    return false;
  }
}
