package top.cccg.globalmeow

import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.PlaybackParams
import android.media.audiofx.LoudnessEnhancer
import android.os.Build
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
        private const val LOUD_PLAYER_CHANNEL = "app.globalmeow/loud_player"
    }

    @Volatile
    private var progressSink: EventChannel.EventSink? = null

    private var loudPlayerChannel: MethodChannel? = null
    private var mediaPlayer: MediaPlayer? = null
    private var loudnessEnhancer: LoudnessEnhancer? = null
    private var activePlaySeq: Int = 0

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

        val lpChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            LOUD_PLAYER_CHANNEL
        )
        loudPlayerChannel = lpChannel
        lpChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "play" -> {
                    val path = call.argument<String>("path")
                    val rate = (call.argument<Double>("rate") ?: 1.0).toFloat().coerceIn(0.6f, 1.5f)
                    val gainMb = (call.argument<Int>("gainMb") ?: 1000).coerceIn(0, 1500)
                    val seq = call.argument<Int>("seq") ?: 0
                    if (path.isNullOrBlank()) {
                        result.error("INVALID_PATH", "Audio file path is empty", null)
                        return@setMethodCallHandler
                    }
                    try {
                        playLoudFile(path, rate, gainMb, seq)
                        result.success(true)
                    } catch (e: Exception) {
                        releaseLoudPlayer()
                        result.error("PLAY_FAILED", e.message, null)
                    }
                }
                "stop" -> {
                    releaseLoudPlayer()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun playLoudFile(path: String, rate: Float, gainMb: Int, seq: Int) {
        releaseLoudPlayer()
        activePlaySeq = seq
        val mp = MediaPlayer().apply {
            setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build()
            )
            setDataSource(path)
            setVolume(1.0f, 1.0f)
            prepare()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && kotlin.math.abs(rate - 1.0f) > 0.01f) {
                try {
                    playbackParams = PlaybackParams().setSpeed(rate)
                } catch (_: Exception) {}
            }
            setOnCompletionListener {
                val finishedSeq = activePlaySeq
                releaseLoudPlayer()
                runOnUiThread {
                    loudPlayerChannel?.invokeMethod("onComplete", mapOf("seq" to finishedSeq))
                }
            }
            setOnErrorListener { _, _, _ ->
                val failedSeq = activePlaySeq
                releaseLoudPlayer()
                runOnUiThread {
                    loudPlayerChannel?.invokeMethod("onComplete", mapOf("seq" to failedSeq))
                }
                true
            }
        }
        mediaPlayer = mp
        if (gainMb > 0) {
            try {
                val enhancer = LoudnessEnhancer(mp.audioSessionId)
                enhancer.setTargetGain(gainMb)
                enhancer.enabled = true
                loudnessEnhancer = enhancer
            } catch (_: Exception) {
                // Device audio HAL may not support LoudnessEnhancer; fall back to normal 1.0 volume.
            }
        }
        mp.start()
    }

    private fun releaseLoudPlayer() {
        try {
            loudnessEnhancer?.enabled = false
            loudnessEnhancer?.release()
        } catch (_: Exception) {}
        loudnessEnhancer = null
        try {
            mediaPlayer?.stop()
        } catch (_: Exception) {}
        try {
            mediaPlayer?.release()
        } catch (_: Exception) {}
        mediaPlayer = null
    }

    override fun onDestroy() {
        releaseLoudPlayer()
        super.onDestroy()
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
