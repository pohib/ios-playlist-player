import Foundation
import Security
import CryptoKit
import AuthenticationServices
import UIKit

// MARK: - Разбор ссылок Яндекс Музыки

enum YandexURL {
    enum Kind {
        case userPlaylist(owner: String, kind: String)
        case uuidPlaylist(uuid: String)
        case track(id: String, albumId: String?)
    }

    static func isYandex(_ raw: String) -> Bool { parse(raw) != nil }

    static func parse(_ raw: String) -> Kind? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = text.range(of: #"(?i)(https?://)?music\.yandex\.[a-z]+/\S+"#, options: .regularExpression) {
            text = String(text[range])
        }
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: ".,;)>\"'"))
        if !text.lowercased().hasPrefix("http") { text = "https://" + text }
        guard let url = URL(string: text), let host = url.host?.lowercased(),
              host.hasPrefix("music.yandex.") else { return nil }
        let parts = url.path.split(separator: "/").map(String.init)

        // /users/{login}/playlists/{kind}
        if parts.count >= 4, parts[0] == "users", parts[2] == "playlists", Int(parts[3]) != nil {
            return .userPlaylist(owner: parts[1], kind: parts[3])
        }
        // /playlists/{uuid}
        if parts.count >= 2, parts[0] == "playlists" {
            return .uuidPlaylist(uuid: parts[1])
        }
        // /album/{albumId}/track/{trackId}
        if parts.count >= 4, parts[0] == "album", parts[2] == "track", Int(parts[3]) != nil {
            return .track(id: parts[3], albumId: Int(parts[1]) != nil ? parts[1] : nil)
        }
        // /track/{trackId}
        if parts.count >= 2, parts[0] == "track", Int(parts[1]) != nil {
            return .track(id: parts[1], albumId: nil)
        }
        return nil
    }

    static func isPlaylist(_ raw: String) -> Bool {
        switch parse(raw) {
        case .userPlaylist, .uuidPlaylist: return true
        default: return false
        }
    }

    static func isTrack(_ raw: String) -> Bool {
        if case .track = parse(raw) { return true }
        return false
    }

    /// Стабильный ключ плейлиста, чтобы повторный импорт той же ссылки не создавал дубликат
    static func playlistKey(_ raw: String) -> String? {
        switch parse(raw) {
        case .userPlaylist(let owner, let kind): return "ym:\(owner.lowercased())/\(kind)"
        case .uuidPlaylist(let uuid): return "ym:\(uuid.lowercased())"
        default: return nil
        }
    }
}

// MARK: - Клиент (только метаданные: названия, исполнители, длительность, обложки)

/// Читает метаданные и разрешает доступные аудиопотоки через неофициальный веб-API Яндекс Музыки.
enum YandexCredentials {
    private static let service = "com.pohib.playlistplayer.yandex"

    static var clientID: String? {
        get { UserDefaults.standard.string(forKey: "yandex.oauth.client_id") }
        set {
            let value = newValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if value.isEmpty { UserDefaults.standard.removeObject(forKey: "yandex.oauth.client_id") }
            else { UserDefaults.standard.set(value, forKey: "yandex.oauth.client_id") }
        }
    }

    static var token: String? {
        get {
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecReturnData as String: true,
                kSecMatchLimit as String: kSecMatchLimitOne
            ]
            var item: CFTypeRef?
            guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
                  let data = item as? Data,
                  let value = String(data: data, encoding: .utf8) else { return nil }
            return value
        }
        set {
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service
            ]
            SecItemDelete(query as CFDictionary)
            guard let value = newValue?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !value.isEmpty, let data = value.data(using: .utf8) else { return }
            var item = query
            item[kSecValueData as String] = data
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(item as CFDictionary, nil)
        }
    }
}


