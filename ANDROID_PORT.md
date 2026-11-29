# Android port — feature parity tracker

This branch is the native Android implementation of the iOS Playlist Player. The iOS app remains the behavioral reference; no iOS source files are modified on this branch.

## Reference capabilities to port

The reference README and Swift sources describe these capabilities. Each item must be implemented and verified before parity is claimed.

- [x] Persistent library and playlists; singles bucket for imported loose tracks; favorites bucket and favorite toggles.
- [ ] Public VK playlist import, VK track links, playlist refresh/order reconciliation, optional removal of missing tracks.
- [ ] Yandex public playlist import, account playlist import, OAuth Device Flow, track links and account state.
- [x] Local audio import using Storage Access Framework; folder-tree import preserving folder-to-playlist structure and metadata/artwork.
- [x] Basic playlist management: create, rename and delete; track delete and favorite toggles. [ ] Track metadata editing, sorting, drag reorder, duplicate, multi-select, copy/move, search.
- [ ] Media playback for local/VK/Yandex sources, background playback, notification and lock-screen controls, audio focus, headset controls. Local-file playback and Media3 session connection are implemented; service sources and device-level validation remain.
- [ ] Queue, play-next, reorder/remove/jump, previous/next, shuffle, repeat, seek, volume and 0.75×–2× speed. Previous/next, shuffle and repeat-all are now wired to Media3; queue editing and seek/speed controls remain.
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

Implemented: Kotlin/Compose application shell; Room persistence for playlists and tracks; local audio file import and recursive folder import through the Storage Access Framework; metadata and embedded-cover extraction; playlist list/detail screens; playlist creation/rename/deletion; track deletion; favorites bucket with per-track toggles; local playlist playback through a connected Media3 MediaController/MediaSessionService; basic mini-player play/pause, previous/next navigation, shuffle and repeat-all controls; current-track metadata display.

Still incomplete: VK/Yandex service integrations, remote playlist and track import, track metadata editing, sorting/reordering, duplicate/copy/move and search; advanced queue operations (reordering, removal, play-next), full-screen player with seek bar and live playback position, queue view, direct track selection and queue item removal, sleep timer, offline download manager, equalizer, FFT spectrum, full settings, export/share, and end-to-end testing on physical Android devices. The Android branch is not yet feature-equivalent to iOS.
