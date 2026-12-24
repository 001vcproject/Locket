import 'package:flutter/foundation.dart';

/// Sample settings shared across screens until real persistence
/// lands (step 4.5). The PIN-length choice in Settings must reach
/// the lock page: selecting 6 digits while the lock still asked
/// for 4 was a dead control (audit).
final samplePinLength = ValueNotifier<int>(4);

/// Hiding amounts is app-wide: the eye on Accounts must also hide the
/// Home total, summary and transactions, or the amounts leak one tab
/// away (audit). The card number is masked too (R-051).
final sampleHideAmounts = ValueNotifier<bool>(false);
