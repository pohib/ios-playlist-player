import Foundation
import AVFoundation
import UIKit

struct BusyState {
    var title: String
    var fraction: Double?
}

struct FolderGroup {
    let name: String
    let files: [URL]
}

enum FolderScanner {
    static let audioExtensions: Set<String> = ["mp3", "m4a", "aac", "wav", "aif", "aiff", "caf", "flac", "alac"]

    /// Каждая папка с аудио (включая вложенные) становится отдельной группой = плейлистом
    static func scan(_ root: URL) -> [FolderGroup] {
        let fm = FileManager.default
        guard let en = fm.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey],
                                     options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return [] }
        var groups: [String: [URL]] = [:]
        for case let url as URL in en {
            guard audioExtensions.contains(url.pathExtension.lowercased()) else { continue }
            groups[url.deletingLastPathComponent().path, default: []].append(url)
        }
        return groups.keys.sorted().map { key in
            let files = groups[key]!.sorted {
                $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
            }
            return FolderGroup(name: URL(fileURLWithPath: key).lastPathComponent, files: files)
        }
    }
}

@MainActor
final class LibraryStore: ObservableObject {
    @Published private(set) var playlists: [Playlist] = []
    @Published private(set) var busy: BusyState?
    private let fileURL = AudioPaths.baseDirectory.appendingPathComponent("library.json")

