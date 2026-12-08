package com.locket.locket

import android.app.AlarmManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import android.provider.Telephony
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Android-side bridge for fingerprint authentication (R-024, D-029).
 *
 * The activity extends FlutterFragmentActivity instead of FlutterActivity
 * because BiometricPrompt attaches to a FragmentActivity; this is the
 * pattern the Flutter platform itself recommends for biometric plugins.
 * The Windows plugin of the previous local_auth dependency did not
 * compile with MSVC 14.52, so fingerprint unlock is implemented here
 * directly on Android with no third-party plugin, and the Windows build
 * is untouched.
 *
 * Methods on the `locket/android` channel:
 * - canAuthenticate: one of the BiometricManager canAuthenticate codes
 *   (0 = BIOMETRIC_SUCCESS, 11 = NONE_ENROLLED, others = unusable).
 * - authenticate: shows the system biometric dialog with the app PIN
 *   keypad as the negative path, and returns
 *   {success: Bool, canceled: Bool, code: Int} — never throws back to
 *   Dart, so one native error can never crash the lock screen.
 *
 * The `locket/android/sms` channel (R-141, D-158) replaces the
 * another_telephony plugin, whose permission-result handler re-executed
 * a stale channel reply whenever any permission result with request
 * code 1 arrived — the same code flutter_local_notifications uses for
 * POST_NOTIFICATIONS — crashing the app (IllegalStateException: Reply
 * already submitted) the moment the notification dialog was granted.
 * Methods:
 * - readSmsInbox: one bounded ContentResolver query over the SMS inbox
 *   (address/body/date, newest first, limit from Dart), returned as a
 *   list of maps; failures report a channel error, never throw.
 * - startSmsListening: registers a RECEIVE_SMS-guarded receiver that
 *   forwards incoming messages to Dart as onIncomingSms invokes.
 * - stopSmsListening: unregisters the receiver.
 */
class MainActivity : FlutterFragmentActivity() {

    private var promptActive = false

