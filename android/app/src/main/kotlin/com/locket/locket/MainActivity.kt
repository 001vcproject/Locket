package com.locket.locket

import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import android.os.Bundle
import android.view.WindowManager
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
 */
class MainActivity : FlutterFragmentActivity() {

    private var promptActive = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // S-M2: block screenshots and screen recording (including the
        // recents-app thumbnail) while the app shows bank details,
        // CVV2, live TOTP codes and revealed Notebook secrets.
        window.setFlags(
            WindowManager.LayoutParams.FLAG_SECURE,
            WindowManager.LayoutParams.FLAG_SECURE,
        )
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
                else -> result.notImplemented()
            }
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