    init() {
        try? FileManager.default.createDirectory(at: AudioPaths.legacyDirectory, withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([Playlist].self, from: data) {
            playlists = decoded
        }
    }

    func playlist(id: UUID) -> Playlist? { playlists.first { $0.id == id } }

    func hasFile(_ track: Track) -> Bool {
        guard let url = AudioPaths.url(for: track) else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(playlists) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    private func mutate(_ id: UUID, _ change: (inout Playlist) -> Void) {
        guard let i = playlists.firstIndex(where: { $0.id == id }) else { return }
        change(&playlists[i])
        save()
    }

    private static func removeFiles(of track: Track) {
        let fm = FileManager.default
        if let url = AudioPaths.url(for: track) { try? fm.removeItem(at: url) }
        if let url = AudioPaths.coverURL(for: track) { try? fm.removeItem(at: url) }
    }

    // MARK: Плейлисты

    @discardableResult
    func createLocalPlaylist(title: String) -> UUID {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let p = Playlist(title: name.isEmpty ? "Новый плейлист" : name)
        playlists.insert(p, at: 0)
        save()
        return p.id
    }

    func deletePlaylist(id: UUID) {
        guard let p = playlist(id: id) else { return }
        p.tracks.forEach { Self.removeFiles(of: $0) }
        try? FileManager.default.removeItem(at: AudioPaths.directory(for: id))   // весь каталог плейлиста
        playlists.removeAll { $0.id == id }
        save()
    }

    func deleteTracks(at offsets: IndexSet, in id: UUID) {
        mutate(id) { p in
            for i in offsets { Self.removeFiles(of: p.tracks[i]) }
            p.tracks.remove(atOffsets: offsets)
        }
    }

    // MARK: Офлайн-загрузки

    func markDownloaded(trackID: UUID, in id: UUID, filename: String) {
        mutate(id) { p in
            guard let i = p.tracks.firstIndex(where: { $0.id == trackID }) else { return }
            p.tracks[i].localFilename = filename
            p.tracks[i].folder = id.uuidString
        }
    }

    /// Удаляет скачанные файлы VK-треков; сами треки остаются и играют по сети
    func removeDownloads(in id: UUID) {
        mutate(id) { p in
            for i in p.tracks.indices where p.tracks[i].source == .vk && p.tracks[i].localFilename != nil {
                Self.removeFiles(of: p.tracks[i])
                p.tracks[i].localFilename = nil
                p.tracks[i].folder = nil
            }
        }
    }

    // MARK: VK

    struct SyncResult {
        var added: Int
        var removed: Int
    }

    /// Принимает ссылку на плейлист ИЛИ на отдельный трек VK.
    @discardableResult
    func importVKLink(_ link: String) async throws -> UUID {
        let clean = link.trimmingCharacters(in: .whitespacesAndNewlines)
        if VKURL.parsePlaylist(clean) != nil { return try await importVKPlaylist(url: clean) }
        if VKURL.parseTrack(clean) != nil {
            let id = singleTracksPlaylistID()
            _ = try await addVKTrack(url: clean, to: id)
            return id
        }
        throw AppError(message: "Не похоже на ссылку на плейлист или трек VK.")
    }

    private func singleTracksPlaylistID() -> UUID {
        if let p = playlists.first(where: { $0.title == "Треки VK" && $0.sourceURL == nil }) { return p.id }
        return createLocalPlaylist(title: "Треки VK")
    }

    /// false — такой трек уже есть в плейлисте.
    func addVKTrack(url: String, to id: UUID) async throws -> Bool {
        let track = try await VKClient.shared.fetchTrack(url: url)
        guard let p = playlist(id: id) else { throw AppError(message: "Плейлист не найден.") }
        if let key = track.vkKey, p.tracks.contains(where: { $0.vkKey == key }) { return false }
        mutate(id) { $0.tracks.append(track) }
        return true
    }

    @discardableResult
    func importVKPlaylist(url: String) async throws -> UUID {
        let clean = url.trimmingCharacters(in: .whitespacesAndNewlines)
        if let existing = playlists.first(where: { $0.sourceURL == clean }) {
            _ = try await syncPlaylist(id: existing.id)
            return existing.id
        }
        let (title, tracks) = try await VKClient.shared.fetchPlaylist(url: clean)
        let playlist = Playlist(title: title, sourceURL: clean, tracks: tracks, lastSyncedAt: Date())
        playlists.insert(playlist, at: 0)
        save()
        return playlist.id
    }

    func setRemoveMissing(_ value: Bool, id: UUID) {
        mutate(id) { $0.removeMissingOnSync = value }
    }

    /// Сверяет плейлист с VK: добавляет недостающие и (если включено) удаляет пропавшие треки.
    func syncPlaylist(id: UUID) async throws -> SyncResult {
        guard let p = playlist(id: id), let url = p.sourceURL else {
            throw AppError(message: "У этого плейлиста нет источника VK.")
        }
        let (_, remote) = try await VKClient.shared.fetchPlaylist(url: url)
        let remoteKeys = Set(remote.compactMap { $0.vkKey })
        let known = Set(p.tracks.compactMap { $0.vkKey })
        let fresh = remote.filter { !known.contains($0.vkKey ?? "") }
        var removedCount = 0
        mutate(id) { pl in
            if pl.removeMissingOnSync == true {
                let gone = pl.tracks.filter {
                    $0.source == .vk && $0.addedManually != true && !remoteKeys.contains($0.vkKey ?? "")
                }
                gone.forEach { Self.removeFiles(of: $0) }
                let goneIDs = Set(gone.map { $0.id })
                pl.tracks.removeAll { goneIDs.contains($0.id) }
                removedCount = gone.count
            }
            pl.tracks.append(contentsOf: fresh)
            pl.lastSyncedAt = Date()
        }
        return SyncResult(added: fresh.count, removed: removedCount)
    }

    // MARK: Локальные файлы и папки

    func addLocalFiles(_ urls: [URL], to id: UUID) async -> Int {
        let dir = AudioPaths.ensureDirectory(for: id)
        var added: [Track] = []
        for (i, url) in urls.enumerated() {
            busy = BusyState(title: "Импорт файлов: \(i + 1) из \(urls.count)",
                             fraction: Double(i) / Double(max(urls.count, 1)))
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }

            let ext = url.pathExtension.isEmpty ? "mp3" : url.pathExtension
            let filename = "\(UUID().uuidString).\(ext)"
            let dest = dir.appendingPathComponent(filename)
            do {
                try await Task.detached { try FileManager.default.copyItem(at: url, to: dest) }.value
            } catch { continue }

            let asset = AVURLAsset(url: dest)
            let meta = (try? await asset.load(.commonMetadata)) ?? []
            let title = await Self.string(.commonIdentifierTitle, in: meta)
            let artist = await Self.string(.commonIdentifierArtist, in: meta)
            let seconds = (try? await asset.load(.duration))?.seconds ?? 0

            var coverName: String?
            if let item = AVMetadataItem.metadataItems(from: meta, filteredByIdentifier: .commonIdentifierArtwork).first,
               let data = try? await item.load(.dataValue), UIImage(data: data) != nil {
                let name = "\(UUID().uuidString).cover"
                if (try? data.write(to: dir.appendingPathComponent(name))) != nil { coverName = name }
            }

            added.append(Track(
                source: .local,
                artist: artist ?? "Неизвестный исполнитель",
                title: title ?? url.deletingPathExtension().lastPathComponent,
                duration: Int(seconds.isFinite ? seconds : 0),
                localFilename: filename,
                folder: id.uuidString,
                coverFilename: coverName))
        }
        busy = nil
        if !added.isEmpty { mutate(id) { $0.tracks.append(contentsOf: added) } }
        return added.count
    }

    /// Каждая выбранная папка (и вложенные папки с аудио) становится плейлистом со своим каталогом
    func importFolders(_ roots: [URL]) async -> (playlists: Int, tracks: Int) {
        var playlistCount = 0
        var trackCount = 0
        for root in roots {
            let scoped = root.startAccessingSecurityScopedResource()
            defer { if scoped { root.stopAccessingSecurityScopedResource() } }
            busy = BusyState(title: "Сканирую «\(root.lastPathComponent)»…", fraction: nil)
            let groups = await Task.detached { FolderScanner.scan(root) }.value
            for group in groups {
                let id = createLocalPlaylist(title: group.name)
                let n = await addLocalFiles(group.files, to: id)
                if n == 0 {
                    playlists.removeAll { $0.id == id }
                    try? FileManager.default.removeItem(at: AudioPaths.directory(for: id))
                    save()
                } else {
                    playlistCount += 1
                    trackCount += n
                }
            }
        }
        busy = nil
        return (playlistCount, trackCount)
    }

    private static func string(_ identifier: AVMetadataIdentifier, in items: [AVMetadataItem]) async -> String? {
        guard let item = AVMetadataItem.metadataItems(from: items, filteredByIdentifier: identifier).first,
              let value = try? await item.load(.stringValue) else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