    private var smsChannel: MethodChannel? = null
    private var smsReceiver: BroadcastReceiver? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // R-084 removed the hard-coded FLAG_SECURE so screenshots work
        // again. R-130/D-143 bring it back as an OPT-IN setting (default
        // OFF): the Dart side persists the choice and calls setFlagSecure
        // on start and on every toggle. When the setting is off, nothing
        // is set here and screenshots work exactly as before.
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "locket/android"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "canAuthenticate" -> result.success(canAuthenticateBiometric())
                "authenticate" -> authenticate(call.arguments, result)
                "setFlagSecure" -> {
                    // R-130: opt-in privacy flag. Applied on the UI
                    // thread because it touches the window flags.
                    val on = (call.arguments as? Map<*, *>)
                        ?.get("on") as? Boolean ?: false
                    runOnUiThread {
                        if (on) {
                            window.setFlags(
                                android.view.WindowManager.LayoutParams.FLAG_SECURE,
                                android.view.WindowManager.LayoutParams.FLAG_SECURE
                            )
                        } else {
                            window.clearFlags(
                                android.view.WindowManager.LayoutParams.FLAG_SECURE
                            )
                        }
                    }
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
        // The Permissions Center channel (R-129): live status per
        // background need and Fix buttons that open the right
        // settings surface. Autostart has no status API — the
        // Flutter side keeps that row honest.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "locket/android/permissions"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "status" -> result.success(permissionsStatus())
                "fix" -> {
                    openPermissionSettings(
                        (call.arguments as? Map<*, *>)
                            ?.get("target") as? String ?: ""
                    )
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
        // The native SMS channel (R-141, D-158): inbox reading and live
        // listening without the another_telephony plugin. Every method
        // is guarded — a platform failure is a channel error to Dart,
        // never a crash.
        val smsChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "locket/android/sms"
        )
        this.smsChannel = smsChannel
        smsChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "readSmsInbox" -> readSmsInbox(call.argument("limit") ?: 500, result)
                "startSmsListening" -> startSmsListening(result)
                "stopSmsListening" -> {
                    stopSmsListening()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    /** True when the given dangerous permission is granted right now. */
    private fun hasPermission(permission: String): Boolean {
        return ContextCompat.checkSelfPermission(this, permission) ==
            PackageManager.PERMISSION_GRANTED
    }

    /**
     * Bounded inbox read (R-141): newest first, at most [limit] rows.
     * Returns a list of maps {sender, body, dateMillis}. Without the
     * READ_SMS permission the empty list is returned — the caller keeps
     * its own "permission needed" flow.
     */
    private fun readSmsInbox(limit: Int, result: MethodChannel.Result) {
        try {
            if (!hasPermission(android.Manifest.permission.READ_SMS)) {
                result.success(emptyList<Map<String, Any>>())
                return
            }
            val rows = mutableListOf<Map<String, Any>>()
            contentResolver.query(
                Telephony.Sms.Inbox.CONTENT_URI,
                arrayOf(
                    Telephony.Sms.ADDRESS,
                    Telephony.Sms.BODY,
                    Telephony.Sms.DATE
                ),
                null,
                null,
                "${Telephony.Sms.DATE} DESC"
            )?.use { cursor ->
                val senderIndex = cursor.getColumnIndex(Telephony.Sms.ADDRESS)
                val bodyIndex = cursor.getColumnIndex(Telephony.Sms.BODY)
                val dateIndex = cursor.getColumnIndex(Telephony.Sms.DATE)
                while (cursor.moveToNext() && rows.size < limit) {
                    rows.add(
                        mapOf(
                            "sender" to
                                (if (senderIndex >= 0) cursor.getString(senderIndex)
                                    ?: "" else ""),
                            "body" to
                                (if (bodyIndex >= 0) cursor.getString(bodyIndex)
                                    ?: "" else ""),
                            "dateMillis" to
                                (if (dateIndex >= 0) cursor.getLong(dateIndex) else 0L)
                        )
                    )
                }
            }
            result.success(rows)
        } catch (e: Exception) {
            result.error("smsReadFailed", e.message ?: "inbox read failed", null)
        }
    }

    /**
     * Registers the incoming-SMS receiver (R-141). Returns false when
     * the RECEIVE_SMS permission is missing so Dart keeps the app on the
     * inbox re-scan path. Repeated calls are no-ops.
     */
    private fun startSmsListening(result: MethodChannel.Result) {
        try {
            if (smsReceiver != null) {
                result.success(true)
                return
            }
            if (!hasPermission(android.Manifest.permission.RECEIVE_SMS)) {
                result.success(false)
                return
            }
            val receiver = object : BroadcastReceiver() {
                override fun onReceive(context: Context, intent: Intent) {
                    if (intent.action != Telephony.Sms.Intents.SMS_RECEIVED_ACTION) {
                        return
                    }
                    // One broadcast carries ALL parts of ONE message;
                    // join them so long banking SMS stay whole.
                    val parts = Telephony.Sms.Intents.getMessagesFromIntent(intent)
                    if (parts.isEmpty()) {
                        return
                    }
                    val sender = parts[0].originatingAddress ?: ""
                    val body = parts.joinToString("") { it.messageBody ?: "" }
                    val dateMillis = parts[0].timestampMillis
                    smsChannel?.invokeMethod(
                        "onIncomingSms",
                        mapOf(
                            "sender" to sender,
                            "body" to body,
                            "dateMillis" to dateMillis
                        )
                    )
                }
            }
            ContextCompat.registerReceiver(
                this,
                receiver,
                IntentFilter(Telephony.Sms.Intents.SMS_RECEIVED_ACTION),
                ContextCompat.RECEIVER_NOT_EXPORTED
            )
            smsReceiver = receiver
            result.success(true)
        } catch (e: Exception) {
            result.error("smsListenFailed", e.message ?: "listening failed", null)
        }
    }

    /** Unregisters the incoming-SMS receiver when it is active. */
    private fun stopSmsListening() {
        val receiver = smsReceiver ?: return
        smsReceiver = null
        try {
            unregisterReceiver(receiver)
        } catch (_: Exception) {
            // Already unregistered or the activity is going away.
        }
    }

    override fun onDestroy() {
        stopSmsListening()
        super.onDestroy()
    }

    /** Live status of every queryable background permission (R-129). */
    private fun permissionsStatus(): Map<String, Boolean> {
        val notifications = if (Build.VERSION.SDK_INT >= 33) {
            checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) ==
                android.content.pm.PackageManager.PERMISSION_GRANTED
        } else {
            // Below Android 13 notifications are granted at install.
            true
        }
        val alarmManager = getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val exactAlarms = if (Build.VERSION.SDK_INT >= 31) {
            alarmManager.canScheduleExactAlarms()
        } else {
            true
        }
        val sms = checkSelfPermission(android.Manifest.permission.RECEIVE_SMS) ==
            android.content.pm.PackageManager.PERMISSION_GRANTED
        val battery = (getSystemService(Context.POWER_SERVICE) as PowerManager)
            .isIgnoringBatteryOptimizations(packageName)
        return mapOf(
            "notifications" to notifications,
            "exactAlarms" to exactAlarms,
            "sms" to sms,
            "batteryExempt" to battery
        )
    }

    /** Opens the right settings surface for a Fix tap (R-129). */
    private fun openPermissionSettings(target: String) {
        when (target) {
            "notifications" -> {
                // No dedicated notification-settings intent is
                // needed: the app-info screen holds them.
                try {
                    startActivity(
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.parse("package:$packageName"))
                    )
                    return
                } catch (_: Exception) { /* fall through */ }
            }
            "exactAlarms" -> {
                if (Build.VERSION.SDK_INT >= 31) {
                    try {
                        startActivity(
                            Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                                Uri.parse("package:$packageName"))
                        )
                        return
                    } catch (_: Exception) { /* fall through to app info */ }
                }
            }
            "sms" -> {
                try {
                    startActivity(
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.parse("package:$packageName"))
                    )
                    return
                } catch (_: Exception) { /* fall through */ }
            }
            "battery" -> {
                try {
                    startActivity(
                        Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                            Uri.parse("package:$packageName"))
                    )
                    return
                } catch (_: Exception) { /* fall through */ }
            }
            "autostart" -> {
                // OEM-specific screens first (Xiaomi/MIUI, Huawei,
                // Oppo/Realme/OnePlus), then the app-info fallback
                // (R-129). No status API exists: the row stays honest.
                val autostartIntents = listOf(
                    Intent().setClassName(
                        "com.miui.securitycenter",
                        "com.miui.permcenter.autostart.AutoStartManagementActivity"
                    ),
                    Intent().setClassName(
                        "com.huawei.systemmanager",
                        "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity"
                    ),
                    Intent().setClassName(
                        "com.coloros.safecenter",
                        "com.coloros.safecenter.permission.startup.StartupAppListActivity"
                    ),
                    Intent().setClassName(
                        "com.oneplus.security",
                        "com.oneplus.security.chainlaunch.view.ChainLaunchAppListActivity"
                    )
                )
                for (intent in autostartIntents) {
                    try {
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        return
                    } catch (_: Exception) { /* try the next OEM screen */ }
                }
            }
        }
        // Fallback: the app-info screen, where every permission lives.
        try {
            startActivity(
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.parse("package:$packageName"))
            )
        } catch (_: Exception) {
            // Nothing more the app can do; the Permissions Center
            // shows the current states.
        }
    }

    private fun canAuthenticateBiometric(): Int {
        return try {
            BiometricManager.from(this)
                .canAuthenticate(BiometricManager.Authenticators.BIOMETRIC_STRONG)
        } catch (_: Exception) {
            // Any unexpected platform failure keeps the capability
            // closed: the PIN keypad stays available regardless.
            1
        }
    }

    private fun authenticate(arguments: Any?, result: MethodChannel.Result) {
        if (promptActive) {
            // One dialog at a time; a second request is reported as a
            // cancellation instead of queueing a second dialog.
            result.success(
                mapOf("success" to false, "canceled" to true, "code" to -1)
            )
            return
        }
        val args = arguments as? Map<*, *>
        val title = args?.get("title") as? String ?: "Unlock Locket"
        val subtitle = args?.get("subtitle") as? String ?: ""
        val negative = args?.get("negativeLabel") as? String ?: "Use PIN"

        val prompt = BiometricPrompt(
            this,
            ContextCompat.getMainExecutor(this),
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(
                    authResult: BiometricPrompt.AuthenticationResult
                ) {
                    promptActive = false
                    result.success(
                        mapOf("success" to true, "canceled" to false, "code" to 0)
                    )
                }

                override fun onAuthenticationError(
                    errorCode: Int,
                    errString: CharSequence
                ) {
                    promptActive = false
                    val canceled =
                        errorCode == BiometricPrompt.ERROR_USER_CANCELED ||
                            errorCode == BiometricPrompt.ERROR_NEGATIVE_BUTTON
                    result.success(
                        mapOf(
                            "success" to false,
                            "canceled" to canceled,
                            "code" to errorCode
                        )
                    )
                }
            }
        )
        val builder = BiometricPrompt.PromptInfo.Builder()
            .setTitle(title)
            .setNegativeButtonText(negative)
            .setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG)
        if (subtitle.isNotEmpty()) {
            builder.setSubtitle(subtitle)
        }
        promptActive = true
        prompt.authenticate(builder.build())
    }
}
