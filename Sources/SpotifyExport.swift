import Foundation

struct SpotifyExportPlaylist {
    let name: String
    let spotifyID: String?
    let tracks: [Track]
}

enum SpotifyExportParser {
    static func parse(_ data: Data) throws -> [SpotifyExportPlaylist] {
        let root = try JSONSerialization.jsonObject(with: data)
        let objects: [[String: Any]]
        if let dictionary = root as? [String: Any], let playlists = dictionary["playlists"] as? [[String: Any]] {
            objects = playlists
        } else if let dictionary = root as? [String: Any], dictionary["items"] is [[String: Any]] {
            objects = [dictionary]
        } else {
            throw AppError(message: "Файл не похож на экспорт плейлистов Spotify. Нужен JSON из раздела Download your data.")
        }

        let result = objects.compactMap { playlist -> SpotifyExportPlaylist? in
            let name = (playlist["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let name, !name.isEmpty else { return nil }
            let playlistID = spotifyID(from: playlist["uri"] as? String)
            let rawItems = playlist["items"] as? [[String: Any]] ?? playlist["tracks"] as? [[String: Any]] ?? []
            let tracks = rawItems.compactMap { item -> Track? in
                let payload = item["track"] as? [String: Any] ?? item
                guard let title = (payload["trackName"] as? String ?? payload["name"] as? String)?
                    .trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else { return nil }
                let artist = (payload["artistName"] as? String)
                    ?? (payload["artists"] as? [[String: Any]])?.compactMap { $0["name"] as? String }.joined(separator: ", ")
                    ?? "Неизвестный исполнитель"
                let uri = payload["trackUri"] as? String ?? payload["uri"] as? String
                let id = spotifyID(from: uri)
                let duration = (payload["durationMs"] as? NSNumber).map { Int($0.doubleValue / 1000) }
                    ?? (payload["duration"] as? NSNumber)?.intValue ?? 0
                let url = id.map { "https://open.spotify.com/track/\($0)" }
                return Track(
                    source: .spotify,
                    artist: artist,
                    title: title,
                    duration: max(0, duration),
                    spotifyID: id,
                    spotifyURL: url
                )
            }
            return SpotifyExportPlaylist(name: name, spotifyID: playlistID, tracks: tracks)
        }
        guard !result.isEmpty else {
            throw AppError(message: "В JSON не найдено ни одного плейлиста с треками Spotify.")
        }
        return result
    }

    private static func spotifyID(from value: String?) -> String? {
        guard let value else { return nil }
        if value.hasPrefix("spotify:") { return value.split(separator: ":").last.map(String.init) }
        if let url = URLComponents(string: value),
           url.host?.lowercased() == "open.spotify.com" {
            return url.path.split(separator: "/").last.map(String.init)
        }
        return nil
    }
}
