package com.quranapp.quran_app

import android.app.Activity
import android.content.Intent
import android.os.Bundle

/**
 * Opened by the voice button of a headset. Shows nothing itself: brings the
 * app's one screen to the front, marked as a voice command.
 */
class VoiceCommandActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        startActivity(
            Intent(this, MainActivity::class.java)
                .setAction(Intent.ACTION_MAIN)
                .addCategory(Intent.CATEGORY_LAUNCHER)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                .putExtra(MainActivity.EXTRA_VOICE, true)
        )
        finish()
    }
}
