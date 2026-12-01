# Android in-app updates

Android checks the prerelease `android-latest` in GitHub Releases. From **Settings → App updates**, users can check for a newer build, download its APK in the app, see progress, cancel the download, and launch the Android package installer.

Before installation the app checks:
- HTTPS GitHub asset URL and the release-provided SHA-256 digest;
- exact downloaded file size and APK structure;
- application ID and monotonically increasing version code;
- APK signing certificate against the currently installed app.

The APK is handed to Android through `ACTION_INSTALL_PACKAGE` using the Activity Result API; the content URI is granted both as an Intent permission and as `ClipData` for installer compatibility across Android versions and OEM builds. The install Intent deliberately does not set `FLAG_ACTIVITY_NEW_TASK`, because starting the installer in a separate task can break result delivery to the calling Activity. The final installation confirmation is handled by Android; the app requests the install result and reports Android's returned status/message instead of assuming that opening the installer means success. The downloaded APK is retained if installation is canceled or fails, so the user can retry. On Android 8+, the user may first need to allow **Install unknown apps** for Playlist Player. The app opens that system settings page and the user returns to Settings to tap Install. The app never silently bypasses Android's installer.

## Required persistent signing key

**Do not publish release APKs signed with a fresh CI debug key.** GitHub-hosted runners are ephemeral and their debug signing certificate can change between runs; Android will reject an update signed by a different key. The workflow supports a persistent release keystore through GitHub Actions repository secrets.

Generate a keystore locally (keep it private and make a secure backup):

```powershell
keytool -genkeypair -v -keystore playlist-player-release.jks -alias playlist-player -keyalg RSA -keysize 3072 -validity 10000
$env:ANDROID_SIGNING_KEY_BASE64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path .\playlist-player-release.jks)))
```

Add these repository Actions secrets in **Settings → Secrets and variables → Actions**:

| Secret | Value |
|---|---|
| `ANDROID_SIGNING_KEY_BASE64` | Base64 string printed/stored from the command above |
| `ANDROID_KEYSTORE_PASSWORD` | Keystore password |
| `ANDROID_KEY_ALIAS` | `playlist-player` (or the alias selected above) |
| `ANDROID_KEY_PASSWORD` | Key password |

Never commit the keystore, passwords, or Base64 key to the repository. Do not regenerate the key after publishing the first signed release: every future update must use the same signing identity.

The workflow increments `versionCode` using the GitHub Actions run number and writes it into release metadata. With all four secrets configured, it builds and publishes `app-release.apk`; without them it keeps the CI debug build working but emits a warning. A debug-signed APK is not guaranteed to be update-compatible and will be rejected if its certificate differs.

## First signed release transition

Any app already installed from an earlier ephemeral CI debug build may have a different signing certificate. Android intentionally refuses an in-place update across signing identities. Such an installation needs a one-time uninstall/reinstall from the first persistent-key-signed APK; back up any data that is not synced before doing so. Once the stable key is in use, subsequent updates are in-place and preserve the app's private data and Room database.
