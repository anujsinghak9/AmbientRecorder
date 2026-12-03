package com.example.ambient_recorder

import android.content.Intent
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channel = "ambient_recorder/recording"
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channel).setMethodCallHandler { call, result ->
            when (call.method) {
                "startRecording" -> {
                    val hours = call.argument<Int>("durationHours") ?: 8
                    val minutes = call.argument<Int>("segmentMinutes") ?: 10
                    if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) != android.content.pm.PackageManager.PERMISSION_GRANTED) {
                        requestPermissions(arrayOf(android.Manifest.permission.POST_NOTIFICATIONS), 701)
                    }
                    if (checkSelfPermission(android.Manifest.permission.RECORD_AUDIO) != android.content.pm.PackageManager.PERMISSION_GRANTED) {
                        requestPermissions(arrayOf(android.Manifest.permission.RECORD_AUDIO), 702)
                        result.error("PERMISSION", "Grant microphone permission, then press Start again.", null)
                        return@setMethodCallHandler
                    }
                    val intent = Intent(this, RecordingService::class.java).apply {
                        action = RecordingService.ACTION_START
                        putExtra("durationHours", hours.coerceIn(1, 10))
                        putExtra("segmentMinutes", minutes.coerceIn(1, 10))
                    }
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) startForegroundService(intent) else startService(intent)
                    result.success(true)
                }
                "stopRecording" -> {
                    startService(Intent(this, RecordingService::class.java).apply { action = RecordingService.ACTION_STOP })
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }
}
