package ru.pohib.playlistplayer

import android.app.Application
import com.vk.id.VKID

class PlaylistPlayerApplication : Application() {
    var vkIdReady: Boolean = false
        private set

    override fun onCreate() {
        super.onCreate()
        vkIdReady = runCatching {
            VKID.init(this)
            true
        }.getOrDefault(false)
    }
}
