package com.itsash.snoop

import android.content.Context
import android.net.wifi.WifiManager
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.net.InetAddress
import java.util.concurrent.Executors

/**
 * Channels (names match `lib/platform/`):
 * - `com.itsash.snoop/device` (method): `keepScreenOn`, `vibrate(ms)`,
 *   `setTone([freqHz, periodMs])`, `stopTone`, `sdkInt`.
 * - `com.itsash.snoop/field` (events): `[x, y, z, accuracy, uncalibrated]`.
 * - `com.itsash.snoop/net` (method): `networkInfo`, `multicast`, `ping`, `nsd`, `arp`.
 */
class MainActivity : FlutterActivity() {
    private val tone = ToneGenerator()
    private val io = Executors.newFixedThreadPool(32)
    private var lock: WifiManager.MulticastLock? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, "$CHANNEL/device").setMethodCallHandler { call, result ->
            when (call.method) {
                "keepScreenOn" -> {
                    val on = call.arguments as? Boolean ?: false
                    if (on) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    }
                    result.success(null)
                }
                "vibrate" -> {
                    vibrate((call.arguments as? Number)?.toLong() ?: 30L)
                    result.success(null)
                }
                "setTone" -> {
                    val args = call.arguments as? List<*>
                    val freq = (args?.getOrNull(0) as? Number)?.toDouble() ?: 0.0
                    val period = (args?.getOrNull(1) as? Number)?.toInt() ?: 0
                    tone.set(freq, period)
                    result.success(null)
                }
                "stopTone" -> {
                    tone.stop()
                    result.success(null)
                }
                "sdkInt" -> result.success(Build.VERSION.SDK_INT)
                else -> result.notImplemented()
            }
        }

        EventChannel(messenger, "$CHANNEL/field")
            .setStreamHandler(MagnetStreamHandler(applicationContext))

        MethodChannel(messenger, "$CHANNEL/net").setMethodCallHandler { call, result ->
            when (call.method) {
                "networkInfo" -> io.execute {
                    val m = try { NetInfoReader.read(this)?.toMap() } catch (_: Exception) { null }
                    runOnUiThread { result.success(m) }
                }
                "multicast" -> {
                    setMulticast(call.arguments as? Boolean ?: false)
                    result.success(null)
                }
                "ping" -> {
                    val ip = call.argument<String>("ip")
                    val timeout = call.argument<Int>("timeout") ?: 400
                    io.execute {
                        var ms = -1.0
                        try {
                            val t0 = System.nanoTime()
                            if (InetAddress.getByName(ip).isReachable(timeout)) {
                                ms = (System.nanoTime() - t0) / 1_000_000.0
                            }
                        } catch (_: Exception) {
                        }
                        runOnUiThread { result.success(ms) }
                    }
                }
                "nsd" -> {
                    val types = call.argument<List<String>>("types") ?: emptyList()
                    val duration = (call.argument<Int>("duration") ?: 5000).toLong()
                    NsdBrowser(this).browse(types, duration) { hits -> result.success(hits) }
                }
                "arp" -> io.execute {
                    val m = readArpTable()
                    runOnUiThread { result.success(m) }
                }
                else -> result.notImplemented()
            }
        }
    }

    /**
     * ip -> MAC from /proc/net/arp. Android 10+ blocks this for apps (the file
     * only has its header), so an empty map is a normal result there.
     */
    private fun readArpTable(): Map<String, String> {
        val out = HashMap<String, String>()
        try {
            File("/proc/net/arp").readLines().drop(1).forEach { line ->
                val p = line.trim().split(Regex("\\s+"))
                if (p.size >= 4) {
                    val mac = p[3].uppercase()
                    if (mac != "00:00:00:00:00:00" && mac.length == 17) out[p[0]] = mac
                }
            }
        } catch (_: Exception) {
        }
        return out
    }

    @Suppress("DEPRECATION")
    private fun setMulticast(on: Boolean) {
        try {
            if (on) {
                if (lock == null) {
                    val wm = applicationContext.getSystemService(WIFI_SERVICE) as WifiManager
                    lock = wm.createMulticastLock("snoop").apply { setReferenceCounted(false) }
                }
                lock?.acquire()
            } else {
                lock?.release()
            }
        } catch (_: Exception) {
        }
    }

    override fun onPause() {
        tone.stop()
        super.onPause()
    }

    override fun onDestroy() {
        tone.stop()
        io.shutdownNow()
        setMulticast(false)
        super.onDestroy()
    }

    @Suppress("DEPRECATION")
    private fun vibrate(ms: Long) {
        val vibrator: Vibrator? = if (Build.VERSION.SDK_INT >= 31) {
            (getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)?.defaultVibrator
        } else {
            getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }
        if (vibrator == null || !vibrator.hasVibrator()) return
        vibrator.vibrate(VibrationEffect.createOneShot(ms.coerceIn(5, 500), VibrationEffect.DEFAULT_AMPLITUDE))
    }

    private companion object {
        const val CHANNEL = "com.itsash.snoop"
    }
}
