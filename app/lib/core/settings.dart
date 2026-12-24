import 'package:flutter/foundation.dart';

/// App settings as shared notifiers (step 4.5). Values persist in
/// the encrypted database `app_settings` table via
/// SettingsPersistence (core/settings_store.dart); appearance and
/// hide-amounts are also mirrored to platform secure storage so
/// they apply on the lock page before the database opens. Defaults
/// below are the first-run values.
///
/// PIN length, fingerprint and auto-lock are not here: they are
/// real lock state in secure storage (steps 4.2-4.3). The two
/// fallback notifiers only serve sample/test surfaces built without
/// a lock service.
final pinLengthFallbackSetting = ValueNotifier<int>(4);
final fingerprintFallbackSetting = ValueNotifier<bool>(true);

/// Hiding amounts is app-wide: the eye on Accounts must also hide
/// the Home total, summary and transactions, or the amounts leak
/// one tab away (audit). The card number is masked too (R-051).
final hideAmountsSetting = ValueNotifier<bool>(false);

/// Reduce-transparency / reduce-motion choices (design system
/// sections 6 and 11); glass and animations read these directly.
final reduceTransparencySetting = ValueNotifier<bool>(false);
final reduceMotionSetting = ValueNotifier<bool>(false);

/// Accounting preferences (phase 5 reads them).
final categorySuggestSetting = ValueNotifier<bool>(true);
final transferDetectSetting = ValueNotifier<bool>(true);

/// Silent transaction notifications (R-028, phase 5).
final silentNotificationsSetting = ValueNotifier<bool>(true);

/// Bank-SMS tracking opt-in (step 5.2). Off until the owner enables
/// it on the explanation page and grants the Android permission;
/// never requested on cold start.
final smsTrackingSetting = ValueNotifier<bool>(false);

/// Sync preferences (phase 8 reads them). Offline simulation is a
/// testing aid kept from the prototype settings.
final autoSyncSetting = ValueNotifier<bool>(true);
final wifiOnlySetting = ValueNotifier<bool>(false);
final offlineSimulationSetting = ValueNotifier<bool>(false);

/// Chosen text size percent (100/130/160/200), or null to follow
/// the system scale until the owner picks one. Applied app-wide in
/// main.dart once chosen.
final textScalePercentSetting = ValueNotifier<int?>(null);

/// Auto-lock label mirror; the real value persists in secure
/// storage through the lock service (step 4.3), this notifier only
/// carries the Settings choice page selection to the shell.
final autoLockSetting = ValueNotifier<String>('۵ دقیقه');

/// Clipboard auto-clear choice (phase 7 vault reads it).
final clipboardClearSetting = ValueNotifier<String>('۳۰ ثانیه');
