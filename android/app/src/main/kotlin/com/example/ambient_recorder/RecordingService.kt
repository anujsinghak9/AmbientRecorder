package com.example.ambient_recorder

import android.app.*
import android.content.Intent
import android.media.MediaRecorder
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import androidx.core.app.NotificationCompat
import java.io.File
import java.text.SimpleDateFormat
import java.util.*

/**
 * Visible, user-started microphone foreground service.
 * This starter rotates MediaRecorder every 10 minutes. Device testing is required:
 * recorder restarts can create a small boundary gap. For strict gapless segmentation,
 * replace this capture engine with a continuous AudioRecord + MediaCodec + MediaMuxer pipeline.
 */
class RecordingService : Service() {
    companion object {
        const val ACTION_START = "ambient_recorder.START"
        const val ACTION_STOP = "ambient_recorder.STOP"
        const val CHANNEL_ID = "ambient_recording"
        const val NOTIFICATION_ID = 4401
    }
    private val handler = Handler(Looper.getMainLooper())
    private var recorder: MediaRecorder? = null
    private var segment = 0
    private var endAt = 0L
    private var segmentMs = 10 * 60 * 1000L
    private var stopped = false
    private lateinit var outputDir: File
    private val rotate = object : Runnable {
        override fun run() {
            if (stopped) return
            if (System.currentTimeMillis() >= endAt) { stopSession(); return }
            stopSegment()
            startSegment()
            handler.postDelayed(this, segmentMs)
        }
    }

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
        outputDir = File(filesDir, "recordings").apply { mkdirs() }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> stopSession()
            ACTION_START -> {
                val hours = intent.getIntExtra("durationHours", 8).coerceIn(1, 10)
                val minutes = intent.getIntExtra("segmentMinutes", 10).coerceIn(1, 10)
                segmentMs = minutes * 60 * 1000L
                endAt = System.currentTimeMillis() + hours * 60 * 60 * 1000L
                stopped = false
                startForeground(NOTIFICATION_ID, notification("Recording in progress"))
                startSegment()
                handler.removeCallbacks(rotate)
                handler.postDelayed(rotate, segmentMs)
            }
        }
        return START_NOT_STICKY
    }

    private fun startSegment() {
        if (stopped) return
        try {
            segment++
            val stamp = SimpleDateFormat("yyyyMMdd_HHmmss", Locale.US).format(Date())
            val file = File(outputDir, "Recording_${stamp}_${segment.toString().padStart(3,'0')}.m4a")
            val r = createRecorder()
            recorder = r
            r.setAudioSource(MediaRecorder.AudioSource.MIC)
            r.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
            r.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
            r.setAudioEncodingBitRate(64000)
            r.setAudioSamplingRate(44100)
            r.setAudioChannels(1)
            r.setOutputFile(file.absolutePath)
            r.prepare()
            r.start()
            updateNotification("Recording segment $segment")
        } catch (e: Exception) {
            stopSegment()
            updateNotification("Recording interrupted — check microphone permission")
        }
    }

    private fun createRecorder(): MediaRecorder {
        return if (Build.VERSION.SDK_INT >= 31) {
            MediaRecorder(this)
        } else {
            @Suppress("DEPRECATION")
            MediaRecorder()
        }
    }

    private fun stopSegment() {
        val r = recorder ?: return
        try { r.stop() } catch (_: Exception) {}
        try { r.reset(); r.release() } catch (_: Exception) {}
        recorder = null
    }

    private fun stopSession() {
        if (stopped) return
        stopped = true
        handler.removeCallbacks(rotate)
        stopSegment()
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    private fun notification(text: String): Notification {
        val stopIntent = Intent(this, RecordingService::class.java).apply { action = ACTION_STOP }
        val pending = PendingIntent.getService(this, 10, stopIntent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("Ambient Recorder").setContentText(text)
            .setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setOngoing(true).setCategory(NotificationCompat.CATEGORY_SERVICE)
            .addAction(android.R.drawable.ic_media_pause, "Stop", pending).build()
    }
    private fun updateNotification(text: String) {
        (getSystemService(NOTIFICATION_SERVICE) as NotificationManager).notify(NOTIFICATION_ID, notification(text))
    }
    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= 26) {
            val channel = NotificationChannel(CHANNEL_ID, "Recording", NotificationManager.IMPORTANCE_LOW)
            (getSystemService(NOTIFICATION_SERVICE) as NotificationManager).createNotificationChannel(channel)
        }
    }
    override fun onBind(intent: Intent?): IBinder? = null
    override fun onDestroy() { stopped = true; handler.removeCallbacks(rotate); stopSegment(); super.onDestroy() }
}
