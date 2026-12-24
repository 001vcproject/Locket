import 'package:flutter/foundation.dart';

/// Sample settings shared across screens until real persistence
/// lands (step 4.5). The PIN-length choice in Settings must reach
/// the lock page: selecting 6 digits while the lock still asked
/// for 4 was a dead control (audit).
final samplePinLength = ValueNotifier<int>(4);
