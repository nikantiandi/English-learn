package com.englishlearn.english_learn_mobile

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.BufferedReader
import java.io.File
import java.io.FileOutputStream
import java.io.InputStreamReader
import java.util.Locale

class MainActivity : AudioServiceActivity() {
    companion object {
        private const val PERMISSION_CHANNEL = "com.englishlearn.mobile/permissions"
        private const val TTS_CHANNEL = "com.englishlearn.mobile/tts"
        private const val SHARE_CHANNEL = "com.englishlearn.mobile/share"
        private const val SYSTEM_CHANNEL = "com.englishlearn.mobile/system"
        private const val REQ_POST_NOTIFICATIONS = 1001
        private const val REQ_PICK_TEXT_FILE = 1002
        private const val REQ_PICK_IMAGE_FILE = 1003
    }

    private var tts: TextToSpeech? = null
    private var ttsReady = false
    private var ttsInitFailed = false
    private var ttsChannel: MethodChannel? = null
    private var shareChannel: MethodChannel? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private var pendingSpeak: (() -> Unit)? = null
    private var pendingSpeakUtteranceId: String? = null
    private var activeFinalUtteranceId: String? = null
    private var pendingFilePickResult: MethodChannel.Result? = null
    private var pendingImagePickResult: MethodChannel.Result? = null

    private var audioManager: AudioManager? = null
    private var audioFocusRequest: AudioFocusRequest? = null

