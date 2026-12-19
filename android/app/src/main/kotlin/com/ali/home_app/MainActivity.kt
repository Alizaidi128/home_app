package com.ali.home_app

import android.media.AudioAttributes
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // A short tap on the phone's vibration motor. Flutter's own
        // HapticFeedback obeys the system "touch feedback" setting, which many
        // phones ship switched off; the app has its own switch in More, so it
        // talks to the vibrator directly.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "home/haptics")
            .setMethodCallHandler { call, result ->
                if (call.method == "tick") {
                    tick()
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
    }

    @Suppress("DEPRECATION")
    private fun tick() {
        val vibrator: Vibrator = if (Build.VERSION.SDK_INT >= 31) {
            (getSystemService(VIBRATOR_MANAGER_SERVICE) as VibratorManager).defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(VIBRATOR_SERVICE) as Vibrator
        }
        if (!vibrator.hasVibrator()) return
        // Android files every short buzz under "touch" feedback and drops it when
        // the phone-wide touch-vibration setting is off (seen in
        // dumpsys vibrator_manager). Ali wants this app to buzz anyway, with its
        // own switch in More, so the buzz is labelled as media haptics, which
        // has its own setting.
        if (Build.VERSION.SDK_INT >= 26) {
            val attrs = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_MEDIA)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            vibrator.vibrate(
                VibrationEffect.createOneShot(22, VibrationEffect.DEFAULT_AMPLITUDE),
                attrs,
            )
        } else {
            vibrator.vibrate(22)
        }
    }
}
