import Foundation

enum TrackSource: String, Codable {
    case vk
    case local
    /// Трек Яндекс Музыки: поток разрешается через API, также можно привязать VK/локальный файл
    case yandex
    /// Метаданные каталога Apple Music; аудиопоток не извлекается.
    case appleMusic
    /// Метаданные плейлистов из пользовательского Spotify data export; аудио не извлекается.
    case spotify
}

struct Track: Identifiable, Codable {
    var id = UUID()
    var source: TrackSource
    var artist: String
    var title: String
    var duration: Int
    var coverURL: String?
    /// Полный audio_id VK (с access key, если есть), например "-123_456_abcdef"
    var vkAudioId: String?
    /// Файл на устройстве: локальный трек или скачанный трек VK (только имя файла)
    var localFilename: String?
    /// Каталог плейлиста, где лежит файл. nil — старый общий каталог LocalAudio
    var folder: String?
    /// Обложка, извлечённая из тегов локального файла
    var coverFilename: String?
    /// true для файла, загруженного из VK/Яндекс Музыки; позволяет удалить только офлайн-копии
    var isOfflineDownload: Bool?
    /// true — трек добавлен отдельной ссылкой (обновление плейлиста его не удаляет)
    var addedManually: Bool?
    /// id трека в Яндекс Музыке
    var ymId: String?
    /// Страница трека в Яндекс Музыке (чтобы открыть её)
    var ymURL: String?
    /// ID и ссылка Apple Music для перехода к оригиналу.
    var appleMusicID: String?
    var appleMusicURL: String?
    /// Идентификатор и ссылка на исходный трек Spotify.
    var spotifyID: String?
    var spotifyURL: String?

    /// "owner_id" — по нему плейлист сверяется с VK при обновлении
    var vkKey: String? {
        guard let id = vkAudioId else { return nil }
        return id.split(separator: "_").prefix(2).joined(separator: "_")
    }

    /// Ключ для сверки с источником при обновлении плейлиста.
    /// Яндекс-id важнее: трек из Яндекса мог быть привязан к треку VK.
    var identityKey: String? {
        if let ym = ymId { return "ym:\(ym)" }
        if let apple = appleMusicID { return "apple:\(apple)" }
        if let spotify = spotifyID { return "spotify:\(spotify)" }
        if let vk = vkKey { return "vk:\(vk)" }
        return nil
    }

    /// Есть локальный файл, VK-источник или ID Яндекс-трека для потокового воспроизведения
    var isPlayable: Bool { localFilename != nil || vkAudioId != nil || (source == .yandex && ymId != nil) || (source == .appleMusic && appleMusicID != nil) }

    /// Ключ избранного: один и тот же трек в разных плейлистах — одно избранное
    var favoriteKey: String {
        if let vk = vkKey { return "vk:\(vk)" }
        if let ym = ymId { return "ym:\(ym)" }
        if let apple = appleMusicID { return "apple:\(apple)" }
        if let spotify = spotifyID { return "spotify:\(spotify)" }
        return "meta:\(artist.lowercased())|\(title.lowercased())|\(duration)"
    }
}

struct Playlist: Identifiable, Codable {
    var id = UUID()
    var title: String
    var sourceURL: String?
    var tracks: [Track] = []
    var lastSyncedAt: Date?
    /// nil/false — обновление только добавляет треки; true — ещё и удаляет пропавшие из VK
    var removeMissingOnSync: Bool?
    /// Своя обложка (файл в каталоге плейлиста). Обновление из VK её не трогает
    var customCoverFilename: String?
    /// Служебный плейлист для отдельных треков, добавленных по ссылке
    var isSinglesBucket: Bool?
    /// Каталожный или библиотечный ID Apple Music для обновления импортированного плейлиста.
    var appleMusicID: String?
    /// ID плейлиста из экспорта Spotify (для дедупликации импортов).
    var spotifyID: String?
}

extension Playlist {
    /// Треки со звуком из VK (их можно скачать для офлайн)
    var vkTracks: [Track] { tracks.filter { $0.vkAudioId != nil } }
    var yandexTracks: [Track] { tracks.filter { $0.source == .yandex && $0.vkAudioId == nil } }
    var downloadableTracks: [Track] { tracks.filter { $0.vkAudioId != nil || $0.source == .yandex } }
    var playable: [Track] { tracks.filter { $0.isPlayable } }
    var downloadedVKCount: Int { vkTracks.filter { $0.localFilename != nil }.count }
    var downloadedCount: Int { downloadableTracks.filter { $0.localFilename != nil }.count }
    var totalSeconds: Int { tracks.reduce(0) { $0 + $1.duration } }

    var summary: String {
        let n = tracks.count
        var text = "\(n) \(trackWord(n))"
        if totalSeconds > 0 { text += " · \(formatDuration(totalSeconds))" }
        return text
    }
}

struct AppError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

// MARK: - Пути

enum AudioPaths {
    static var baseDirectory: URL {
        (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                      appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
    }
    /// Старый общий каталог (совместимость)
    static var legacyDirectory: URL { baseDirectory.appendingPathComponent("LocalAudio", isDirectory: true) }
    /// Корень каталогов плейлистов: Playlists/<uuid плейлиста>/файлы
    static var playlistsRoot: URL { baseDirectory.appendingPathComponent("Playlists", isDirectory: true) }
    /// Временный кэш потоковых треков (система может очистить)
    static var cacheDirectory: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("StreamCache", isDirectory: true)
    }

    static func directory(for playlistID: UUID) -> URL {
        playlistsRoot.appendingPathComponent(playlistID.uuidString, isDirectory: true)
    }

    @discardableResult
    static func ensureDirectory(for playlistID: UUID) -> URL {
        let fm = FileManager.default
        var root = playlistsRoot
        if !fm.fileExists(atPath: root.path) {
            try? fm.createDirectory(at: root, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true   // скачанная музыка не раздувает бэкап iCloud
            try? root.setResourceValues(values)
        }
        let dir = directory(for: playlistID)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static func resolve(_ name: String?, folder: String?) -> URL? {
        guard let name else { return nil }
        if let folder {
            return playlistsRoot.appendingPathComponent(folder, isDirectory: true).appendingPathComponent(name)
        }
        return legacyDirectory.appendingPathComponent(name)
    }

    static func url(for track: Track) -> URL? { resolve(track.localFilename, folder: track.folder) }
    static func customCoverURL(for playlist: Playlist) -> URL? {
        playlist.customCoverFilename.map { directory(for: playlist.id).appendingPathComponent($0) }
    }
    static func coverURL(for track: Track) -> URL? { resolve(track.coverFilename, folder: track.folder) }
}

// MARK: - Форматирование

func formatTime(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds >= 0 else { return "0:00" }
    let total = Int(seconds)
    return String(format: "%d:%02d", total / 60, total % 60)
}

func formatDuration(_ seconds: Int) -> String {
    let h = seconds / 3600
    let m = (seconds % 3600) / 60
    return h > 0 ? "\(h) ч \(m) мин" : "\(max(m, 1)) мин"
}

func trackWord(_ n: Int) -> String {
    let a = n % 10, b = n % 100
    if a == 1 && b != 11 { return "трек" }
    if (2...4).contains(a) && !(12...14).contains(b) { return "трека" }
    return "треков"
}
