package com.englishlearn.english_learn_mobile

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

class MainActivity : AudioServiceActivity() {
    companion object {
        private const val PERMISSION_CHANNEL = "com.englishlearn.mobile/permissions"
        private const val TTS_CHANNEL = "com.englishlearn.mobile/tts"
        private const val SHARE_CHANNEL = "com.englishlearn.mobile/share"
        private const val REQ_POST_NOTIFICATIONS = 1001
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

    private var audioManager: AudioManager? = null
    private var audioFocusRequest: AudioFocusRequest? = null

    private var pendingSharedPayload: Map<String, String>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
        captureShareIntent(intent, emitLive = false)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        captureShareIntent(intent, emitLive = true)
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
