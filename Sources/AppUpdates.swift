import Foundation

struct GitHubAppRelease: Decodable {
    struct Asset: Decodable {
        let name: String
        let browserDownloadURL: URL
        let size: Int

        enum CodingKeys: String, CodingKey {
            case name
            case browserDownloadURL = "browser_download_url"
            case size
        }
    }

    let name: String
    let body: String?
    let publishedAt: Date?
    let assets: [Asset]

    enum CodingKeys: String, CodingKey {
        case name
        case body
        case publishedAt = "published_at"
        case assets
    }
}

struct AppUpdateInfo {
    let releaseName: String
    let releaseNotes: String
    let publishedAt: Date?
    let downloadURL: URL
    let fileSize: Int
    let latestBuild: Int?
    let installedBuild: Int

    var isUpdateAvailable: Bool {
        guard let latestBuild else { return false }
        return latestBuild > installedBuild
    }
}

enum AppUpdateError: LocalizedError {
    case invalidResponse
    case releaseNotFound
    case ipaNotFound
    case downloadFailed

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            "GitHub вернул некорректный ответ."
        case .releaseNotFound:
            "Релиз iOS-приложения не найден."
        case .ipaNotFound:
            "В последнем релизе не найден файл PlaylistPlayer.ipa."
        case .downloadFailed:
            "Не удалось скачать IPA-файл."
        }
    }
}

enum AppUpdateService {
    private static let releaseURL = URL(
        string: "https://api.github.com/repos/pohib/ios-playlist-player/releases/tags/ios-latest"
    )!

    static var installedBuild: Int {
        Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "") ?? 0
    }

    static func checkForUpdates() async throws -> AppUpdateInfo {
        var request = URLRequest(url: releaseURL)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("PlaylistPlayer-iOS", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse,
              (200..<300).contains(response.statusCode) else {
            throw AppUpdateError.invalidResponse
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let release = try decoder.decode(GitHubAppRelease.self, from: data)
        guard let asset = release.assets.first(where: { $0.name == "PlaylistPlayer.ipa" }) else {
            throw AppUpdateError.ipaNotFound
        }

        let buildPattern = #"(?im)^Build:\\s*(\\d+)\\s*$"#
        let latestBuild = release.body.flatMap { body -> Int? in
            guard let range = body.range(of: buildPattern, options: .regularExpression) else { return nil }
            let value = body[range].split(whereSeparator: { !$0.isNumber }).last
            return value.flatMap { Int($0) }
        }

        return AppUpdateInfo(
            releaseName: release.name,
            releaseNotes: release.body?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            publishedAt: release.publishedAt,
            downloadURL: asset.browserDownloadURL,
            fileSize: asset.size,
            latestBuild: latestBuild,
            installedBuild: installedBuild
        )
    }

    static func downloadIPA(from url: URL) async throws -> URL {
        let (temporaryURL, response) = try await URLSession.shared.download(from: url)
        guard let response = response as? HTTPURLResponse,
              (200..<300).contains(response.statusCode) else {
            throw AppUpdateError.downloadFailed
        }

        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let destination = documents.appendingPathComponent("PlaylistPlayer-update.ipa")
        try? FileManager.default.removeItem(at: destination)
        try FileManager.default.moveItem(at: temporaryURL, to: destination)
        return destination
    }
}
