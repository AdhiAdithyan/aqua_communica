package `in`.co.softland.aqua_communica

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val printer by lazy { BluetoothPrinter(this) }

    /** Used by `lib/data/license.dart`, `lib/data/label_printer.dart` and `lib/core/app_settings.dart`. */
    @SuppressLint("HardwareIds")
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "in.co.softland.aquacommunica/printers",
        ).setStreamHandler(printer)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "in.co.softland.aquacommunica/device",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getAndroidId" -> result.success(DeviceIdentifier.getAndroidId(applicationContext))
                "isAutoTimeEnabled" -> result.success(
                    isOn(Settings.Global.AUTO_TIME) && isOn(Settings.Global.AUTO_TIME_ZONE),
                )
                "openAppSettings" -> {
                    startActivity(
                        Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.fromParts("package", packageName, null),
                        ),
                    )
                    result.success(null)
                }
                "allowBluetooth" -> allowBluetooth(result)
                "bluetoothOn" -> bluetoothOn(result)
                "paired" -> result.success(printer.paired())
                "pair" -> printer.pair(call.argument<String>("address")!!, result)
                "print" -> printer.print(
                    call.argument<String>("address")!!,
                    call.argument<ByteArray>("bytes")!!,
                    result,
                )
                // Same as SIL WhatsApp (SecureCast): the hardware MAC when the
                // system shows one, else ANDROID_ID. Cached in preferences.
                "getMacId" -> result.success(DeviceIdentifier.getMacId(applicationContext))
                else -> result.notImplemented()
            }
        }
    }

    private var permissionResult: MethodChannel.Result? = null

    /** Asks for what a Bluetooth search and connection need. Answers true when granted. */
    private fun allowBluetooth(result: MethodChannel.Result) {
        val needed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            arrayOf(Manifest.permission.BLUETOOTH_SCAN, Manifest.permission.BLUETOOTH_CONNECT)
        } else {
            arrayOf(Manifest.permission.ACCESS_FINE_LOCATION)
        }
        if (needed.all { checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }) {
            result.success(true)
            return
        }
        permissionResult?.success(false)
        permissionResult = result
        requestPermissions(needed, BLUETOOTH_REQUEST)
    }

    private var enableResult: MethodChannel.Result? = null

    /** Asks to turn Bluetooth on when it is off. Answers true when it is on. */
    @SuppressLint("MissingPermission") // after allowBluetooth
    private fun bluetoothOn(result: MethodChannel.Result) {
        if (printer.isOn) {
            result.success(true)
            return
        }
        enableResult?.success(false)
        enableResult = result
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE), BLUETOOTH_REQUEST)
        } catch (e: Exception) { // no Bluetooth, or not allowed
            enableResult = null
            result.success(false)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != BLUETOOTH_REQUEST) return
        enableResult?.success(resultCode == RESULT_OK)
        enableResult = null
    }

    override fun onDestroy() {
        printer.close()
        super.onDestroy()
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != BLUETOOTH_REQUEST) return
        permissionResult?.success(
            grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED },
        )
        permissionResult = null
    }

    private companion object {
        const val BLUETOOTH_REQUEST = 7311
    }

    private fun isOn(setting: String) =
        Settings.Global.getInt(contentResolver, setting, 0) == 1
}
