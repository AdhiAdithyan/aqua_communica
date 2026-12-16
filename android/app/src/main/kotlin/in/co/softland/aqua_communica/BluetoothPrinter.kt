package `in`.co.softland.aqua_communica

import android.annotation.SuppressLint
import android.app.Activity
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothClass
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.location.LocationManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.util.UUID
import kotlin.concurrent.thread

/** Classic Bluetooth printers for `lib/data/label_printer.dart`: search, pair, print. */
@SuppressLint("MissingPermission") // Dart asks first; a missing permission is reported like any other failure
class BluetoothPrinter(private val activity: Activity) : EventChannel.StreamHandler {
    private val adapter
        get() = (activity.getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager).adapter
    private val main = Handler(Looper.getMainLooper())
    private var search: BroadcastReceiver? = null

    /** Ends a running [pair] when the activity goes away. */
    private var stopPairing: (() -> Unit)? = null

    val isOn get() = adapter?.isEnabled == true

    fun paired(): List<Map<String, Any>> =
        adapter.bondedDevices.filter { it.type != BluetoothDevice.DEVICE_TYPE_LE }.map(::describe)

    private fun describe(d: BluetoothDevice) = mapOf(
        "address" to d.address,
        "name" to (d.name ?: d.address),
        "printer" to (d.bluetoothClass?.majorDeviceClass == BluetoothClass.Device.Major.IMAGING),
    )

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        stopSearch()
        // Up to Android 11 a search finds nothing while Location is off.
        if (Build.VERSION.SDK_INT in Build.VERSION_CODES.P..Build.VERSION_CODES.R &&
            !(activity.getSystemService(Context.LOCATION_SERVICE) as LocationManager).isLocationEnabled
        ) {
            events.error("location_off", null, null)
            events.endOfStream()
            return
        }
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                if (intent.action == BluetoothAdapter.ACTION_DISCOVERY_FINISHED) {
                    stopSearch()
                    events.endOfStream()
                    return
                }
                val d = device(intent) ?: return
                // Nameless devices and Bluetooth LE ones are not such printers.
                if (d.name != null && d.type != BluetoothDevice.DEVICE_TYPE_LE) events.success(describe(d))
            }
        }
        try {
            adapter.cancelDiscovery()
            activity.registerReceiver(
                receiver,
                IntentFilter(BluetoothDevice.ACTION_FOUND).apply {
                    addAction(BluetoothDevice.ACTION_NAME_CHANGED)
                    addAction(BluetoothAdapter.ACTION_DISCOVERY_FINISHED)
                },
            )
            search = receiver
            check(adapter.startDiscovery())
        } catch (e: Exception) {
            stopSearch()
            events.error("search_failed", e.message, null)
            events.endOfStream()
        }
    }

    override fun onCancel(arguments: Any?) = stopSearch()

    private fun stopSearch() {
        search?.let { activity.unregisterReceiver(it) }
        search = null
        runCatching { adapter?.cancelDiscovery() }
    }

    fun pair(address: String, result: MethodChannel.Result) {
        stopSearch()
        stopPairing?.invoke()
        val target = adapter.getRemoteDevice(address)
        if (target.bondState == BluetoothDevice.BOND_BONDED) {
            result.success(null)
            return
        }
        var receiver: BroadcastReceiver? = null
        var done = false
        fun finish(paired: Boolean) {
            if (done) return
            done = true
            stopPairing = null
            main.removeCallbacksAndMessages(address)
            receiver?.let { activity.unregisterReceiver(it) }
            if (paired) result.success(null) else result.error("pair_failed", null, null)
        }
        receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                if (device(intent)?.address != address) return
                when (intent.getIntExtra(BluetoothDevice.EXTRA_BOND_STATE, BluetoothDevice.ERROR)) {
                    BluetoothDevice.BOND_BONDED -> finish(true)
                    BluetoothDevice.BOND_NONE -> finish(false)
                }
            }
        }
        activity.registerReceiver(receiver, IntentFilter(BluetoothDevice.ACTION_BOND_STATE_CHANGED))
        stopPairing = { finish(false) }
        // The user may leave the PIN box open.
        main.postAtTime({ finish(false) }, address, SystemClock.uptimeMillis() + PAIR_TIMEOUT_MS)
        try {
            // Already pairing, e.g. after a timeout: wait for that answer.
            if (target.bondState != BluetoothDevice.BOND_BONDING && !target.createBond()) finish(false)
        } catch (e: SecurityException) {
            finish(false)
        }
    }

    /** Sends [bytes] over the serial port profile. Connecting blocks, so not on the main thread. */
    fun print(address: String, bytes: ByteArray, result: MethodChannel.Result) {
        stopSearch()
        thread {
            val error = try {
                adapter.getRemoteDevice(address).createRfcommSocketToServiceRecord(SERIAL_PORT).use {
                    it.connect()
                    it.outputStream.write(bytes)
                    it.outputStream.flush()
                    // Closing at once cuts off what the printer has not read yet.
                    Thread.sleep(1000)
                }
                null
            } catch (e: Exception) {
                e.message ?: e.javaClass.simpleName
            }
            main.post {
                if (error == null) result.success(null) else result.error("print_failed", error, null)
            }
        }
    }

    fun close() {
        stopSearch()
        stopPairing?.invoke()
    }

    @Suppress("DEPRECATION")
    private fun device(intent: Intent): BluetoothDevice? =
        intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)

    private companion object {
        const val PAIR_TIMEOUT_MS = 60_000L
        val SERIAL_PORT: UUID = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
    }
}
