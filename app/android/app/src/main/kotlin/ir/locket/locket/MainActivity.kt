package ir.locket.locket

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import android.view.WindowManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private var smsPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // FLAG_SECURE for the PIN and vault screens (design system
        // section 12): no screenshots, no recents preview. Dart side
        // is lib/core/secure_window.dart, which counts holders.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "ir.locket.locket/secure_window",
        ).setMethodCallHandler { call, result ->
            if (call.method == "setSecure") {
                if (call.arguments as? Boolean == true) {
                    window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                } else {
                    window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                }
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
        // Bank-SMS bridge (step 5.2): permission status/request,
        // receiver preference mirror, encrypted inbox drain.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "ir.locket.locket/sms",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "hasPermission" -> result.success(hasSmsPermission())
                "requestPermission" -> {
                    if (hasSmsPermission()) {
                        result.success(true)
                    } else {
                        smsPermissionResult = result
                        val wanted = mutableListOf(
                            Manifest.permission.RECEIVE_SMS,
                            Manifest.permission.READ_SMS,
                        )
                        if (Build.VERSION.SDK_INT >= 33) {
                            wanted.add(Manifest.permission.POST_NOTIFICATIONS)
                        }
                        ActivityCompat.requestPermissions(
                            this, wanted.toTypedArray(), SMS_REQUEST,
                        )
                    }
                }
                "setReceiverPrefs" -> {
                    val args = call.arguments as? Map<*, *>
                    SmsInboxStore.prefs(this).edit()
                        .putBoolean(
                            SmsInboxStore.PREF_TRACKING,
                            args?.get("trackingEnabled") as? Boolean ?: false,
                        )
                        .putBoolean(
                            SmsInboxStore.PREF_SILENT,
                            args?.get("silentNotifications") as? Boolean ?: true,
                        )
                        .putStringSet(
                            SmsInboxStore.PREF_NOTIFY_SENDERS,
                            (args?.get("notifySenderIds") as? List<*>)
                                ?.filterIsInstance<String>()
                                ?.toSet() ?: emptySet(),
                        )
                        .apply()
                    result.success(null)
                }
                "drainInbox" -> result.success(SmsInboxStore.drain(this))
                "fetchInbox" -> {
                    // 3-month import (step 5.4): one page of the SMS
                    // inbox, oldest first. Raw bodies go to Dart
                    // memory only and are discarded after parsing.
                    val args = call.arguments as? Map<*, *>
                    val sinceMs = (args?.get("sinceMs") as? Number)?.toLong() ?: 0L
                    val offset = (args?.get("offset") as? Number)?.toInt() ?: 0
                    val limit = (args?.get("limit") as? Number)?.toInt() ?: 50
                    result.success(
                        SmsInboxStore.queryInbox(this, sinceMs, offset, limit),
                    )
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun hasSmsPermission(): Boolean =
        ContextCompat.checkSelfPermission(
            this, Manifest.permission.RECEIVE_SMS,
        ) == PackageManager.PERMISSION_GRANTED &&
            ContextCompat.checkSelfPermission(
                this, Manifest.permission.READ_SMS,
            ) == PackageManager.PERMISSION_GRANTED

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == SMS_REQUEST) {
            smsPermissionResult?.success(hasSmsPermission())
            smsPermissionResult = null
        }
    }

    companion object {
        private const val SMS_REQUEST = 5202
    }
}
