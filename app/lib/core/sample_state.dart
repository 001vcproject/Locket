import 'package:flutter/foundation.dart';

/// Shared counters shown as badges. Notifications are still sample
/// data; pending SMS senders became real in step 5.3.

/// Unread sample notifications; the Home/More badges and the
/// notifications page share it so marking read clears the badge
/// (R-067: the badge was a hardcoded ۳).
final sampleUnreadNotifications = ValueNotifier<int>(3);

/// SMS senders awaiting owner approval (step 5.3, R-010/R-021).
/// Home attention card, More badge and Settings value share it;
/// SenderApprovalService refreshes it from the encrypted database
/// after every drain/approve/reject so the badge is always real.
final pendingSmsSenders = ValueNotifier<int>(0);

/// Balance discrepancies awaiting owner review (step 5.5,
/// R-022/R-041). More badge shares it; ReconciliationService
/// refreshes it after every reconcile/resolution.
final openDiscrepancies = ValueNotifier<int>(0);
