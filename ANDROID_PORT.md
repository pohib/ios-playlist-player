# Android port — feature parity tracker

This branch is the native Android implementation of the iOS Playlist Player. The iOS app remains the behavioral reference; no iOS source files are modified on this branch.

## Reference capabilities to port

The reference README and Swift sources describe these capabilities. Each item must be implemented and verified before parity is claimed.

- [x] Persistent library and playlists; singles bucket for imported loose tracks; favorites bucket and favorite toggles.
- [x] Public VK playlist metadata import, VK track links, playlist refresh/order reconciliation and optional removal of missing tracks; fresh MP3/HLS stream URL resolution is connected to Media3. Real account/device stream availability remains to be verified.
- [x] Yandex public playlist import by link, refresh with manual-order preservation and an optional remove-missing switch; Yandex ID Device Flow, encrypted token storage via Android Keystore, account playlist import, individual track-link import and authenticated MP3 stream resolution/playback. [ ] VK/Yandex remote playback validation on a physical device.
- [x] Local audio import using Storage Access Framework; folder-tree import preserving folder-to-playlist structure and metadata/artwork.
- [x] Playlist management: create, rename, delete; track delete/favorites; metadata editing; search and sorting; persistent manual reorder; multi-select, duplicate, copy and move.
- [ ] Media playback for local/VK/Yandex sources, background playback, notification and lock-screen controls, audio focus, headset controls. Local-file playback and Media3 session connection are implemented; VK/Yandex URL resolution is implemented; stream availability and device-level playback validation remain.
- [x] Queue listing, direct selection, item removal, previous/next, shuffle, repeat-all, seek, play-next and manual queue reorder. [x] Volume and playback speed presets (0.75×, 1×, 1.25×, 1.5×, 2×).
- [x] Mini-player and full-screen player with live progress/seek. [x] Sleep timer with 15/30/45/60-minute choices, end-of-track mode and cancellation.
- [~] Per-track offline MP3 downloads for VK/Yandex, progress feedback, local playback fallback and deletion; sequential playlist-wide batch download and cleanup of offline files when deleting a playlist are implemented. Visible cancellation, offline-storage usage display and clearing all offline copies are implemented.
- [x] Five-band equalizer with iOS-matched preset curves, custom presets and persisted settings (Android audio-session effect; exact effect support depends on device firmware).
- [x] 40-band FFT spectrogram for the active Media3 audio session with 72-frame history; enabled on demand after Android audio-analysis permission (device/stream support may vary).
- [~] Persisted app preferences: haptic feedback and keep-screen-awake while playing are implemented; animated cover behavior and broader theme controls remain.
- [x] Share/export playlist track lists through Android's native share sheet. [ ] Broader error/progress feedback polish.
- [ ] **Apple Music import (required parity item):** import individual songs and public catalog playlists from Apple Music URLs; browse/select multiple playlists from the user's Apple Music library and import the full library song collection as a separate playlist; preserve source IDs, canonical Apple Music links, artwork, metadata and source order; support pagination, duplicate detection and refresh. Treat imported Apple Music entries as metadata references only: do not extract, download, re-host or convert protected Apple Music audio. Android implementation should evaluate Apple's official MusicKit for Android SDK first (including its supported account authorization and playback components). If direct Apple Music REST API calls are needed for metadata, obtain developer tokens through a trusted token provider and never embed the signing private key in the APK. Playback must use Apple's supported Android SDK path; do not extract protected streams.

## Android architecture

- Kotlin + Jetpack Compose UI.
- Room for the local library and playlist metadata.
- Media3 ExoPlayer + MediaSessionService for playback and background controls.
- Storage Access Framework for user-selected audio files and folders.
- Retrofit/OkHttp for VK and Yandex HTTP APIs.
- DataStore for user preferences and credentials; sensitive tokens must use Android Keystore-backed encryption.
- Coroutines/Flow for asynchronous work and observable state.

## Current implementation status

Implemented: Kotlin/Compose application shell; Room persistence for playlists and tracks; local audio file import and recursive folder import through the Storage Access Framework; metadata and embedded-cover extraction; playlist list/detail screens; playlist creation/rename/deletion; track deletion; favorites bucket with per-track toggles; local playlist playback through a connected Media3 MediaController/MediaSessionService; mini-player and full-screen player, live playback position and seeking, queue listing/selection/removal, previous/next navigation, shuffle and repeat-all controls, current-track metadata display, editing track title/artist, filtering playlist tracks by title or artist, sorting tracks by added order/title/artist/duration, multi-select copy/move and duplicate within/across playlists, persistent manual track reordering, play-next insertion, queue reordering, volume adjustment, playback speed presets, sleep timer with timed and end-of-track modes, persisted haptics and keep-screen-awake preferences, native playlist track-list sharing; public Yandex playlist import by link, playlist refresh, optional removal of tracks missing from the source, Yandex ID login, encrypted token storage, account playlist import, individual track import and authenticated MP3 stream resolution/playback; public VK playlist and individual track metadata import plus fresh audio stream URL resolution for Media3 playback; per-track VK/Yandex offline MP3 download, progress feedback, audio-file validation and offline-copy deletion; sequential playlist-wide batch download with per-track progress, cancellation, offline-storage usage and cleanup controls, and offline-file cleanup when deleting a playlist.

Still incomplete: VK audio stream resolution/playback (anonymous access may be restricted by VK); Apple Music catalog and personal-library import (planned parity item above); remaining settings parity, richer export formats, and end-to-end testing on physical Android devices. The Android branch is not yet feature-equivalent to iOS.


## Build distribution

Successful pushes to `android-port` build a debug APK and publish/replace the `android-latest` prerelease asset in GitHub Releases. The iOS workflow on `main` similarly publishes the unsigned IPA as `ios-latest`. The iOS IPA is unsigned and therefore is not directly installable without signing/provisioning.
