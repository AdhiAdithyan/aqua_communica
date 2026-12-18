package `in`.co.softland.aqua_communica

import android.annotation.SuppressLint
import android.content.Context
import android.provider.Settings
import java.net.NetworkInterface
import java.util.Collections
import java.util.Locale

/**
 * Softland device id helpers aligned with SecureCast:
 * DeviceIdentifier1 = MAC (cached), fallback ANDROID_ID.
 */
object DeviceIdentifier {
    private const val PREFS_NAME = "AUTHENTICATION"
    private const val PREF_STABLE_DEVICE_ID = "stable_device_identifier"

    fun getMacId(context: Context): String {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val cached = prefs.getString(PREF_STABLE_DEVICE_ID, null)?.trim().orEmpty()
        if (cached.isNotBlank() && cached != "00:00:00:00:00:00") {
            return cached
        }

        val resolved = resolveHardwareIdentifier(context)
        if (resolved.isNotBlank() && resolved != "00:00:00:00:00:00") {
            prefs.edit().putString(PREF_STABLE_DEVICE_ID, resolved).apply()
        }
        return resolved
    }

    @SuppressLint("HardwareIds")
    fun getAndroidId(context: Context): String {
        return Settings.Secure.getString(
            context.contentResolver,
            Settings.Secure.ANDROID_ID,
        )?.trim().orEmpty()
    }

    private fun resolveHardwareIdentifier(context: Context): String {
        return try {
            val interfaces = Collections.list(NetworkInterface.getNetworkInterfaces())
            val preferredNames = listOf("eth0", "wlan0", "en0", "eth1", "wlan1", "ap0")
            for (name in preferredNames) {
                val ni = interfaces.find { it.name.equals(name, ignoreCase = true) }
                if (ni != null) {
                    formatMacAddress(ni)?.let { return it }
                }
            }
            interfaces
                .filter { ni ->
                    ni.isUp && !ni.isLoopback && ni.hardwareAddress?.size == 6
                }
                .sortedBy { it.name }
                .firstNotNullOfOrNull { formatMacAddress(it) }
                ?: getAndroidId(context).ifBlank { "00:00:00:00:00:00" }
        } catch (_: Exception) {
            getAndroidId(context).ifBlank { "00:00:00:00:00:00" }
        }
    }

    private fun formatMacAddress(networkInterface: NetworkInterface): String? {
        val addr = networkInterface.hardwareAddress ?: return null
        if (addr.size != 6) return null
        val buf = StringBuilder()
        for (b in addr) {
            buf.append(String.format(Locale.ROOT, "%02X:", b))
        }
        if (buf.isEmpty()) return null
        buf.deleteCharAt(buf.length - 1)
        val mac = buf.toString()
        return if (mac == "00:00:00:00:00:00") null else mac
    }
}
