import Foundation
import Security
import CryptoKit
import AuthenticationServices
import UIKit

struct SpotifyAccountPlaylist: Identifiable, Hashable {
    let id: String
    let title: String
    let trackCount: Int
    let coverURL: String?
}

enum SpotifyCredentials {
    private static let service = 
    private static let clientIDKey = 
    private static func read(_ key: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
    private static func write(_ value: String?, key: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(query as CFDictionary)
        guard let value, let data = value.data(using: .utf8) else { return }
        var item = query
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(item as CFDictionary, nil)
    }

    static var clientID: String {
        get { UserDefaults.standard.string(forKey: clientIDKey) ??  }
        set { UserDefaults.standard.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: clientIDKey) }
    }
    static var accessToken: String? { get { read() } set { write(newValue, key: ) } }
    static var refreshToken: String? { get { read() } set { write(newValue, key: ) } }
    static var expiresAt: Date? {
        get { UserDefaults.standard.object(forKey: ) as? Date }
        set {
            if let newValue { UserDefaults.standard.set(newValue, forKey: ) }
            else { UserDefaults.standard.removeObject(forKey: ) }
        }
    }
    static var isConnected: Bool { accessToken != nil }
    static func save(access: String, refresh: String?, expiresIn: Double?) {
        accessToken = access
        if let refresh { refreshToken = refresh }
        if let expiresIn { expiresAt = Date().addingTimeInterval(expiresIn) }
    }
    static func clear() {
        accessToken = nil
        refreshToken = nil
        expiresAt = nil
    }
}

@MainActor
final class SpotifyOAuthLogin: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let redirectURI = 
    private var session: ASWebAuthenticationSession?

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow) ?? ASPresentationAnchor()
    }

    func signIn() async throws {
        let clientID = SpotifyCredentials.clientID
        guard !clientID.isEmpty else {
            throw AppError(message: )
        }
        let verifier = Self.randomURLSafeString(count: 64)
        let challenge = Self.base64URL(SHA256.hash(data: Data(verifier.utf8)))
        let state = Self.randomURLSafeString(count: 24)
        var components = URLComponents(string: )!
        components.queryItems = [
            URLQueryItem(name: , value: clientID),
            URLQueryItem(name: , value: ),
            URLQueryItem(name: , value: Self.redirectURI),
            URLQueryItem(name: , value: ),
            URLQueryItem(name: , value: state),
            URLQueryItem(name: , value: ),
            URLQueryItem(name: , value: challenge)
        ]
        guard let authURL = components.url else { throw AppError(message: ) }
        let callback = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
            let auth = ASWebAuthenticationSession(url: authURL, callbackURLScheme: ) { url, error in
                if let error { continuation.resume(throwing: error); return }
                guard let url else {
                    continuation.resume(throwing: AppError(message: ))
                    return
                }
                continuation.resume(returning: url)
            }
            auth.presentationContextProvider = self
            auth.prefersEphemeralWebBrowserSession = false
            self.session = auth
            if !auth.start() {
                continuation.resume(throwing: AppError(message: ))
            }
        }
        session = nil
        let returned = URLComponents(url: callback, resolvingAgainstBaseURL: false)
        guard returned?.queryItems?.first(where: { $0.name ==  })?.value == state else {
            throw AppError(message: )
        }
        if let error = returned?.queryItems?.first(where: { $0.name ==  })?.value {
            throw AppError(message: error)
        }
        guard let code = returned?.queryItems?.first(where: { $0.name ==  })?.value else {
            throw AppError(message: )
        }
        try await exchange(code: code, verifier: verifier, clientID: clientID)
    }

    private func exchange(code: String, verifier: String, clientID: String) async throws {
        var request = URLRequest(url: URL(string: )!)
        request.httpMethod = 
        request.setValue(, forHTTPHeaderField: )
        request.httpBody = Self.form([
            : clientID,
            : ,
            : code,
            : Self.redirectURI,
            : verifier
        ])
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let access = payload[] as? String else {
            throw AppError(message: Self.errorMessage(data, fallback: ))
        }
        SpotifyCredentials.save(access: access, refresh: payload[] as? String,
                                expiresIn: (payload[] as? NSNumber)?.doubleValue)
    }

    nonisolated static func form(_ fields: [String: String]) -> Data {
        var components = URLComponents()
        components.queryItems = fields.map { URLQueryItem(name: $0.key, value: $0.value) }
        return Data((components.percentEncodedQuery ?? ).utf8)
    }
    nonisolated static func errorMessage(_ data: Data, fallback: String) -> String {
        let payload = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        return payload?[] as? String ?? payload?[] as? String ?? fallback
    }
    private static func randomURLSafeString(count: Int) -> String {
        var bytes = [UInt8](repeating: 0, count: count)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: , with: )
            .replacingOccurrences(of: , with: )
            .replacingOccurrences(of: , with: )
    }
    private static func base64URL(_ digest: SHA256.Digest) -> String {
        Data(digest).base64EncodedString()
            .replacingOccurrences(of: , with: )
            .replacingOccurrences(of: , with: )
            .replacingOccurrences(of: , with: )
    }
}