    private var pendingSharedPayload: Map<String, String>? = null
    private var pendingProcessText: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
        captureShareIntent(intent, emitLive = false)
        captureProcessTextIntent(intent, emitLive = false)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureShareIntent(intent, emitLive = true)
        captureProcessTextIntent(intent, emitLive = true)
    }

    private fun captureProcessTextIntent(intent: Intent?, emitLive: Boolean) {
        if (intent == null) return
        if (intent.action == Intent.ACTION_PROCESS_TEXT) {
            val selected = intent.getCharSequenceExtra(Intent.EXTRA_PROCESS_TEXT)
                ?.toString()
                ?.trim()
                .orEmpty()
            if (selected.isEmpty()) return
            if (emitLive && shareChannel != null) {
                mainHandler.post {
                    shareChannel?.invokeMethod("onProcessText", selected)
                }
            } else {
                pendingProcessText = selected
            }
        }
    }

    private fun captureShareIntent(intent: Intent?, emitLive: Boolean) {
        if (intent == null) return
        if (intent.action == Intent.ACTION_SEND && intent.type?.startsWith("text/") == true) {
            val sharedText = intent.getStringExtra(Intent.EXTRA_TEXT)?.trim().orEmpty()
            val sharedSubject = intent.getStringExtra(Intent.EXTRA_SUBJECT)?.trim().orEmpty()
            if (sharedText.isEmpty()) return
            val payload = mapOf("text" to sharedText, "subject" to sharedSubject)
            if (emitLive && shareChannel != null) {
                mainHandler.post {
                    shareChannel?.invokeMethod("onSharedText", payload)
                }
            } else {
                pendingSharedPayload = payload
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PERMISSION_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "requestNotificationPermission") {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        val granted = ContextCompat.checkSelfPermission(
                            this,
                            Manifest.permission.POST_NOTIFICATIONS,
                        ) == PackageManager.PERMISSION_GRANTED
                        if (!granted) {
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                REQ_POST_NOTIFICATIONS,
                            )
                        }
                        result.success(granted)
                    } else {
                        result.success(true)
                    }
                } else {
                    result.notImplemented()
                }
            }

        val shareCh = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SHARE_CHANNEL)
        shareChannel = shareCh
        shareCh.setMethodCallHandler { call, result ->
            when (call.method) {
                "consumeInitialSharedText" -> {
                    val payload = pendingSharedPayload
                    pendingSharedPayload = null
                    result.success(payload)
                }
                "consumeInitialProcessText" -> {
                    val text = pendingProcessText
                    pendingProcessText = null
                    result.success(text)
                }
                else -> result.notImplemented()
            }
        }

        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, TTS_CHANNEL)
        ttsChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "speak" -> {
                    val text = call.argument<String>("text")?.trim().orEmpty()
                    val rate = (call.argument<Double>("rate") ?: 1.0).toFloat().coerceIn(0.5f, 2.0f)
                    val localeCode = call.argument<String>("locale") ?: "en-US"
                    val utteranceId = call.argument<String>("utteranceId") ?: "utt_${System.currentTimeMillis()}"
                    if (text.isEmpty()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    speakInternal(text, rate, localeCode, utteranceId)
                    result.success(true)
                }
                "stop" -> {
                    pendingSpeak = null
                    pendingSpeakUtteranceId = null
                    activeFinalUtteranceId = null
                    tts?.stop()
                    abandonTtsAudioFocus()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SYSTEM_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isCellularNetwork" -> {
                        result.success(isOnCellularNetwork())
                    }
                    "getAppVersion" -> {
                        result.success(resolveAppVersion())
                    }
                    "pickTextFile" -> {
                        if (pendingFilePickResult != null) {
                            result.error("BUSY", "文件选择窗口已打开", null)
                            return@setMethodCallHandler
                        }
                        pendingFilePickResult = result
                        val pickIntent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                            putExtra(
                                Intent.EXTRA_MIME_TYPES,
                                arrayOf("text/plain", "text/markdown", "text/*"),
                            )
                        }
                        try {
                            @Suppress("DEPRECATION")
                            startActivityForResult(pickIntent, REQ_PICK_TEXT_FILE)
                        } catch (e: Throwable) {
                            pendingFilePickResult = null
                            result.error("PICK_FAILED", "无法打开系统文件选择器：${e.message}", null)
                        }
                    }
                    "pickImageFile" -> {
                        if (pendingImagePickResult != null) {
                            result.error("BUSY", "图片选择窗口已打开", null)
                            return@setMethodCallHandler
                        }
                        pendingImagePickResult = result
                        val pickIntent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "image/*"
                        }
                        try {
                            @Suppress("DEPRECATION")
                            startActivityForResult(pickIntent, REQ_PICK_IMAGE_FILE)
                        } catch (e: Throwable) {
                            pendingImagePickResult = null
                            result.error("PICK_FAILED", "无法打开系统相册：${e.message}", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun isOnCellularNetwork(): Boolean {
        val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
            ?: return false
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                val net = cm.activeNetwork ?: return false
                val caps = cm.getNetworkCapabilities(net) ?: return false
                caps.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) &&
                    !caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) &&
                    !caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET)
            } else {
                @Suppress("DEPRECATION")
                val info = cm.activeNetworkInfo
                @Suppress("DEPRECATION")
                info != null && info.isConnected && info.type == ConnectivityManager.TYPE_MOBILE
            }
        } catch (_: Throwable) {
            false
        }
    }

    private fun resolveAppVersion(): String {
        return try {
            val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                packageManager.getPackageInfo(
                    packageName,
                    PackageManager.PackageInfoFlags.of(0),
                )
            } else {
                @Suppress("DEPRECATION")
                packageManager.getPackageInfo(packageName, 0)
            }
            info.versionName ?: "1.0.0"
        } catch (_: Throwable) {
            "1.0.0"
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == REQ_PICK_TEXT_FILE) {
            val res = pendingFilePickResult
            pendingFilePickResult = null
            if (res == null) return
            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                res.success(null)
                return
            }
            val uri: Uri = data.data!!
            try {
                var displayName = "imported.txt"
                contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        if (idx >= 0) {
                            val name = cursor.getString(idx)
                            if (!name.isNullOrBlank()) displayName = name
                        }
                    }
                }
                val maxTextBytes = 2 * 1024 * 1024
                val content = contentResolver.openInputStream(uri)?.use { stream ->
                    val out = java.io.ByteArrayOutputStream()
                    val buf = ByteArray(16 * 1024)
                    var total = 0
                    while (true) {
                        val read = stream.read(buf)
                        if (read <= 0) break
                        total += read
                        if (total > maxTextBytes) {
                            res.error("TOO_LARGE", "文本文件过大（上限 2 MB），请拆分后导入", null)
                            return
                        }
                        out.write(buf, 0, read)
                    }
                    out.toString(Charsets.UTF_8.name())
                } ?: ""
                res.success(mapOf("name" to displayName, "content" to content))
            } catch (e: Throwable) {
                res.error("READ_FAILED", "读取本地文本文件失败：${e.message}", null)
            }
            return
        }
        if (requestCode == REQ_PICK_IMAGE_FILE) {
            val res = pendingImagePickResult
            pendingImagePickResult = null
            if (res == null) return
            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                res.success(null)
                return
            }
            val uri: Uri = data.data!!
            try {
                var displayName = "avatar.jpg"
                contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        if (idx >= 0) {
                            val name = cursor.getString(idx)
                            if (!name.isNullOrBlank()) displayName = name
                        }
                    }
                }
                val rawExt = displayName.substringAfterLast('.', "jpg").lowercase()
                val safeExt = if (rawExt in setOf("png", "jpg", "jpeg", "webp", "bmp", "gif")) ".$rawExt" else ".jpg"
                val outFile = File(cacheDir, "picked_avatar_${System.currentTimeMillis()}$safeExt")
                contentResolver.openInputStream(uri)?.use { input ->
                    FileOutputStream(outFile).use { output ->
                        val maxBytes = 12L * 1024L * 1024L
                        val buf = ByteArray(16 * 1024)
                        var total = 0L
                        while (true) {
                            val read = input.read(buf)
                            if (read <= 0) break
                            total += read
                            if (total > maxBytes) {
                                outFile.delete()
                                res.error("TOO_LARGE", "头像图片不能超过 12 MB", null)
                                return
                            }
                            output.write(buf, 0, read)
                        }
                    }
                } ?: run {
                    res.error("READ_FAILED", "无法读取所选图片文件", null)
                    return
                }
                res.success(outFile.absolutePath)
            } catch (e: Throwable) {
                res.error("READ_FAILED", "读取图片失败：${e.message}", null)
            }
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    private fun requestTtsAudioFocus() {
        val am = audioManager ?: return
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val attrs = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ASSISTANCE_ACCESSIBILITY)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build()
                val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
                    .setAudioAttributes(attrs)
                    .setAcceptsDelayedFocusGain(false)
                    .build()
                audioFocusRequest = req
                am.requestAudioFocus(req)
            } else {
                @Suppress("DEPRECATION")
                am.requestAudioFocus(
                    null,
                    AudioManager.STREAM_MUSIC,
                    AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK,
                )
            }
        } catch (_: Throwable) {}
    }

    private fun abandonTtsAudioFocus() {
        val am = audioManager ?: return
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                audioFocusRequest?.let { am.abandonAudioFocusRequest(it) }
                audioFocusRequest = null
            } else {
                @Suppress("DEPRECATION")
                am.abandonAudioFocus(null)
            }
        } catch (_: Throwable) {}
    }

    private fun emitTtsError(utteranceId: String?, reason: String) {
        abandonTtsAudioFocus()
        mainHandler.post {
            ttsChannel?.invokeMethod(
                "onError",
                mapOf(
                    "utteranceId" to (utteranceId ?: ""),
                    "reason" to reason,
                ),
            )
        }
    }

    private fun ensureTts(utteranceId: String, onReady: () -> Unit) {
        if (tts != null && ttsReady) {
            onReady()
            return
        }
        if (ttsInitFailed) {
            tts?.shutdown()
            tts = null
            ttsReady = false
            ttsInitFailed = false
        }
        pendingSpeak = onReady
        pendingSpeakUtteranceId = utteranceId
        if (tts != null) return
        tts = TextToSpeech(applicationContext) { status ->
            if (status == TextToSpeech.SUCCESS) {
                ttsReady = true
                ttsInitFailed = false
                tts?.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                    override fun onStart(utteranceId: String?) {}
                    override fun onDone(utteranceId: String?) {
                        if (utteranceId != null && utteranceId == activeFinalUtteranceId) {
                            abandonTtsAudioFocus()
                            mainHandler.post {
                                ttsChannel?.invokeMethod("onDone", utteranceId)
                            }
                        }
                    }
                    @Deprecated("Deprecated in Java")
                    override fun onError(utteranceId: String?) {
                        emitTtsError(utteranceId, "系统语音朗读失败，请检查设备 TTS 设置")
                    }
                    override fun onError(utteranceId: String?, errorCode: Int) {
                        emitTtsError(utteranceId, "系统语音朗读失败（错误码 $errorCode）")
                    }
                })
                val action = pendingSpeak
                pendingSpeak = null
                pendingSpeakUtteranceId = null
                action?.invoke()
            } else {
                ttsReady = false
                ttsInitFailed = true
                val failedId = pendingSpeakUtteranceId
                pendingSpeak = null
                pendingSpeakUtteranceId = null
                emitTtsError(failedId, "系统语音引擎初始化失败，请确认手机已启用文字转语音服务")
            }
        }
    }

    private fun splitForTts(text: String, maxLen: Int): List<String> {
        if (text.length <= maxLen) return listOf(text)
        val chunks = mutableListOf<String>()
        var remaining = text.trim()
        while (remaining.length > maxLen) {
            var cut = remaining.lastIndexOf(". ", maxLen)
            if (cut < maxLen / 2) cut = remaining.lastIndexOf("? ", maxLen)
            if (cut < maxLen / 2) cut = remaining.lastIndexOf("! ", maxLen)
            if (cut < maxLen / 2) cut = remaining.lastIndexOf(' ', maxLen)
            if (cut <= 0) cut = maxLen
            else cut += 1
            chunks.add(remaining.substring(0, cut).trim())
            remaining = remaining.substring(cut).trim()
        }
        if (remaining.isNotEmpty()) {
            chunks.add(remaining)
        }
        return chunks
    }

    private fun speakInternal(text: String, rate: Float, localeCode: String, utteranceId: String) {
        ensureTts(utteranceId) {
            val engine = tts
            if (engine == null) {
                emitTtsError(utteranceId, "语音引擎未就绪")
                return@ensureTts
            }
            val locale = if (localeCode.equals("en-GB", ignoreCase = true)) {
                Locale.UK
            } else {
                Locale.US
            }
            var langRes = engine.setLanguage(locale)
            if (langRes == TextToSpeech.LANG_MISSING_DATA || langRes == TextToSpeech.LANG_NOT_SUPPORTED) {
                langRes = engine.setLanguage(Locale.ENGLISH)
            }
            if (langRes == TextToSpeech.LANG_MISSING_DATA || langRes == TextToSpeech.LANG_NOT_SUPPORTED) {
                emitTtsError(utteranceId, "手机缺少英语离线语音包，请在系统「文字转语音」设置中下载英语语音")
                return@ensureTts
            }
            requestTtsAudioFocus()
            engine.setSpeechRate(rate)
            val maxLen = TextToSpeech.getMaxSpeechInputLength().coerceIn(500, 3800) - 50
            val chunks = splitForTts(text, maxLen)
            activeFinalUtteranceId = utteranceId
            for (i in chunks.indices) {
                val queueMode = if (i == 0) TextToSpeech.QUEUE_FLUSH else TextToSpeech.QUEUE_ADD
                val chunkId = if (i == chunks.lastIndex) utteranceId else "${utteranceId}_part_$i"
                val code = engine.speak(chunks[i], queueMode, null, chunkId)
                if (code == TextToSpeech.ERROR) {
                    emitTtsError(utteranceId, "系统语音朗读调用失败")
                    return@ensureTts
                }
            }
        }
    }

    override fun onDestroy() {
        pendingSpeak = null
        pendingSpeakUtteranceId = null
        activeFinalUtteranceId = null
        tts?.stop()
        tts?.shutdown()
        tts = null
        ttsReady = false
        abandonTtsAudioFocus()
        super.onDestroy()
    }
}