/// Авторизация через системное окно браузера. Пароль Яндекса приложение не видит.
@MainActor
final class YandexOAuthLogin: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?

    func signIn(clientID: String) async throws {
        let client = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !client.isEmpty else { throw AppError(message: "Укажи Client ID приложения Яндекс OAuth.") }
        YandexCredentials.clientID = client

        let verifier = Self.randomString(length: 64)
        let challenge = Self.base64URL(SHA256.hash(data: Data(verifier.utf8)))
        let state = Self.randomString(length: 32)
        let redirectURI = "playlistplayer://yandex-auth"

        var components = URLComponents(string: "https://oauth.yandex.ru/authorize")!
        components.queryItems = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: client),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256")
        ]
        guard let authURL = components.url else { throw AppError(message: "Не удалось сформировать ссылку входа Яндекс ID.") }

        let callback: URL = try await withCheckedThrowingContinuation { continuation in
            let auth = ASWebAuthenticationSession(url: authURL, callbackURLScheme: "playlistplayer") { url, error in
                if let error { continuation.resume(throwing: error); return }
                guard let url else {
                    continuation.resume(throwing: AppError(message: "Яндекс не вернул адрес завершения авторизации."))
                    return
                }
                continuation.resume(returning: url)
            }
            auth.presentationContextProvider = self
            auth.prefersEphemeralWebBrowserSession = false
            self.session = auth
            if !auth.start() {
                self.session = nil
                continuation.resume(throwing: AppError(message: "Не удалось открыть окно входа Яндекс ID."))
            }
        }
        session = nil

        let values = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        guard values.first(where: { $0.name == "state" })?.value == state else {
            throw AppError(message: "Проверка безопасности OAuth не пройдена (state не совпал).")
        }
        if let error = values.first(where: { $0.name == "error" })?.value {
            throw AppError(message: "Яндекс OAuth: \(error).")
        }
        guard let code = values.first(where: { $0.name == "code" })?.value else {
            throw AppError(message: "Яндекс не вернул код авторизации.")
        }

        var request = URLRequest(url: URL(string: "https://oauth.yandex.ru/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let fields = [
            "grant_type": "authorization_code",
            "code": code,
            "client_id": client,
            "redirect_uri": redirectURI,
            "code_verifier": verifier
        ]
        request.httpBody = fields.map { key, value in
            let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
            return "\(key)=\(value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value)"
        }.joined(separator: "&").data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let token = payload["access_token"] as? String, !token.isEmpty else {
            let detail = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error_description"] as? String
            throw AppError(message: detail ?? "Яндекс не выдал OAuth-токен. Проверь Client ID и Redirect URI приложения.")
        }
        YandexCredentials.clientID = client
        YandexCredentials.token = token
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first(where: \.isKeyWindow) ?? UIWindow(frame: .zero)
    }

    private static func randomString(length: Int) -> String {
        let alphabet = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        var bytes = [UInt8](repeating: 0, count: length)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return String(bytes.map { alphabet[Int($0) % alphabet.count] })
    }

    private static func base64URL(_ digest: SHA256.Digest) -> String {
        Data(digest).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

private final class YandexDownloadXML: NSObject, XMLParserDelegate {
    var values: [String: String] = [:]
    private var current = ""
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String : String] = [:]) {
        current = elementName
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) {
        values[current, default: ""] += string
    }
}

final class YandexClient {
    static let shared = YandexClient()

