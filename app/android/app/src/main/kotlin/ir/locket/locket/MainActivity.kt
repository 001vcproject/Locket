package ir.locket.locket

import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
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
    }
}