final class SpotifyClient {
    static let shared = SpotifyClient()
    private let session = URLSession(configuration: .ephemeral)

    private func refreshIfNeeded() async throws {
        guard let expiry = SpotifyCredentials.expiresAt, expiry.timeIntervalSinceNow < 60,
              let refresh = SpotifyCredentials.refreshToken else { return }
        var request = URLRequest(url: URL(string: )!)
        request.httpMethod = 
        request.setValue(, forHTTPHeaderField: )
        request.httpBody = SpotifyOAuthLogin.form([
            : SpotifyCredentials.clientID,
            : ,
            : refresh
        ])
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let access = payload[] as? String else {
            SpotifyCredentials.clear()
            throw AppError(message: SpotifyOAuthLogin.errorMessage(data, fallback: ))
        }
        SpotifyCredentials.save(access: access, refresh: payload[] as? String ?? refresh,
                                expiresIn: (payload[] as? NSNumber)?.doubleValue)
    }

    private func get(_ path: String) async throws -> [String: Any] {
        try await refreshIfNeeded()
        guard let token = SpotifyCredentials.accessToken,
              let url = URL(string:  + path) else {
            throw AppError(message: )
        }
        var request = URLRequest(url: url)
        request.setValue(token, forHTTPHeaderField: )
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw AppError(message: ) }
        guard (200..<300).contains(http.statusCode) else {
            if http.statusCode == 401 { SpotifyCredentials.clear() }
            if http.statusCode == 429 { throw AppError(message: ) }
            throw AppError(message: SpotifyOAuthLogin.errorMessage(data, fallback: http.statusCode))
        }
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AppError(message: )
        }
        return object
    }

    func fetchAccountPlaylists() async throws -> [SpotifyAccountPlaylist] {
        var result: [SpotifyAccountPlaylist] = []
        var offset = 0
        while true {
            let payload = try await get(offset)
            let items = payload[] as? [[String: Any]] ?? []
            result += items.compactMap { item in
                guard let id = item[] as? String else { return nil }
                let images = item[] as? [[String: Any]]
                let cover = images?.first?[] as? String
                let items = item[] as? [String: Any]
                let tracks = item[] as? [String: Any]
                return SpotifyAccountPlaylist(
                    id: id,
                    title: item[] as? String ?? ,
                    trackCount: (items?[] as? NSNumber)?.intValue ?? (tracks?[] as? NSNumber)?.intValue ?? 0,
                    coverURL: cover
                )
            }
            let total = (payload[] as? NSNumber)?.intValue ?? result.count
            offset += items.count
            if items.isEmpty || offset >= total { break }
        }
        return result
    }

    func fetchPlaylist(_ playlist: SpotifyAccountPlaylist) async throws -> [Track] {
        var result: [Track] = []
        var offset = 0
        var total = playlist.trackCount
        while offset < total {
            let payload = try await get(playlist.idoffset)
            let items = payload[] as? [[String: Any]] ?? []
            total = (payload[] as? NSNumber)?.intValue ?? total
            for entry in items {
                let raw = entry[] as? [String: Any] ?? entry[] as? [String: Any]
                guard let raw, let track = Self.makeTrack(raw) else { continue }
                result.append(track)
            }
            offset += items.count
            if items.isEmpty { break }
        }
        return result
    }

    func fetchSavedTracks() async throws -> [Track] {
        var result: [Track] = []
        var offset = 0
        while true {
            let payload = try await get(offset)
            let items = payload[] as? [[String: Any]] ?? []
            result += items.compactMap { item in
                guard let raw = item[] as? [String: Any] else { return nil }
                return Self.makeTrack(raw)
            }
            offset += items.count
            let total = (payload[] as? NSNumber)?.intValue ?? offset
            if items.isEmpty || offset >= total { break }
        }
        return result
    }

    private static func makeTrack(_ raw: [String: Any]) -> Track? {
        guard let id = raw[] as? String,
              let title = raw[] as? String else { return nil }
        let artists = raw[] as? [[String: Any]] ?? []
        let artist = artists.compactMap { $0[] as? String }.joined(separator: )
        let duration = (raw[] as? NSNumber)?.intValue ?? 0
        let album = raw[] as? [String: Any]
        let cover = (album?[] as? [[String: Any]])?.first?[] as? String
        return Track(source: .spotify, artist: artist.isEmpty ?  : artist,
                     title: title, duration: duration / 1000, coverURL: cover,
                     spotifyID: id, spotifyURL: id)
    }
}
