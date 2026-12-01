package ru.pohib.playlistplayer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import java.io.File

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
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
    @Test
    fun installerIntentUsesPackageInstallActionAndExplicitUriGrant() {
        val uri = android.net.Uri.parse("content://ru.pohib.playlistplayer.fileprovider/app_updates/update.apk")
        val intent = createUpdateInstallIntent(uri)

        assertEquals(android.content.Intent.ACTION_INSTALL_PACKAGE, intent.action)
        assertEquals("application/vnd.android.package-archive", intent.type)
        assertEquals(uri, intent.data)
        assertTrue(intent.flags and android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION != 0)
        assertFalse(intent.flags and android.content.Intent.FLAG_ACTIVITY_NEW_TASK != 0)
        assertEquals(uri, intent.clipData?.getItemAt(0)?.uri)
        assertTrue(intent.getBooleanExtra(android.content.Intent.EXTRA_RETURN_RESULT, false))
    }
}
