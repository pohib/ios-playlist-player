# Changelog

## 1.3.1

### Исправлено
- clear installer error when installation method changes

## 1.3.0

### Добавлено
- Add Apple Music metadata import service
- Add Apple Music source metadata to library models
- Add Apple Music import entry points and library picker
- Add MusicKit app entitlement
- Add Apple Music import test checklist
- Add import for all songs in Apple Music library
- Add Apple Music library songs import and playlist deduplication
- Add one-tap import of Apple Music library songs
- Add Apple Music full-library import test
- Add Apple Music setup and usage instructions
- Add MusicKit playback song resolution
- Add Spotify metadata track model
- Add Spotify account export parser
- Add Spotify JSON export import UI
- Add Spotify OAuth PKCE and account API
- Add Spotify sign-in and account playlist importer
- Add selectable iOS accent color palettes
- Add iOS accent color setting and default reset
- Add persisted pin and order metadata to playlists
- Add playlist pin and reorder actions on iOS
- Add playlist management screen to iOS library
- Add track management actions to iOS full player
- Add full track actions to iOS full player menu
- Add compact custom top search bars on iOS
- Add icon to remove-missing playlist option
- Add GitHub release update checker and IPA download
- Add app update controls to iOS settings
- Add multiple iOS update installation providers
- Add shuffle all library playback
- Add ordered playback for the full music library
- Add iOS release changelog for 1.2.0

### Исправлено
- Fix Apple Music library song mapping after URL fallback
- Fix Spotify identifiers on track and playlist models
- Fix playlist download button text sizing and layout
- Fix cover animation accessibility interpolation
- Fix seamless animated cover light sweep
- Fix local image cache initialization
- Fix equalizer preset build and surface save action
- Fix custom equalizer preset initializer
- Fix release build number parsing
- Fix AltStore source metadata generation
- Fix release asset list YAML syntax
- Fix iOS update version comparison
- target Android Gradle branch
- allow Gradle wrapper jar
- correct release workflow expressions

