/// The background sweep (R-128, D-149): a workmanager periodic task
/// that runs the due sweep (overdue reminders fire daily until paid)
/// and covers the days the app never opens. The callback is a
/// top-level function — the workmanager background isolate entry
/// point — and it touches ONLY the stores it needs (never the UI).
///
/// Rescheduling after reboot and app update (R-128) is covered by the
/// app-start `rescheduleAll()` in main.dart plus the RECEIVE_BOOT_
/// COMPLETED receiver workmanager registers itself; the app-start
/// path is the cheap reliable fallback the plan names first.
library;

import 'dart:async';

import 'package:workmanager/workmanager.dart';

import 'notification_service.dart';

/// The unique task name registered with workmanager.
const String kDailySweepTask = 'locket.daily-sweep';

/// The background entry point. Must be top-level with the entry-point
/// pragma so the release build keeps it (R-113/D-134: the background
/// isolate never writes the ledger — the sweep only reads dues and
/// raises notifications).
@pragma('vm:entry-point')
Future<void> callbackDispatcher() async {
  Workmanager().executeTask((task, inputData) async {
    try {
      // The isolate has its own plugin state: initialize before use.
      await initialize();
      await sweepForOverdues(locale: 'fa');
      return true;
    } catch (_) {
      // A failed sweep retries on the next periodic tick; it must
      // never crash the isolate (workmanager reports failure either
      // way).
      return false;
    }
  });
}

/// Registers the daily periodic sweep (about every 12 hours: the OS
/// batches periodic work; the sweep's own quiet-hours guard keeps it
/// silent at night). Android only; Windows has no background work
/// (R-113).
Future<void> registerBackgroundSweep() async {
  if (!supported) {
    return;
  }
  try {
    await Workmanager().initialize(callbackDispatcher);
    await Workmanager().registerPeriodicTask(
      kDailySweepTask,
      kDailySweepTask,
      frequency: const Duration(hours: 12),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
      constraints: Constraints(networkType: NetworkType.notRequired),
    );
  } catch (_) {
    // A registration failure (rare OEM behaviour) degrades to the
    // app-start sweep; the reminders still work while the app runs.
  }
}
