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
import 'dart:math' show Random;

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
///
/// The temp file carries a random suffix, so its name is unique to
/// this share and cannot be predicted or pre-created by another
/// process (R-096 S-S06): the caller-supplied [fileName] is kept as
/// the name the receiving app sees, via [fileNameOverrides].
///
/// The temp file is deliberately left for the OS to clean up: the
/// receiving app reads it only after the share sheet closes, so
/// deleting it as soon as the share call returns would break the
/// share on both Android (FileProvider URI) and Windows. Retention
/// is accepted on that basis — the file holds data the owner
/// explicitly chose to share, under a name nobody else can guess.
Future<bool> shareFile({
  required String fileName,
  required List<int> bytes,
}) async {
  try {
    // share_plus shares a file from a path, so the bytes are written
    // to a temporary file first.
    final suffix = Random.secure().nextInt(1 << 32).toRadixString(16);
    final dot = fileName.lastIndexOf('.');
    final tempName = dot > 0
        ? '${fileName.substring(0, dot)}-$suffix${fileName.substring(dot)}'
        : '$fileName-$suffix';
    final file = File('${Directory.systemTemp.path}/$tempName');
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
