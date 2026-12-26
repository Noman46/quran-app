package com.quranapp.quran_app

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Tells the Dart side when the voice button of a headset opened the app
 * (see VoiceCommandActivity), and asks for the Bluetooth permission that
 * listening through a headset's microphone needs.
 */
class MainActivity : AudioServiceActivity() {
    private var channel: MethodChannel? = null
    private var voicePending = false
    private var bluetoothAnswer: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "quran_app/voice").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "takeVoiceCommand" -> {
                        result.success(voicePending)
                        voicePending = false
                    }
                    "askBluetooth" -> askBluetooth(result)
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val fromHistory = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (savedInstanceState == null && !fromHistory) onVoiceIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        onVoiceIntent(intent)
    }

    override fun onStop() {
        super.onStop()
        showOverLock(false)
    }

    private fun onVoiceIntent(intent: Intent) {
        if (!intent.getBooleanExtra(EXTRA_VOICE, false)) return
        voicePending = true
        showOverLock(true)
        channel?.invokeMethod("voiceCommand", null)
    }

    /** Lets a voice command work without unlocking the phone. */
    private fun showOverLock(on: Boolean) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O_MR1) return
        setShowWhenLocked(on)
        setTurnScreenOn(on)
    }

    private fun askBluetooth(result: MethodChannel.Result) {
        val granted = Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
            checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED
        if (granted || bluetoothAnswer != null) {
            result.success(granted)
            return
        }
        bluetoothAnswer = result
        requestPermissions(arrayOf(Manifest.permission.BLUETOOTH_CONNECT), BLUETOOTH_REQUEST)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        if (requestCode == BLUETOOTH_REQUEST) {
            bluetoothAnswer?.success(grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            bluetoothAnswer = null
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    companion object {
        const val EXTRA_VOICE = "voice_command"
        private const val BLUETOOTH_REQUEST = 7301
    }
}
