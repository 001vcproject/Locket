import 'package:flutter/foundation.dart';

/// Shared sample-data counters (not settings): they disappear when
/// phases 5-6 wire real notifications and SMS senders.

/// Unread sample notifications; the Home/More badges and the
/// notifications page share it so marking read clears the badge
/// (R-067: the badge was a hardcoded ۳).
final sampleUnreadNotifications = ValueNotifier<int>(3);

/// Pending SMS senders awaiting approval; More badge, Settings
/// value and Home attention card share it so approving/rejecting
/// clears the badge everywhere (R-068 audit: badge stayed «۲» after
/// both senders were resolved).
final samplePendingSenders = ValueNotifier<int>(2);
