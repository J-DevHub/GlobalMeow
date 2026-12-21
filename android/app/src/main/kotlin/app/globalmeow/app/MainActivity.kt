package app.globalmeow.app

import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL

class MainActivity : FlutterActivity() {
    companion object {
        private const val UPDATER_METHOD_CHANNEL = "app.globalmeow/updater"
        private const val UPDATER_PROGRESS_CHANNEL = "app.globalmeow/updater_progress"
        private const val LAUNCHER_ICON_CHANNEL = "app.globalmeow/launcher_icon"
    }

    @Volatile
    private var progressSink: EventChannel.EventSink? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            UPDATER_PROGRESS_CHANNEL
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                progressSink = events
            }

            override fun onCancel(arguments: Any?) {
                progressSink = null
            }
        })

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            UPDATER_METHOD_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "downloadAndInstall" -> {
                    val apkUrl = call.argument<String>("url")
                    if (apkUrl.isNullOrBlank()) {
                        result.error("INVALID_URL", "APK URL is empty", null)
                        return@setMethodCallHandler
                    }
                    result.success(null)
                    downloadAndInstallApk(apkUrl)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            LAUNCHER_ICON_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "setGoldIcon" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    try {
                        switchLauncherIcon(enabled)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("ICON_SWITCH_FAILED", e.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun switchLauncherIcon(useGold: Boolean) {
        val pm = packageManager
        val normal = ComponentName(this, "$packageName.MainActivityNormal")
        val gold = ComponentName(this, "$packageName.MainActivityGold")

        val goldState = pm.getComponentEnabledSetting(gold)
        val currentlyGold = goldState == PackageManager.COMPONENT_ENABLED_STATE_ENABLED
        if (currentlyGold == useGold) {
            return
        }

        val targetEnable = if (useGold) gold else normal
        val targetDisable = if (useGold) normal else gold

        pm.setComponentEnabledSetting(
            targetEnable,
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
            PackageManager.DONT_KILL_APP
        )
        pm.setComponentEnabledSetting(
            targetDisable,
            PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
            PackageManager.DONT_KILL_APP
        )
    }

    private fun emitProgress(percent: Int, phase: String, error: String? = null) {
        runOnUiThread {
            val payload = hashMapOf<String, Any?>(
                "percent" to percent,
                "phase" to phase,
                "error" to error
            )
            progressSink?.success(payload)
        }
    }

    private fun downloadAndInstallApk(apkUrl: String) {
        Thread {
            try {
                emitProgress(0, "downloading")
                var currentUrl = apkUrl
                var activeConn: HttpURLConnection? = null
                for (hop in 0..5) {
                    val conn = (URL(currentUrl).openConnection() as HttpURLConnection).apply {
                        instanceFollowRedirects = true
                        connectTimeout = 20_000
                        readTimeout = 60_000
                        setRequestProperty("User-Agent", "GlobalMeow-Android-Updater")
                    }
                    val code = conn.responseCode
                    if (code in 301..308) {
                        val loc = conn.getHeaderField("Location")
                        conn.disconnect()
                        if (loc.isNullOrBlank()) break
                        currentUrl = URL(URL(currentUrl), loc).toString()
                        continue
                    }
                    activeConn = conn
                    break
                }

                val conn = activeConn ?: throw RuntimeException("无法连接到下载服务器")
                if (conn.responseCode !in 200..299) {
                    val code = conn.responseCode
                    conn.disconnect()
                    throw RuntimeException("下载失败 (HTTP $code)")
                }

                val total = conn.contentLengthLong
                val outFile = File(cacheDir, "globalmeow-update.apk")
                if (outFile.exists()) {
                    outFile.delete()
                }

                conn.inputStream.use { input ->
                    FileOutputStream(outFile).use { output ->
                        val buffer = ByteArray(16 * 1024)
                        var downloaded = 0L
                        var lastPct = -1
                        while (true) {
                            val read = input.read(buffer)
                            if (read <= 0) break
                            output.write(buffer, 0, read)
                            downloaded += read
                            val pct = if (total > 0) {
                                ((downloaded * 100L) / total).toInt().coerceIn(0, 99)
                            } else {
                                50
                            }
                            if (pct != lastPct) {
                                lastPct = pct
                                emitProgress(pct, "downloading")
                            }
                        }
                    }
                }
                conn.disconnect()

                emitProgress(100, "installing")
                val uri = FileProvider.getUriForFile(
                    this,
                    "${packageName}.fileprovider",
                    outFile
                )
                val installIntent = Intent(Intent.ACTION_VIEW).apply {
                    setDataAndType(uri, "application/vnd.android.package-archive")
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                runOnUiThread {
                    startActivity(installIntent)
                }
            } catch (e: Exception) {
                emitProgress(0, "error", e.message ?: "下载或调起安装失败")
            }
        }.start()
    }
}
