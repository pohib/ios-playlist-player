package ru.pohib.playlistplayer.playback

import android.content.Context
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.audio.AudioSink
import androidx.media3.exoplayer.audio.DefaultAudioSink
import androidx.media3.exoplayer.analytics.AnalyticsListener
import androidx.media3.session.MediaSession
import androidx.media3.session.MediaSessionService

@UnstableApi
class ParametricEqRenderersFactory(context: Context) : DefaultRenderersFactory(context) {
    override fun buildAudioSink(
        context: Context,
        enableFloatOutput: Boolean,
        enableAudioOutputPlaybackParams: Boolean
    ): AudioSink {
        val processor: AudioProcessor = ParametricEqualizerAudioProcessor()
        return DefaultAudioSink.Builder(context)
            .setEnableFloatOutput(false)
            .setEnableAudioTrackPlaybackParams(enableAudioOutputPlaybackParams)
            .setAudioProcessors(arrayOf(processor))
            .build()
    }
}

@UnstableApi
class PlaybackService : MediaSessionService() {
    companion object {
        @Volatile var currentAudioSessionId: Int = 0
            private set
    }

    private var mediaSession: MediaSession? = null

    internal val hasActiveMediaSession: Boolean
        get() = mediaSession != null

    internal val activePlayerForTest: ExoPlayer?
        get() = mediaSession?.player as? ExoPlayer

    override fun onCreate() {
        super.onCreate()
        val player = ExoPlayer.Builder(this, ParametricEqRenderersFactory(this)).build().apply {
            // Let Media3 coordinate audio focus and pause/resume around calls or other
            // apps that request focus. Unplugging headphones must never continue audio
            // unexpectedly through the device speaker.
            setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(C.USAGE_MEDIA)
                    .setContentType(C.AUDIO_CONTENT_TYPE_MUSIC)
                    .build(),
                true
            )
            setHandleAudioBecomingNoisy(true)
        }
        currentAudioSessionId = player.audioSessionId
        player.addAnalyticsListener(object : AnalyticsListener {
            override fun onAudioSessionIdChanged(eventTime: AnalyticsListener.EventTime, audioSessionId: Int) {
                currentAudioSessionId = audioSessionId
            }
        })
        mediaSession = MediaSession.Builder(this, player).build()
    }

    override fun onGetSession(controllerInfo: MediaSession.ControllerInfo): MediaSession? =
        mediaSession

    override fun onDestroy() {
        currentAudioSessionId = 0
        mediaSession?.run {
            player.release()
            release()
        }
        mediaSession = null
        super.onDestroy()
    }
}
