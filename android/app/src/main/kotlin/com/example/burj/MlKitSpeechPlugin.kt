package com.example.burj

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import android.os.ParcelFileDescriptor
import android.util.Log
import androidx.core.content.ContextCompat
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import com.google.mlkit.genai.common.DownloadStatus
import com.google.mlkit.genai.common.FeatureStatus
import com.google.mlkit.genai.common.audio.AudioSource
import com.google.mlkit.genai.speechrecognition.SpeechRecognition
import com.google.mlkit.genai.speechrecognition.SpeechRecognizer
import com.google.mlkit.genai.speechrecognition.SpeechRecognizerOptions
import com.google.mlkit.genai.speechrecognition.SpeechRecognizerResponse
import com.google.mlkit.genai.speechrecognition.speechRecognizerOptions
import com.google.mlkit.genai.speechrecognition.speechRecognizerRequest
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.IOException
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.Locale
import java.util.concurrent.atomic.AtomicBoolean

class MlKitSpeechPlugin : FlutterPlugin, MethodCallHandler, ActivityAware {

    private lateinit var channel: MethodChannel
    private lateinit var eventChannel: EventChannel
    private val scope = CoroutineScope(Dispatchers.Main + SupervisorJob())
    private var activity: Activity? = null
    private var streamHandler: TranscriptionStreamHandler? = null

    companion object {
        private const val TAG = "MlKitSpeech"
        private const val AUDIO_SAMPLE_RATE = 16000  // 16kHz mono 16-bit PCM
        private const val BYTES_PER_SAMPLE = 2
        private const val CHUNK_BYTES = AUDIO_SAMPLE_RATE * BYTES_PER_SAMPLE / 10  // 0.1s = 3200 bytes
        private const val THROTTLE_MS = 25L  // ~4x real-time (0.1s audio per 25ms)
    }

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel = MethodChannel(binding.binaryMessenger, "com.example.burj/ml_kit_speech")
        channel.setMethodCallHandler(this)

