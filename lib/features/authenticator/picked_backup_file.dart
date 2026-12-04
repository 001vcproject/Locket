/// A backup file the owner picked for restore (C-N06), moved out
/// of AuthenticatorPage with the C-S06 sheet extraction: its name
/// (shown back to the owner) and its bytes. The bytes are kept in
/// memory only and are decrypted with the password the owner types
/// next; they are never written to disk.
class PickedBackupFile {
  const PickedBackupFile({required this.name, required this.bytes});

  final String name;
  final List<int> bytes;
}

/// The largest backup file the restore flow will read (S-S07): a
/// backup holds a handful of accounts and is a few KB, so a file
/// over 1 MB is not a backup the app wrote. Refusing it before
/// `readAsBytes` keeps a large or hostile file from being buffered
/// and decoded.
const int maxPickedBackupFileBytes = 1024 * 1024;

/// Thrown when the picked restore file is over
/// [maxPickedBackupFileBytes]. The restore flow shows the
/// too-large message instead of reading the file.
class PickedBackupFileTooLargeException implements Exception {
  const PickedBackupFileTooLargeException();
}
