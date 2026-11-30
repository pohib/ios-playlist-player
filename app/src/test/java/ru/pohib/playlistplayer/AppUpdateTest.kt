package ru.pohib.playlistplayer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class AppUpdateTest {
    @Test
    fun releaseVersionMustBeGreaterThanInstalledVersion() {
        assertTrue(isReleaseVersionNewer(42L, 41L))
        assertFalse(isReleaseVersionNewer(41L, 41L))
        assertFalse(isReleaseVersionNewer(40L, 41L))
    }

    @Test
    fun removesUpdateApkWhenItsVersionIsAlreadyInstalled() {
        assertTrue(shouldDeleteInstalledUpdateApk(apkVersionCode = 42L, installedVersionCode = 42L))
        assertTrue(shouldDeleteInstalledUpdateApk(apkVersionCode = 41L, installedVersionCode = 42L))
    }

    @Test
    fun keepsUpdateApkWhenItIsNewerThanInstalledVersion() {
        assertFalse(shouldDeleteInstalledUpdateApk(apkVersionCode = 43L, installedVersionCode = 42L))
    }

    @Test
    fun sha256MatchesKnownDigest() {
        val file = File.createTempFile("playlist-update", ".apk")
        try {
            file.writeText("abc")
            assertEquals(
                "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
                sha256(file)
            )
        } finally {
            file.delete()
        }
    }
}