        streamHandler = TranscriptionStreamHandler()
        eventChannel = EventChannel(binding.binaryMessenger, "com.example.burj/ml_kit_speech_stream")
        eventChannel.setStreamHandler(streamHandler)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
        streamHandler = null
        scope.cancel()
    }

    // ActivityAware
    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
    }
    override fun onDetachedFromActivityForConfigChanges() { activity = null }
    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activity = binding.activity
    }
    override fun onDetachedFromActivity() { activity = null }

    override fun onMethodCall(call: MethodCall, result: Result) {
        when (call.method) {
            "checkAvailability" -> {
                val locale = call.argument<String>("locale") ?: "en-US"
                val mode = call.argument<String>("mode") ?: "basic"
                checkAvailability(locale, mode, result)
            }
            else -> result.notImplemented()
        }
    }

    private fun hasRecordAudioPermission(): Boolean {
        val ctx = activity ?: return false
        return ContextCompat.checkSelfPermission(
            ctx, Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED
    }

    /** Parse a BCP47 locale tag, falling back to manual split on failure. */
    private fun parseLocale(localeStr: String): Locale {
        return try {
            Locale.Builder().setLanguageTag(localeStr).build()
        } catch (e: Exception) {
            Log.w(TAG, "Failed to parse locale tag '$localeStr', falling back to split: ${e.message}")
            val parts = localeStr.split("-", "_")
            when (parts.size) {
                1 -> Locale(parts[0])
                2 -> Locale(parts[0], parts[1])
                else -> Locale(parts[0], parts[1], parts[2])
            }
        }
    }

    private fun parseMode(mode: String): Int = when (mode) {
        "advanced" -> SpeechRecognizerOptions.Mode.MODE_ADVANCED
        else -> SpeechRecognizerOptions.Mode.MODE_BASIC
    }

    private fun checkAvailability(localeStr: String, mode: String, result: Result) {
        scope.launch {
            var recognizer: SpeechRecognizer? = null
            try {
                val options = speechRecognizerOptions {
                    locale = parseLocale(localeStr)
                    preferredMode = parseMode(mode)
                }
                recognizer = SpeechRecognition.getClient(options)
                val status = recognizer.checkStatus()
                val statusStr = when (status) {
                    FeatureStatus.AVAILABLE -> "available"
                    FeatureStatus.DOWNLOADABLE -> "downloadable"
                    else -> "not_available"
                }
                result.success(statusStr)
            } catch (e: Exception) {
                result.error("CHECK_FAILED", e.message, null)
            } finally {
                recognizer?.close()
            }
        }
    }

    /**
     * Find the byte offset of the "data" chunk in a WAV file.
     * Handles non-standard headers (e.g. FFmpeg LIST/fact chunks).
     * Returns -1 on error.
     */
    private fun findWavDataOffset(file: File): Int {
        val fis = FileInputStream(file)
        try {
            val header = ByteArray(12)
            if (fis.read(header) < 12) return -1

            val riff = String(header, 0, 4)
            val wave = String(header, 8, 4)
            if (riff != "RIFF" || wave != "WAVE") {
                Log.e(TAG, "Not a valid WAV file: riff=$riff wave=$wave")
                return -1
            }

            var offset = 12
            val chunkHeader = ByteArray(8)
            while (true) {
                val read = fis.read(chunkHeader)
                if (read < 8) return -1

                val chunkId = String(chunkHeader, 0, 4)
                val chunkSize = ByteBuffer.wrap(chunkHeader, 4, 4)
                    .order(ByteOrder.LITTLE_ENDIAN).int

                offset += 8
                if (chunkId == "data") {
                    Log.i(TAG, "WAV data chunk found at offset $offset, size=$chunkSize")
                    return offset
                }

                val skipped = fis.skip(chunkSize.toLong())
                offset += skipped.toInt()
            }
        } finally {
            fis.close()
        }
    }

    // -------------------------------------------------------------------------
    // EventChannel StreamHandler — streams transcription events to Dart
    // -------------------------------------------------------------------------

    inner class TranscriptionStreamHandler : EventChannel.StreamHandler {
        private var eventSink: EventChannel.EventSink? = null
        private val cancelled = AtomicBoolean(false)
        private var writerThread: Thread? = null
        private var activeRecognizer: SpeechRecognizer? = null
        private var streamingJob: Job? = null

        override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
            eventSink = events
            cancelled.set(false)

            @Suppress("UNCHECKED_CAST")
            val args = arguments as? Map<String, Any>
            val filePath = args?.get("filePath") as? String
            val locale = args?.get("locale") as? String ?: "en-US"
            val mode = args?.get("mode") as? String ?: "basic"

            if (filePath == null) {
                events?.error("INVALID_ARGUMENT", "filePath is required", null)
                return
            }

            if (!hasRecordAudioPermission()) {
                events?.error("PERMISSION_DENIED",
                    "RECORD_AUDIO permission required.", null)
                return
            }

            val previousJob = streamingJob
            streamingJob = scope.launch {
                previousJob?.join()
                streamTranscription(filePath, locale, mode)
            }
        }

        override fun onCancel(arguments: Any?) {
            cancelled.set(true)
            writerThread?.interrupt()
            streamingJob?.cancel()
            try { activeRecognizer?.close() } catch (_: Exception) {}
            activeRecognizer = null
            eventSink = null
        }

        private suspend fun streamTranscription(
            filePath: String, localeStr: String, mode: String
        ) {
            var recognizer: SpeechRecognizer? = null
            var pipe: Array<ParcelFileDescriptor>? = null

            try {
                val file = File(filePath)
                if (!file.exists()) {
                    eventSink?.error("FILE_NOT_FOUND", "File not found: $filePath", null)
                    return
                }

                val dataOffset = findWavDataOffset(file)
                if (dataOffset < 0) {
                    eventSink?.error("INVALID_WAV", "Could not parse WAV header", null)
                    return
                }

                // 1. Create recognizer
                val options = speechRecognizerOptions {
                    locale = parseLocale(localeStr)
                    preferredMode = parseMode(mode)
                }
                recognizer = SpeechRecognition.getClient(options)
                activeRecognizer = recognizer

                // 2. Check status & download if needed
                var status = recognizer.checkStatus()
                Log.i(TAG, "featureStatus=$status")

                if (status == FeatureStatus.DOWNLOADABLE) {
                    Log.i(TAG, "Downloading model...")
                    recognizer.download().collect { ds ->
                        when (ds) {
                            is DownloadStatus.DownloadCompleted ->
                                Log.i(TAG, "Model download completed")
                            is DownloadStatus.DownloadFailed ->
                                throw Exception("Model download failed: ${ds.e.message}")
                            else -> {}
                        }
                    }
                    status = recognizer.checkStatus()
                }

                if (status != FeatureStatus.AVAILABLE) {
                    eventSink?.error("NOT_AVAILABLE",
                        "ML Kit speech not available (status=$status)", null)
                    return
                }

                if (cancelled.get()) return

                // 3. Create pipe and start writer thread
                pipe = ParcelFileDescriptor.createPipe()
                val writePfd = pipe[1]

                writerThread = Thread {
                    var fis: FileInputStream? = null
                    var fos: FileOutputStream? = null
                    try {
                        fis = FileInputStream(file)
                        fos = FileOutputStream(writePfd.fileDescriptor)
                        fis.skip(dataOffset.toLong())

                        val buffer = ByteArray(CHUNK_BYTES)
                        var written = 0L
                        while (!cancelled.get()) {
                            val n = fis.read(buffer)
                            if (n <= 0) break
                            fos.write(buffer, 0, n)
                            written += n
                            Thread.sleep(THROTTLE_MS)
                        }
                        fos.flush()
                        Log.i(TAG, "writer: done, streamed $written bytes")
                    } catch (e: IOException) {
                        Log.w(TAG, "writer: IO error: ${e.message}")
                    } catch (_: InterruptedException) {
                        Log.i(TAG, "writer: interrupted")
                    } finally {
                        try { fis?.close() } catch (_: IOException) {}
                        try { fos?.close() } catch (_: IOException) {}
                        // Close write-end PFD so ML Kit sees EOF and emits CompletedResponse.
                        try { writePfd.close() } catch (_: IOException) {}
                    }
                }
                writerThread!!.start()

                // 4. Collect recognition results (blocks until flow ends)
                Log.i(TAG, "starting recognition...")
                recognizer.startRecognition(
                    speechRecognizerRequest { audioSource = AudioSource.fromPfd(pipe[0]) }
                ).collect { response ->
                    if (cancelled.get()) return@collect
                    when (response) {
                        is SpeechRecognizerResponse.FinalTextResponse -> {
                            Log.i(TAG, "FinalText: ${response.text.take(100)}")
                            eventSink?.success(mapOf("type" to "final", "text" to response.text))
                        }
                        is SpeechRecognizerResponse.PartialTextResponse -> {
                            Log.d(TAG, "Partial: ${response.text.take(80)}")
                            eventSink?.success(mapOf("type" to "partial", "text" to response.text))
                        }
                        is SpeechRecognizerResponse.ErrorResponse -> {
                            val msg = response.e.message ?: ""
                            if (msg.contains("NO_SPEECH_DETECTED")) {
                                Log.i(TAG, "No speech detected")
                            } else {
                                Log.e(TAG, "Error: ${response.e.errorCode} $msg")
                                eventSink?.error("RECOGNITION_ERROR", msg, null)
                            }
                        }
                        is SpeechRecognizerResponse.CompletedResponse -> {
                            Log.i(TAG, "Recognition completed")
                        }
                    }
                }

                // 5. Flow ended — clean up and notify Dart
                try { recognizer.stopRecognition() } catch (_: Exception) {}
                writerThread?.join(3000)

                if (!cancelled.get()) {
                    eventSink?.success(mapOf(
                        "type" to "completed",
                        "bytesWritten" to 0L,
                        "reachedEof" to true
                    ))
                    eventSink?.endOfStream()
                }
                Log.i(TAG, "transcription done")
            } catch (_: CancellationException) {
                Log.i(TAG, "transcription cancelled")
            } catch (e: Exception) {
                Log.e(TAG, "transcription failed", e)
                if (!cancelled.get()) {
                    eventSink?.error("TRANSCRIPTION_FAILED", e.message, null)
                }
            } finally {
                activeRecognizer = null
                recognizer?.close()
                try { pipe?.get(0)?.close() } catch (_: IOException) {}
                try { pipe?.get(1)?.close() } catch (_: IOException) {}
                writerThread?.interrupt()
            }
        }
    }
}