### Изменено
- Make iOS status notices more opaque and legible
- Include liked tracks in automatic Yandex playlist discovery
- Integrate Apple Music imports into iOS library
- Configure MusicKit permission and entitlement
- Handle optional MusicKit pagination results
- Document Apple Music import support and setup
- Distinguish imported Apple Music tracks in playlist rows
- Remove unsupported MusicKit entitlement setting
- Remove invalid manually declared MusicKit entitlement
- Correct MusicKit setup documentation
- Place Apple Music checks after existing iOS test cases
- Document full Apple Music library song import
- Clarify bundle identifier setup for MusicKit builds
- Order MusicKit bundle ID setup before project generation
- Preserve original URL for imported Apple Music songs
- Keep Apple Music library song import available without playlists
- Preserve local track edits when refreshing Apple Music library
- Open Apple Music originals instead of offering cross-service audio links
- Keep Apple Music metadata separate from external audio sources
- Exclude Apple Music metadata from local-file matching
- Mark Apple Music catalog tracks as playable
- Play Apple Music tracks through ApplicationMusicPlayer
- Store Spotify playlist identifiers
- Import Spotify playlist metadata exports
- Restrict Spotify matching to user-owned local audio
- Document Apple Music playback and Spotify export import
- Disambiguate MusicKit playback status type
- Handle Spotify export playlists as snapshot imports
- Explain Spotify export import and offline limitations
- Keep Spotify tracks limited to local-file matching
- Allow removing locally matched Spotify audio copies
- Label Spotify export playlists consistently
- Replace Spotify JSON import with authenticated account imports
- Register Spotify OAuth callback URL scheme
- Remove file-based Spotify export importer
- Document Spotify OAuth account import
- Use current Spotify playlist items API and safe PKCE helpers
- Preserve Spotify local bindings safely on duplicate tracks
- Update Spotify source model description for OAuth
- Simplify playlist import menu type checking
- Replace Spotify JSON instructions with OAuth setup
- Restore visible labels in playlist download button
- Keep playlist download button icon white
- Format playlist update date in Russian
- Import VK playlists without access keys
- Resolve VK playlist access key before fallback import
- Recognize shared VK playlist links with access keys
- Guide users to copy importable VK playlist links
- Keep VK import available with unsupported-link warning
- Keep VK link warning non-blocking
- Make VK link warning parsing safe while pasting
- Update VK import guide playlist link format
- Parse VK music playlist share links
- Remove comments from Swift source
- Remove comments from Swift source
- Remove comments from Swift source
- Remove comments from Swift source
- Remove comments from Swift source
- Remove comments from Swift source
- Remove comments from Swift source
- Remove comments from Swift source
- Remove comments from Swift source
- Remove comments from Swift source
- Remove comments from Swift source
- Remove comments from Swift source
- Remove comments from Swift source
- Restore Swift strings before comment cleanup
- Restore Swift strings before comment cleanup
- Restore Swift strings before comment cleanup
- Restore Swift strings before comment cleanup
- Restore Swift strings before comment cleanup
- Restore Swift strings before comment cleanup
- Restore Swift strings before comment cleanup
- Restore Swift strings before comment cleanup
- Restore Swift strings before comment cleanup
- Restore Swift strings before comment cleanup
- Restore Swift strings before comment cleanup
- Restore Swift strings before comment cleanup
- Remove Swift source comments safely
- Remove Swift source comments safely
- Remove Swift source comments safely
- Remove Swift source comments safely
- Remove Swift source comments safely
- Remove Swift source comments safely
- Remove Swift source comments safely
- Remove Swift source comments safely
- Remove Swift source comments safely
- Remove Swift source comments safely
- Remove Swift source comments safely
- Restore Apple Music source strings
- Restore Swift source before comment cleanup
- Restore Swift source before comment cleanup
- Restore Swift source before comment cleanup
- Restore Swift source before comment cleanup
- Restore Swift source before comment cleanup
- Restore Swift source before comment cleanup
- Restore Swift source before comment cleanup
- Restore Swift source before comment cleanup
- Restore Swift source before comment cleanup
- Restore Swift source before comment cleanup
- Restore Swift source before comment cleanup
- Remove Swift source comments without changing literals
- Remove Swift source comments without changing literals
- Remove Swift source comments without changing literals
- Remove Swift source comments without changing literals
- Remove Swift source comments without changing literals
- Remove Swift source comments without changing literals
- Remove Swift source comments without changing literals
- Remove Swift source comments without changing literals
- Remove Swift source comments without changing literals
- Remove Swift source comments without changing literals
- Remove Swift source comments without changing literals
- Remove Swift source comments without changing literals
- Synchronize lock screen playback state and progress
- Persist pinned playlist ordering on iOS
- Support drag reordering of playlists on iOS
- Keep manual playlist ordering within pinned groups
- Simplify SwiftUI playlist editor row compilation
- Make cover animation visibly rotate while music plays
- Use animated artwork in mini and full player
- Make iOS cover animation continuous and visible
- Style iOS playlist editor rows with accent gradients
- Replace spinning iOS cover with ambient light animation
- Enable direct playlist reordering on iOS home screen
- Make playlist search scroll with iOS content
- Use speedometer icon for playback speed
- Animate the currently playing playlist track cover
- Make real-time cover animation more visible
- Remove playlist card drag highlight state
- Reset playlist card state after cancelled drag
- Split iOS views into focused source files
- Separate service screens from player views
- Remove unused iOS UI components
- Document split iOS view modules
- Split playlist management and full player views
- Update iOS source layout documentation
- Remove obsolete combined player views file
- Clarify iOS presentation module boundaries
- Remove unused Yandex track filter
- Expose shared spectrum background to full player
- Soften animated track cover overlay
- Smooth full player cover motion
- Reuse stream spectrum audio buffer
- Reduce spectrum analysis overhead
- Load local cover images off the main thread
- Load player artwork asynchronously
- Bound local artwork cache memory
- Keep reusable spectrum buffer capacity valid
- Save complete equalizer presets
- Move Apple Music library import into Apple Music screen
- Give offline download action a distinct visual style
- Style mini player with layered accent gradient background
- Match offline download button to the app theme
- Set default iOS build number
- Publish iOS build number in GitHub release
- Document GitHub-based iOS updates
- Format release build metadata correctly
- Set iOS marketing version for update catalogs
- Publish AltStore and SideStore update source
- Document supported iOS installation providers
- Set iOS marketing version for update catalog
- Declare app permissions in AltStore source
- Use current AltStore Classic source URL scheme
- Match AltStore privacy metadata to app Info.plist
- Show structured iOS release changes
- Bump iOS marketing version to 1.1.0
- Publish iOS 1.1.0 release notes and version metadata
- Clean release metadata from visible change log
- Serialize iOS release builds
- Hide Yandex sign-in when account is connected
- Set explicit iOS app version metadata for 1.2.0
- Release iOS 1.2.0 with verified version metadata and changelog
- Separate update installation controls from release notes
- Move library playback actions into home overflow menu
- Bump iOS app version to 1.2.1
- Publish iOS 1.2.1 with updated release notes
- Document iOS 1.2.1 interface changes
- Use playback icon for playlist playback menu
- Bump iOS app version to 1.2.2
- Publish iOS 1.2.2 with playback icon changelog
- Document iOS 1.2.2 playback menu icon
- Bump actions/checkout from 4 to 7 (#2)
- Make Spotify sign-in button explain missing Client ID
- Document Spotify Client ID sign-in guidance
- Use regular trash icon for missing-track cleanup
- Document missing-track cleanup icon change
- Bump iOS version to 1.2.3
- Release iOS version 1.2.3 changelog
- Show errors when adding update source
- Bump iOS version to 1.2.4 and whitelist installer schemes
- Document iOS update source error handling in 1.2.4
- Publish iOS 1.2.4 with matching release metadata

## 1.2.4

### Исправлено
- При нажатии «Добавить источник в AltStore / SideStore» теперь проверяется наличие приложения-установщика.
- Если установщик не установлен или не смог открыть ссылку добавления источника, в блоке обновления отображается понятная ошибка.

## 1.2.3

### Изменено
- Для функции удаления пропавших при обновлении треков используется обычный значок корзины вместо зачёркнутой корзины.
- Кнопка входа через Spotify остаётся активной без Client ID и показывает предупреждение с просьбой сначала заполнить поле.

## 1.2.2

### Изменено
- Значок меню с функциями воспроизведения всех плейлистов на главном экране заменён на Play (`play.circle.fill`), чтобы назначение кнопки было очевиднее.

## 1.2.1

### Изменено
- Кнопка скачивания IPA и сообщение об установленной последней версии вынесены в отдельный подблок «Установка обновления», отдельно от сводки изменений.
- Команды воспроизведения всех плейлистов по порядку и вперемешку перенесены в отдельное меню «Ещё» на главном экране — рядом с редактированием и добавлением.

## 1.2.0

### Добавлено
- В меню добавления доступно воспроизведение всей медиатеки по порядку.
- Перемешивание всей медиатеки сохранено отдельной командой.

### Изменено
- Версия приложения и номер сборки явно записываются в Info.plist.
- CI проверяет версию и номер сборки готового .app перед упаковкой IPA.
- В разделе обновлений отображаются установленная и доступная версии вместе с номерами сборок и списком изменений.

### Исправлено
- Исправлена проблема, из-за которой установленная сборка могла определяться как версия 1.0.

## 1.1.0

### Добавлено
- Случайное воспроизведение всей доступной музыки из меню добавления на главном экране.

### Изменено
- Сравнение обновлений учитывает версию приложения и номер сборки отдельно.
- В настройках отображаются установленная и последняя версии, а также список изменений релиза.

### Исправлено
- Убрано ложное предложение обновиться, когда установленная версия уже актуальна.
