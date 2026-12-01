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
        val context = RuntimeEnvironment.getApplication()
        val updatesDirectory = File(context.filesDir, "updates").apply { mkdirs() }
        val apk = File(updatesDirectory, "installer-intent-test.apk").apply { writeText("apk") }
        try {
            val intent = createUpdateInstallIntent(context, apk)

            assertEquals(android.content.Intent.ACTION_INSTALL_PACKAGE, intent.action)
            assertEquals("application/vnd.android.package-archive", intent.type)
            assertTrue(intent.flags and android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION != 0)
            assertTrue(intent.flags and android.content.Intent.FLAG_ACTIVITY_NEW_TASK != 0)
            assertEquals(intent.data, intent.clipData?.getItemAt(0)?.uri)
        } finally {
            apk.delete()
        }
    }

}