    private let base = "https://api.music.yandex.net"
    private let session: URLSession

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        session = URLSession(configuration: config)
    }

    private func request(_ path: String, method: String = "GET", form: [String: String]? = nil) async throws -> Any {
        guard let url = URL(string: base + path) else { throw AppError(message: "Некорректный адрес Яндекс Музыки.") }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("Yandex-Music-API", forHTTPHeaderField: "User-Agent")
        req.setValue("YandexMusicAndroid/24023231", forHTTPHeaderField: "X-Yandex-Music-Client")
        if let token = YandexCredentials.token {
            req.setValue("OAuth \(token)", forHTTPHeaderField: "Authorization")
        }
        if let form {
            var allowed = CharacterSet.alphanumerics
            allowed.insert(charactersIn: "-._~")
            let body = form.map { k, v in
                "\(k)=\(v.addingPercentEncoding(withAllowedCharacters: allowed) ?? v)"
            }.joined(separator: "&")
            req.httpBody = body.data(using: .utf8)
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        }
        let data: Data
        let response: URLResponse
        do { (data, response) = try await session.data(for: req) }
        catch { throw AppError(message: "Не удалось связаться с Яндекс Музыкой. Проверь соединение.") }
        guard let http = response as? HTTPURLResponse else { throw AppError(message: "Неожиданный ответ Яндекс Музыки.") }
        switch http.statusCode {
        case 200..<300: break
        case 401, 403: throw AppError(message: "Яндекс не отдал данные без входа: плейлист приватный или доступ ограничен.")
        case 404: throw AppError(message: "Плейлист или трек не найден. Проверь ссылку и что плейлист публичный.")
        default: throw AppError(message: "Яндекс Музыка вернула ошибку \(http.statusCode).")
        }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let result = obj["result"] else {
            throw AppError(message: "Яндекс Музыка вернула ответ неизвестного формата.")
        }
        return result
    }

    // MARK: Публичные методы

    func fetchPlaylist(url: String) async throws -> (title: String, tracks: [Track]) {
        let path: String
        switch YandexURL.parse(url) {
        case .userPlaylist(let owner, let kind):
            let o = owner.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? owner
            path = "/users/\(o)/playlists/\(kind)"
        case .uuidPlaylist(let uuid):
            path = "/playlist/\(uuid)"
        default:
            throw AppError(message: "Не похоже на ссылку на плейлист Яндекс Музыки.")
        }
        guard let result = try await request(path) as? [String: Any] else {
            throw AppError(message: "Яндекс Музыка вернула ответ неизвестного формата.")
        }
        let title = (result["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let items = result["tracks"] as? [[String: Any]] ?? []

        // Часть элементов может прийти без полного описания трека — докачиваем пачками
        var full: [String: [String: Any]] = [:]
        var missing: [String] = []
        for item in items {
            guard let idStr = Self.string(item["id"]) ?? Self.string((item["track"] as? [String: Any])?["id"]) else { continue }
            if let track = item["track"] as? [String: Any] {
                full[idStr] = track
            } else {
                let album = Self.string(item["albumId"])
                missing.append(album.map { "\(idStr):\($0)" } ?? idStr)
            }
        }
        var start = 0
        while start < missing.count {
            let batch = Array(missing[start..<min(start + 100, missing.count)])
            if let list = try? await request("/tracks", method: "POST", form: ["track-ids": batch.joined(separator: ",")]) as? [[String: Any]] {
                for t in list { if let id = Self.string(t["id"]) { full[id] = t } }
            }
            start += 100
        }

        var tracks: [Track] = []
        for item in items {
            guard let idStr = Self.string(item["id"]) ?? Self.string((item["track"] as? [String: Any])?["id"]),
                  let dict = full[idStr], let track = Self.makeTrack(dict) else { continue }
            tracks.append(track)
        }
        if tracks.isEmpty { throw AppError(message: "Яндекс Музыка не вернула треков. Возможно, плейлист пуст или приватный.") }
        let name = (title?.isEmpty == false) ? String(title!.prefix(120)) : "Плейлист Яндекс Музыки"
        return (name, tracks)
    }

    func fetchTrack(url: String) async throws -> Track {
        guard case .track(let id, let albumId)? = YandexURL.parse(url) else {
            throw AppError(message: "Не похоже на ссылку на трек Яндекс Музыки.")
        }
        let ref = albumId.map { "\(id):\($0)" } ?? id
        guard let list = try await request("/tracks", method: "POST", form: ["track-ids": ref]) as? [[String: Any]],
              let dict = list.first, let track = Self.makeTrack(dict) else {
            throw AppError(message: "Яндекс Музыка не вернула трек.")
        }
        var t = track
        t.addedManually = true
        return t
    }

    /// Возвращает URL аудиопотока для воспроизведения. Полный каталог доступен при авторизации;
    /// без токена Яндекс обычно отдаёт только preview-варианты.
    func audioURL(for track: Track) async throws -> URL {
        guard let id = track.ymId else { throw AppError(message: "У трека нет ID Яндекс Музыки.") }
        guard YandexCredentials.token != nil else {
            throw AppError(message: "Для воспроизведения треков Яндекс Музыки войди через Яндекс ID в настройках приложения.")
        }
        let result = try await request("/tracks/\(id)/download-info") as? [[String: Any]] ?? []
        let variants = result.filter { ($0["preview"] as? Bool) != true }
        guard let variant = variants
            .filter({ ($0["codec"] as? String)?.lowercased() == "mp3" })
            .max(by: { ($0["bitrateInKbps"] as? Int ?? 0) < ($1["bitrateInKbps"] as? Int ?? 0) }),
              let raw = variant["downloadInfoUrl"] as? String,
              let infoURL = URL(string: raw) else {
            throw AppError(message: "Яндекс не предоставил полный аудиопоток. Проверь подписку и доступ к треку.")
        }
        if raw.lowercased().contains(".m3u8") { return infoURL }
        var request = URLRequest(url: infoURL)
        request.setValue("Yandex-Music-API", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw AppError(message: "Не удалось получить аудиопоток Яндекс Музыки.")
        }
        let xml = YandexDownloadXML()
        let parser = XMLParser(data: data)
        parser.delegate = xml
        guard parser.parse(),
              let host = xml.values["host"], let path = xml.values["path"],
              let ts = xml.values["ts"], let salt = xml.values["s"] else {
            throw AppError(message: "Яндекс вернул неподдерживаемый формат аудиопотока.")
        }
        let signatureInput = "XGRlBW9FXlekgbPrRHuSi" + String(path.dropFirst()) + salt
        let digest = Insecure.MD5.hash(data: Data(signatureInput.utf8))
        let signature = digest.map { String(format: "%02x", $0) }.joined()
        guard let url = URL(string: "https://\(host)/get-mp3/\(signature)/\(ts)\(path)") else {
            throw AppError(message: "Яндекс вернул некорректную ссылку на аудио.")
        }
        return url
    }

    // MARK: Разбор

    private static func string(_ v: Any?) -> String? {
        if let s = v as? String, !s.isEmpty { return s }
        if let n = v as? NSNumber { return n.stringValue }
        return nil
    }

    private static func coverURL(_ uri: String?) -> String? {
        guard var s = uri, !s.isEmpty else { return nil }
        s = s.replacingOccurrences(of: "%%", with: "400x400")
        if !s.hasPrefix("http") { s = "https://" + s }
        return s
    }

    private static func makeTrack(_ dict: [String: Any]) -> Track? {
        guard let id = string(dict["id"]) else { return nil }
        var title = (dict["title"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        if let version = dict["version"] as? String, !version.isEmpty { title += " (\(version))" }
        let artists = (dict["artists"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }
        let artist = artists.isEmpty ? "Неизвестный исполнитель" : artists.joined(separator: ", ")
        let albums = dict["albums"] as? [[String: Any]] ?? []
        let albumId = string(albums.first?["id"])
        let duration = ((dict["durationMs"] as? NSNumber)?.intValue ?? 0) / 1000
        let cover = coverURL(dict["coverUri"] as? String)
            ?? coverURL(albums.first?["coverUri"] as? String)
            ?? coverURL(dict["ogImage"] as? String)
        let page = albumId.map { "https://music.yandex.ru/album/\($0)/track/\(id)" } ?? "https://music.yandex.ru/track/\(id)"
        var track = Track(source: .yandex, artist: artist, title: title, duration: max(0, duration), coverURL: cover)
        track.ymId = id
        track.ymURL = page
        return track
    }
}
