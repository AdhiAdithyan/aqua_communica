package `in`.co.softland.aqua_communica

import android.annotation.SuppressLint
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    /** Used by the staff app's license check (`lib/data/license.dart`). */
    @SuppressLint("HardwareIds")
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "in.co.softland.aquacommunica/device",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getAndroidId" -> result.success(
                    Settings.Secure.getString(contentResolver, Settings.Secure.ANDROID_ID),
                )
                "isAutoTimeEnabled" -> result.success(
                    isOn(Settings.Global.AUTO_TIME) && isOn(Settings.Global.AUTO_TIME_ZONE),
                )
                // getMacId too: Android hides the real address from apps, so
                // the license uses the ANDROID_ID.
                else -> result.notImplemented()
            }
        }
    }

    private fun isOn(setting: String) =
        Settings.Global.getInt(contentResolver, setting, 0) == 1
}
