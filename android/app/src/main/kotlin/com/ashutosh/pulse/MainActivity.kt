package com.ashutosh.pulse

import android.content.Context
import android.media.AudioManager
import android.os.Build
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    companion object {
        private const val AUDIO_FOCUS_CHANNEL = "com.ashutosh.pulse/audio_focus"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, AUDIO_FOCUS_CHANNEL)
            .setMethodCallHandler { call, result ->
                if (call.method == "isExternalRecordingActive") {
                    result.success(isExternalRecordingActive())
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun isExternalRecordingActive(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) {
            return false
        }
        val audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return false
        // Keep pausing for phone or VoIP calls
        if (audioManager.mode != AudioManager.MODE_NORMAL) {
            return false
        }
        return audioManager.activeRecordingConfigurations.isNotEmpty()
    }
}
