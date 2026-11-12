package com.example.vidric

import android.content.Context
import android.net.wifi.WifiManager
import android.os.Build
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.example.vidric/latency"
    private val hapticChannelName = "com.example.vidric/haptic"
    private var wifiLock: WifiManager.WifiLock? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var vibrator: Vibrator? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "acquireLowLatency" -> {
                    try {
                        acquireLocks()
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("LOCK_ERROR", e.message, null)
                    }
                }
                "releaseLowLatency" -> {
                    try {
                        releaseLocks()
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("LOCK_ERROR", e.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, hapticChannelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "triggerHaptic" -> {
                    val lowMotor = call.argument<Int>("lowMotor") ?: 0
                    val highMotor = call.argument<Int>("highMotor") ?: 0
                    val durationMs = call.argument<Int>("durationMs") ?: 100
                    val effectType = call.argument<Int>("effectType") ?: 0
                    triggerHaptic(lowMotor, highMotor, durationMs, effectType)
                    result.success(true)
                }
                "stopHaptic" -> {
                    stopHaptic()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun getVibratorService(): Vibrator? {
        if (vibrator == null) {
            vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val vm = applicationContext.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
                vm?.defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                applicationContext.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
            }
        }
        return vibrator
    }

    private fun triggerHaptic(lowMotor: Int, highMotor: Int, durationMs: Int, effectType: Int) {
        val vib = getVibratorService() ?: return
        if (!vib.hasVibrator()) return

        if (effectType == 0 || (lowMotor == 0 && highMotor == 0)) {
            try {
                vib.cancel()
            } catch (_: Exception) {}
            return
        }

        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val audioAttributes = android.media.AudioAttributes.Builder()
                    .setContentType(android.media.AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .setUsage(android.media.AudioAttributes.USAGE_GAME)
                    .build()

                val hasAmp = vib.hasAmplitudeControl()

                when (effectType) {
                    1 -> {
                        // Kerb Rumble (pulsed waveform)
                        if (hasAmp) {
                            val amp = highMotor.coerceIn(1, 255)
                            val timings = longArrayOf(0, 20, 20, 20, 20, 20)
                            val amps = intArrayOf(0, amp, 0, amp, 0, amp)
                            val effect = VibrationEffect.createWaveform(timings, amps, -1)
                            vib.vibrate(effect, audioAttributes)
                        } else {
                            val timings = longArrayOf(0, 25, 25, 25, 25, 25)
                            val effect = VibrationEffect.createWaveform(timings, -1)
                            vib.vibrate(effect, audioAttributes)
                        }
                    }
                    2 -> {
                        // Collision (sharp heavy impact)
                        val dur = durationMs.toLong().coerceIn(30L, 500L)
                        val amp = if (hasAmp) maxOf(lowMotor, highMotor).coerceIn(1, 255) else VibrationEffect.DEFAULT_AMPLITUDE
                        val effect = VibrationEffect.createOneShot(dur, amp)
                        vib.vibrate(effect, audioAttributes)
                    }
                    else -> {
                        // Road surface / Engine / Continuous
                        val dur = durationMs.toLong().coerceIn(20L, 300L)
                        val amp = if (hasAmp) maxOf(lowMotor, highMotor).coerceIn(1, 255) else VibrationEffect.DEFAULT_AMPLITUDE
                        val effect = VibrationEffect.createOneShot(dur, amp)
                        vib.vibrate(effect, audioAttributes)
                    }
                }
            } else {
                @Suppress("DEPRECATION")
                vib.vibrate(durationMs.toLong().coerceIn(20L, 500L))
            }
        } catch (e: Exception) {
            try {
                @Suppress("DEPRECATION")
                vib.vibrate(durationMs.toLong().coerceIn(20L, 300L))
            } catch (_: Exception) {}
        }
    }

    private fun stopHaptic() {
        try {
            getVibratorService()?.cancel()
        } catch (_: Exception) {}
    }

    private fun acquireLocks() {
        if (wifiLock == null) {
            val wifiManager = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
            wifiLock = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                wifiManager.createWifiLock(WifiManager.WIFI_MODE_FULL_LOW_LATENCY, "ViDric:WifiLowLatencyLock")
            } else {
                @Suppress("DEPRECATION")
                wifiManager.createWifiLock(WifiManager.WIFI_MODE_FULL_HIGH_PERF, "ViDric:WifiHighPerfLock")
            }
            wifiLock?.setReferenceCounted(false)
        }
        if (wifiLock?.isHeld == false) {
            wifiLock?.acquire()
        }

        if (wakeLock == null) {
            val powerManager = applicationContext.getSystemService(Context.POWER_SERVICE) as PowerManager
            wakeLock = powerManager.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "ViDric:WakeLock")
            wakeLock?.setReferenceCounted(false)
        }
        if (wakeLock?.isHeld == false) {
            wakeLock?.acquire(60 * 60 * 1000L)
        }
    }

    private fun releaseLocks() {
        try {
            if (wifiLock?.isHeld == true) {
                wifiLock?.release()
            }
        } catch (_: Exception) {}

        try {
            if (wakeLock?.isHeld == true) {
                wakeLock?.release()
            }
        } catch (_: Exception) {}
    }

    override fun onDestroy() {
        releaseLocks()
        stopHaptic()
        super.onDestroy()
    }
}
