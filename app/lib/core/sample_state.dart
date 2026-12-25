import 'package:flutter/foundation.dart';

/// Shared real counters shown as badges, refreshed from the
/// encrypted database by their services. The notifications badge
/// is pending senders + open discrepancies (phase-5 audit; the
/// old sample unread count is gone).

/// SMS senders awaiting owner approval (step 5.3, R-010/R-021).
/// Home attention card, More badge and Settings value share it;
/// SenderApprovalService refreshes it from the encrypted database
/// after every drain/approve/reject so the badge is always real.
final pendingSmsSenders = ValueNotifier<int>(0);

/// Balance discrepancies awaiting owner review (step 5.5,
/// R-022/R-041). More badge shares it; ReconciliationService
/// refreshes it after every reconcile/resolution.
final openDiscrepancies = ValueNotifier<int>(0);

/// Reminders overdue or due today (step 6.2, R-034).
/// RemindersService refreshes it after every change and unlock.
final dueReminders = ValueNotifier<int>(0);

/// Debts/installments/checks overdue, due within a week, or
/// bounced (step 6.3). ObligationsService refreshes it after
/// every change and unlock.
final dueObligations = ValueNotifier<int>(0);

/// Near-amount transaction-link suggestions awaiting owner
/// confirmation (step 6.4, R-035). TransactionLinkingService
/// refreshes it; nothing links without the owner's tap.
final linkSuggestions = ValueNotifier<int>(0);

/// Notifications badge: items that genuinely need the owner.
int get accountingAlertCount =>
    pendingSmsSenders.value +
    openDiscrepancies.value +
    dueReminders.value +
    dueObligations.value +
    linkSuggestions.value;

/// True while a native file dialog (backup save/pick) is open.
/// The dialog deactivates the Windows window, which would
/// otherwise start the auto-lock clock mid-export (phase-9
/// audit); the shell skips backgrounding while this is set.
final autoLockSuppressed = ValueNotifier<bool>(false);
