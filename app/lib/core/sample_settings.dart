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

/// Reduce-transparency / reduce-motion choices (design system
/// sections 6 and 11). They were dead toggles in Settings: glass
/// stayed blurred and animations stayed on (audit). Shared here so
/// the choice survives leaving Settings, like PIN length.
final sampleReduceTransparency = ValueNotifier<bool>(false);
final sampleReduceMotion = ValueNotifier<bool>(false);

/// Every other Settings toggle is shared too: as local page state
/// they reset the moment the owner left Settings and came back, so
/// turning fingerprint off silently turned itself back on (audit).
/// Real persistence is step 4.5; within a session a choice sticks.
final sampleFingerprint = ValueNotifier<bool>(true);
final sampleCategorySuggest = ValueNotifier<bool>(true);
final sampleTransferDetect = ValueNotifier<bool>(true);
final sampleSilentNotif = ValueNotifier<bool>(true);
final sampleAutoSync = ValueNotifier<bool>(true);
final sampleWifiOnly = ValueNotifier<bool>(false);
final sampleOfflineSim = ValueNotifier<bool>(false);

/// Chosen text size percent (100/130/160/200), or null to follow
/// the system scale until the owner picks one. It reset on leaving
/// Settings like the toggles above (audit).
final sampleTextScalePercent = ValueNotifier<int?>(null);

/// Unread sample notifications; the Home/More badges and the
/// notifications page share it so marking read clears the badge
/// (R-067: the badge was a hardcoded ۳).
final sampleUnreadNotifications = ValueNotifier<int>(3);

/// Pending SMS senders awaiting approval; More badge, Settings
/// value and Home attention card share it so approving/rejecting
/// clears the badge everywhere (R-068 audit: badge stayed «۲» after
/// both senders were resolved).
final samplePendingSenders = ValueNotifier<int>(2);

/// Auto-lock / clipboard-clear choices picked on their Settings
/// pages; the rows were snack-only and the choice never stuck
/// (R-068 audit).
final sampleAutoLock = ValueNotifier<String>('۵ دقیقه');
final sampleClipboardClear = ValueNotifier<String>('۳۰ ثانیه');
