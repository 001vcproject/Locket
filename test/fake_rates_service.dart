import 'package:locket/features/rates/daily_rates.dart';

import 'memory_backend.dart';

/// A rates service that never touches the network: every fetch fails
/// at once, so the card shows its cached or empty state. Used by all
/// tests that pump the Dashboard without testing the rates card
/// itself, so no test run ever hits the live TGJU site (R-065).
DailyRatesService offlineRatesService() {
  return DailyRatesService(
    backend: MemoryBackend(),
    fetcher: (_) async => throw Exception('offline in tests'),
  );
}
