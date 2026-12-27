package com.gautamkunal.twentynine

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // The volume keys change game sound even while it is silent.
        volumeControlStream = AudioManager.STREAM_MUSIC
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "twentynine/audio")
            .setMethodCallHandler { call, result ->
                if (call.method == "otherMusicPlaying") {
                    result.success(otherMusicPlaying())
                } else {
                    result.notImplemented()
                }
            }
    }

    /** Whether a music or podcast app is playing. The game's own sounds are not media. */
    private fun otherMusicPlaying(): Boolean {
        val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return audio.isMusicActive
        return audio.activePlaybackConfigurations.any {
            it.audioAttributes.usage == AudioAttributes.USAGE_MEDIA
        }
    }
}
