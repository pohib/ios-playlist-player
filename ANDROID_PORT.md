# Android port — feature parity tracker

This branch is the native Android implementation of the iOS Playlist Player. The iOS app remains the behavioral reference; no iOS source files are modified on this branch.

## Reference capabilities to port

The reference README and Swift sources describe these capabilities. Each item must be implemented and verified before parity is claimed.

- [x] Persistent library and playlists; singles bucket for imported loose tracks. Favorites and custom covers remain pending.
- [ ] Public VK playlist import, VK track links, playlist refresh/order reconciliation, optional removal of missing tracks.
- [ ] Yandex public playlist import, account playlist import, OAuth Device Flow, track links and account state.
- [x] Local audio import using Storage Access Framework; folder-tree import preserving folder-to-playlist structure and metadata/artwork.
- [ ] Track editing, playlist editing, sorting, drag reorder, duplicate, multi-select, copy/move/delete, search and favorites.
- [ ] Media playback for local/VK/Yandex sources, background playback, notification and lock-screen controls, audio focus, headset controls. Local-file playback and Media3 session connection are implemented; service sources and device-level validation remain.
- [ ] Queue, play-next, reorder/remove/jump, previous/next, shuffle, repeat, seek, volume and 0.75×–2× speed. Current implementation starts a playlist from a selected local track; advanced queue controls remain.
- [ ] Mini-player and full player; sleep timer including end-of-track mode.
- [ ] Offline downloads, per-playlist storage, download state and deletion.
- [ ] Five-band equalizer and user presets.
- [ ] FFT spectrum visualizer and per-surface visibility settings.
- [ ] Theme, haptics, cover animation, keep-screen-awake and other persisted preferences.
- [ ] Export/share playlist track lists and robust error/progress feedback.

## Android architecture

- Kotlin + Jetpack Compose UI.
- Room for the local library and playlist metadata.
- Media3 ExoPlayer + MediaSessionService for playback and background controls.
- Storage Access Framework for user-selected audio files and folders.
- Retrofit/OkHttp for VK and Yandex HTTP APIs.
- DataStore for user preferences and credentials; sensitive tokens must use Android Keystore-backed encryption.
- Coroutines/Flow for asynchronous work and observable state.

## Current implementation status

Initial project scaffold only: Gradle/Compose app, Room entities/DAO/database, and a Media3 media-session service are in place. UI is a temporary scaffold; import buttons and player controls are not yet wired. No service API parity is claimed yet.
