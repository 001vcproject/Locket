import 'dart:math';

/// Generates a short unique identifier for locally created rows that
/// synchronize (R-026). Random and timestamp based, so parallel saves
/// cannot collide and no counter state is needed. Deterministic ids
/// derived from SMS content live in LedgerStore instead: those rows
/// must be reproducible from the SMS itself.
String newLocalId() {
  final random = Random.secure();
  final suffix = List.generate(6, (_) {
    return random.nextInt(36).toRadixString(36);
  }).join();
  return DateTime.now().microsecondsSinceEpoch.toRadixString(36) + suffix;
}
