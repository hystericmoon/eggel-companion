package com.eggelcompanion.eggel_companion

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.AudioTrack
import android.media.MediaRecorder
import android.media.audiofx.NoiseSuppressor
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.view.WindowManager
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.tanh

/** Bluetooth media outputs: 8 = A2DP, 26 = BLE headset, 27 = BLE speaker. */
val bluetoothOutputs = setOf(AudioDeviceInfo.TYPE_BLUETOOTH_A2DP, 26, 27)

/**
 * The "eggel/megaphone" channel: the phone's own microphone, live, out of the
 * Bluetooth speaker. It plays as media, so the media volume sets how loud it
 * is, and other players pause while it runs. It never plays through the phone
 * itself, where it would howl at once.
 *
 * start -> "ok", "allowed" (permission just given: ask again), or an error
 * code; stop; poll -> {on, level 0..1, error}.
 */
class MegaphoneBridge(private val activity: Activity, private val audio: AudioManager) {
    private val main = Handler(Looper.getMainLooper())
    private var session: Session? = null
    private var error = ""
    private var pending: MethodChannel.Result? = null
    private val focus = AudioManager.OnAudioFocusChangeListener { change ->
        // A phone call or another player took over.
        if (change < 0 && change != AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK) stop("interrupted")
    }

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> start(result)
            "stop" -> { stop(); result.success(null) }
            "poll" -> result.success(
                mapOf("on" to (session != null), "level" to (session?.level ?: 0.0), "error" to error)
            )
            else -> result.notImplemented()
        }
    }

    fun onPermissionResult(requestCode: Int, grantResults: IntArray) {
        if (requestCode != REQUEST_CODE) return
        val ok = grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED
        pending?.success(if (ok) "allowed" else "denied")
        pending = null
    }

    @Suppress("DEPRECATION") // the replacement needs API 26
    private fun start(result: MethodChannel.Result) {
        if (session != null) return result.success("ok")
        if (activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            if (pending != null) return result.success("denied")
            pending = result
            activity.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), REQUEST_CODE)
            return
        }
        val speaker = audio.getDevices(AudioManager.GET_DEVICES_OUTPUTS).firstOrNull { it.type in bluetoothOutputs }
            ?: return result.success("noSpeaker")
        val granted = audio.requestAudioFocus(
            focus, AudioManager.STREAM_MUSIC, AudioManager.AUDIOFOCUS_GAIN_TRANSIENT
        )
        if (granted != AudioManager.AUDIOFOCUS_REQUEST_GRANTED) return result.success("interrupted")
        val mic = audio.getDevices(AudioManager.GET_DEVICES_INPUTS)
            .firstOrNull { it.type == AudioDeviceInfo.TYPE_BUILTIN_MIC }
        error = ""
        activity.window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        lateinit var s: Session
        s = Session(mic, speaker) { code -> main.post { if (session === s) stop(code) } }
        session = s
        s.begin()
        result.success("ok")
    }

    /** Also called when the app leaves the screen: Android mutes the mic there. */
    @Suppress("DEPRECATION")
    fun stop(code: String = "") {
        val s = session ?: return
        session = null
        error = code
        s.running = false
        activity.window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        audio.abandonAudioFocus(focus)
    }

    /** One press: its own recorder, player and thread, all released at the end. */
    private class Session(
        private val mic: AudioDeviceInfo?,
        private val speaker: AudioDeviceInfo,
        private val onError: (String) -> Unit,
    ) {
        @Volatile var running = true
        @Volatile var level = 0.0

        fun begin() {
            thread(name = "megaphone") {
                Process.setThreadPriority(Process.THREAD_PRIORITY_URGENT_AUDIO)
                try {
                    run()
                } catch (e: Exception) {
                    if (running) onError("failed")
                }
            }
        }

        @SuppressLint("MissingPermission") // checked in start()
        private fun run() {
            var rec: AudioRecord? = null
            var out: AudioTrack? = null
            var ns: NoiseSuppressor? = null
            try {
                val pcm = AudioFormat.ENCODING_PCM_16BIT
                val recMin = AudioRecord.getMinBufferSize(RATE, AudioFormat.CHANNEL_IN_MONO, pcm)
                val outMin = AudioTrack.getMinBufferSize(RATE, AudioFormat.CHANNEL_OUT_MONO, pcm)
                rec = AudioRecord(
                    MediaRecorder.AudioSource.MIC, RATE, AudioFormat.CHANNEL_IN_MONO, pcm,
                    max(recMin, CHUNK * 2 * 4),
                )
                out = AudioTrack.Builder()
                    .setAudioAttributes(
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_MEDIA)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                            .build()
                    )
                    .setAudioFormat(
                        AudioFormat.Builder().setSampleRate(RATE).setEncoding(pcm)
                            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build()
                    )
                    .setBufferSizeInBytes(max(outMin, CHUNK * 2 * 2))
                    .apply {
                        if (Build.VERSION.SDK_INT >= 26) setPerformanceMode(AudioTrack.PERFORMANCE_MODE_LOW_LATENCY)
                    }
                    .build()
                if (rec.state != AudioRecord.STATE_INITIALIZED || out.state != AudioTrack.STATE_INITIALIZED) {
                    return onError("failed")
                }
                // Without this a Bluetooth microphone could be picked instead.
                if (mic != null) rec.preferredDevice = mic
                out.preferredDevice = speaker
                if (NoiseSuppressor.isAvailable()) {
                    ns = NoiseSuppressor.create(rec.audioSessionId)?.also { it.enabled = true }
                }
                rec.startRecording()
                out.play()
                pump(rec, out)
            } finally {
                try { ns?.release() } catch (_: Exception) {}
                try { rec?.release() } catch (_: Exception) {}
                try { out?.release() } catch (_: Exception) {}
            }
        }

        private fun pump(rec: AudioRecord, out: AudioTrack) {
            val buf = ShortArray(CHUNK)
            // High-pass at 120 Hz: takes out handling noise and low rumble.
            val a = exp(-2 * PI * 120 / RATE)
            var lastIn = 0.0
            var lastOut = 0.0
            var fade = 0.0
            val step = 1.0 / (RATE * 0.03) // 30 ms in and out, so it never clicks
            while (true) {
                val n = rec.read(buf, 0, CHUNK)
                if (n <= 0) return onError("failed")
                val ending = !running
                var peak = 0.0
                for (i in 0 until n) {
                    val x = buf[i] / 32768.0
                    lastOut = a * (lastOut + x - lastIn)
                    lastIn = x
                    fade = (fade + if (ending) -step else step).coerceIn(0.0, 1.0)
                    // tanh: louder voice without harsh clipping, never past full scale.
                    val y = tanh(lastOut * GAIN) * fade
                    peak = max(peak, abs(y))
                    buf[i] = (y * 32767).toInt().toShort()
                }
                level = max(peak, level * 0.85)
                // The speaker went away: don't carry on through the phone.
                val route = out.routedDevice
                if (route != null && route.type !in bluetoothOutputs) {
                    if (running) onError("noSpeaker")
                    return
                }
                if (out.write(buf, 0, n) < 0) {
                    if (running) onError("failed")
                    return
                }
                if (ending && fade == 0.0) {
                    // Let the last words out instead of cutting them.
                    out.stop()
                    Thread.sleep(150)
                    return
                }
            }
        }
    }

    companion object {
        private const val REQUEST_CODE = 4712
        private const val RATE = 48_000
        private const val CHUNK = 480 // 10 ms

        /** Voice boost. Higher is louder but whistles sooner near the speaker. */
        private const val GAIN = 2.0
    }
}
