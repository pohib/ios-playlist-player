import Foundation



enum VKURL {
    typealias Ref = (owner: String, id: String, key: String?)

    
    private static func normalize(_ raw: String) -> String {
        let parts = raw.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        var text = parts.first(where: { $0.lowercased().contains() })
            ?? raw.trimmingCharacters(in: .whitespacesAndNewlines)
        text = text.trimmingCharacters(in: CharacterSet(charactersIn: ))
        if !text.lowercased().hasPrefix() { text =  + text }
        return text
    }

    private static func isVKHost(_ host: String) -> Bool {
        host ==  || host.hasSuffix() || host ==  || host.hasSuffix()
    }

    private static func match(_ patterns: [String], in raw: String) -> Ref? {
        let text = normalize(raw)
        guard let comps = URLComponents(string: text), let host = comps.host?.lowercased(), isVKHost(host)
        else { return nil }
        let decoded = text.removingPercentEncoding ?? text
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(decoded.startIndex..., in: decoded)
            guard let m = regex.firstMatch(in: decoded, range: range) else { continue }
            func group(_ i: Int) -> String? {
                let r = m.range(at: i)
                guard r.location != NSNotFound, let rr = Range(r, in: decoded) else { return nil }
                return String(decoded[rr])
            }
            guard let owner = group(1), let id = group(2) else { continue }
            
            let queryKey = comps.queryItems?.first { [, , ].contains($0.name) }?.value
            return (owner, id, group(3) ?? queryKey)
        }
        return nil
    }

    
    
    static func parsePlaylist(_ raw: String) -> Ref? {
        match([,
               ,
               ,
               ], in: raw)
    }

    
    
    static func isUnsupportedPlaylistLink(_ raw: String) -> Bool {
        
        
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.count <= 4096,
              let schemeRange = value.range(of: ) else { return false }
        let afterScheme = value[schemeRange.upperBound...]
        guard let slash = afterScheme.firstIndex(of: ) else { return false }
        let host = afterScheme[..<slash].lowercased()
        guard host ==  || host ==  || host ==  || host ==  else {
            return false
        }
        let path = afterScheme[slash...]
        guard let marker = path.range(of: , options: [.caseInsensitive]) else { return false }
        var suffix = path[marker.upperBound...]
        if suffix.first ==  { suffix = suffix.dropFirst() }
        let ownerDigits = suffix.prefix(while: { $0.isNumber })
        guard !ownerDigits.isEmpty else { return false }
        suffix = suffix.dropFirst(ownerDigits.count)
        guard suffix.first ==  else { return false }
        suffix = suffix.dropFirst()
        let playlistDigits = suffix.prefix(while: { $0.isNumber })
        guard !playlistDigits.isEmpty else { return false }
        suffix = suffix.dropFirst(playlistDigits.count)
        return suffix.isEmpty || suffix.first ==  || suffix.first ==  || suffix.first == 
    }

    static func parseTrack(_ raw: String) -> Ref? {
        match([,
               ], in: raw)
    }

    
    static func canonicalPlaylist(_ r: Ref) -> String {
        r.ownerr.id + (r.key.map { $0 } ?? )
    }

    
    static func expandShort(_ raw: String) async -> String {
        guard let url = URL(string: normalize(raw)), let host = url.host?.lowercased(),
              host ==  || host ==  else { return raw }
        var req = URLRequest(url: url)
        req.setValue(VKClient.userAgent, forHTTPHeaderField: )
        let result = try? await URLSession.shared.data(for: req)
        return result?.1.url?.absoluteString ?? raw
    }
}



final class VKClient {
    static let shared = VKClient()
    static let userAgent = 

    private let base = 
    private let clientID = 
    private let webClientParameter = 
    private let scopes = 
    private let version = 
    private let maxTracks = 5000
    private let batchSize = 50

    private let session: URLSession
    private var token: String?
    private var tokenExpiresAt: TimeInterval = 0
    private var referer = 

    init() {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = true
        config.timeoutIntervalForRequest = 30
        session = URLSession(configuration: config)
    }

    

    private static func encode(_ form: [String: String]) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: )
        func esc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: allowed) ?? s }
        return form.map { esc($0.key)esc($0.value) }.joined(separator: )
    }

    private func send(_ url: URL, form: [String: String], extraHeaders: [String: String]) async throws -> Data {
        var req = URLRequest(url: url)
        req.httpMethod = 
        req.httpBody = Self.encode(form).data(using: .utf8)
        req.setValue(Self.userAgent, forHTTPHeaderField: )
        req.setValue(, forHTTPHeaderField: )
        req.setValue(, forHTTPHeaderField: )
        req.setValue(, forHTTPHeaderField: )
        for (k, v) in extraHeaders { req.setValue(v, forHTTPHeaderField: k) }
        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw AppError(message: )
        }
        return data
    }

    private func ensureToken() async throws -> String {
        if let t = token, Date().timeIntervalSince1970 < tokenExpiresAt - 60 { return t }
        do {
            
            var boot = URLRequest(url: URL(string: )!)
            boot.setValue(Self.userAgent, forHTTPHeaderField: )
            boot.setValue(, forHTTPHeaderField: )
            _ = try? await session.data(for: boot)

            
            var modals = URLComponents(string: )!
            modals.queryItems = [URLQueryItem(name: , value: )]
            _ = try? await send(modals.url!, form: [: , : , : ],
                                extraHeaders: [: referer, : ])

            
            var form = [
                : webClientParameter,
                : clientID,
                : scopes,
                : ,
                : ,
                : clientID
            ]
            if let t = token { form[] = t }
            var login = URLComponents(string: )!
            login.queryItems = [URLQueryItem(name: , value: )]
            let data = try await send(login.url!, form: form, extraHeaders: [: ])

            guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  obj[] as? String == ,
                  let d = obj[] as? [String: Any],
                  let t = d[] as? String, t.hasPrefix()
            else { throw AppError(message: ) }
            let exp = Self.int(d[]) ?? Self.int(d[]) ?? 0
            token = t
            tokenExpiresAt = TimeInterval(exp)
            return t
        } catch let e as AppError {
            throw e
        } catch {
            throw AppError(message: )
        }
    }

    private func call(_ method: String, _ data: [String: String]) async throws -> [String: Any] {
        var form = data
        form[] = try await ensureToken()
        var comps = URLComponents(string: basemethod)!
        comps.queryItems = [URLQueryItem(name: , value: version),
                            URLQueryItem(name: , value: clientID)]
        let raw: Data
        do {
            raw = try await send(comps.url!, form: form,
                                 extraHeaders: [: , : referer])
        } catch let e as AppError { throw e }
        catch { throw AppError(message: method) }
        guard let obj = (try? JSONSerialization.jsonObject(with: raw)) as? [String: Any] else {
            throw AppError(message: )
        }
        if let err = obj[] as? [String: Any] {
            let code = Self.int(err[]) ?? -1
            if [5, 15, 18, 203].contains(code) {
                throw AppError(message: )
            }
            throw AppError(message: code)
        }
        return obj
    }

    

    func fetchPlaylist(url: String) async throws -> (title: String, tracks: [Track]) {
        guard let p = VKURL.parsePlaylist(url) else {
            throw AppError(message: )
        }
        referer = url.trimmingCharacters(in: .whitespacesAndNewlines)

        
        
        var titleData = [: p.owner, : p.id, : ]
        if let k = p.key { titleData[] = k }
        let titlePayload = try? await call(, titleData)
        let playlistResponse = titlePayload?[] as? [String: Any]
        let resolvedAccessKey = p.key
            ?? (playlistResponse?[] as? String)
            ?? (playlistResponse?[] as? String)
        let name = (playlistResponse?[] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)

        var tracks: [Track] = []
        let directItems = Self.items(titlePayload ?? [:])
        if !directItems.isEmpty {
            
            
            tracks = directItems.compactMap { item in
                guard let owner = Self.int(item[]),
                      let id = Self.int(item[]) else { return nil }
                let accessKey = (item[] as? String)
                    ?? (item[] as? String)
                let audioId = (item[] as? String)
                    ?? (ownerid + (accessKey.map { $0 } ?? ))
                return Self.makeTrack(item, audioId: audioId)
            }
        }

        
        
        if tracks.isEmpty {
            let entity = p.ownerp.id + (resolvedAccessKey.map { $0 } ?? )
            let idsPayload = try await call(, [
                : , : entity, : 
            ])
            let refs = (idsPayload[] as? [String: Any])?[] as? [[String: Any]] ?? []
            if refs.count > maxTracks {
                throw AppError(message: maxTracks)
            }
            let audioIds = refs.compactMap { $0[] as? String }.filter { $0.count <= 200 }
            if audioIds.isEmpty {
                throw AppError(message: )
            }

            var fullIdByKey: [String: String] = [:]
            for id in audioIds {
                fullIdByKey[id.split(separator: ).prefix(2).joined(separator: )] = id
            }

            var fetched: [Track] = []
            var offset = 0
            while offset < audioIds.count {
                let batch = Array(audioIds[offset..<min(offset + batchSize, audioIds.count)])
                let payload = try await call(, [: batch.joined(separator: )])
                for item in Self.items(payload) {
                    let key = Self.int(item[]) ?? 0Self.int(item[]) ?? 0
                    if let track = Self.makeTrack(item, audioId: fullIdByKey[key]) {
                        fetched.append(track)
                    }
                }
                offset += batchSize
            }
            if fetched.isEmpty {
                throw AppError(message: )
            }

            
            var position: [String: Int] = [:]
            for (index, id) in audioIds.enumerated() {
                let key = id.split(separator: ).prefix(2).joined(separator: )
                if position[key] == nil { position[key] = index }
            }
            tracks = fetched.enumerated().sorted { lhs, rhs in
                let left = position[lhs.element.vkKey ?? ] ?? Int.max
                let right = position[rhs.element.vkKey ?? ] ?? Int.max
                return left == right ? lhs.offset < rhs.offset : left < right
            }.map { $0.element }
        }

        if tracks.count > maxTracks {
            throw AppError(message: maxTracks)
        }
        guard !tracks.isEmpty else {
            throw AppError(message: )
        }
        return (name?.isEmpty == false ? String(name!.prefix(120)) : p.id, tracks)
    }

    func fetchTrack(url: String) async throws -> Track {
        guard let r = VKURL.parseTrack(url) else {
            throw AppError(message: )
        }
        referer = url.trimmingCharacters(in: .whitespacesAndNewlines)
        let audioId = r.ownerr.id + (r.key.map { $0 } ?? )
        let payload = try await call(, [: audioId])
        guard let item = Self.items(payload).first, var track = Self.makeTrack(item, audioId: audioId) else {
            throw AppError(message: )
        }
        track.addedManually = true
        return track
    }

    
    func streamInfo(audioId: String) async throws -> (url: URL, format: String) {
        guard audioId.range(of: , options: .regularExpression) != nil else {
            throw AppError(message: )
        }
        let payload = try await call(, [: audioId])
        guard let item = Self.items(payload).first else {
            throw AppError(message: )
        }
        let streams = item[] as? [[String: Any]] ?? []
        for format in [, ] {
            var candidate = streams.first { ($0[] as? String) == format }?[] as? String
            if (candidate ?? ).isEmpty, format ==  { candidate = item[] as? String }
            if let s = candidate?.trimmingCharacters(in: .whitespaces), !s.isEmpty,
               let url = URL(string: s), url.scheme ==  {
                return (url, format)
            }
        }
        if item[] != nil {
            throw AppError(message: )
        }
        throw AppError(message: )
    }

    

    private static func int(_ v: Any?) -> Int? {
        if let i = v as? Int { return i }
        if let n = v as? NSNumber { return n.intValue }
        if let s = v as? String { return Int(s) }
        return nil
    }

    private static func items(_ payload: [String: Any]) -> [[String: Any]] {
        if let arr = payload[] as? [[String: Any]] { return arr }
        if let dict = payload[] as? [String: Any] {
            if let arr = dict[] as? [[String: Any]] { return arr }
            if let arr = dict[] as? [[String: Any]] { return arr }
        }
        return []
    }

    private static func makeTrack(_ item: [String: Any], audioId: String?) -> Track? {
        guard let owner = int(item[]), let id = int(item[]) else { return nil }
        let artist = (item[] as? String ?? ).trimmingCharacters(in: .whitespacesAndNewlines)
        let title = (item[] as? String ?? ).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !artist.isEmpty, !title.isEmpty else { return nil }
        return Track(source: .vk, artist: artist, title: title,
                     duration: max(0, int(item[]) ?? 0),
                     coverURL: cover(from: item),
                     vkAudioId: audioId ?? ownerid)
    }

    private static let coverKeys = [, , , , ,
                                    , , , , ,
                                    , , , , , ,
                                    , , , , , ]

    private static func cover(from item: Any) -> String? {
        var candidates: [String] = []
        func collect(_ value: Any, image: Bool) {
            if let s = value as? String {
                if image { candidates.append(s.trimmingCharacters(in: .whitespaces)) }
                return
            }
            if let arr = value as? [Any] { arr.forEach { collect($0, image: image) }; return }
            guard let dict = value as? [String: Any] else { return }
            for key in coverKeys {
                
                if !image && (key ==  || key == ) { continue }
                if let v = dict[key] { collect(v, image: true) }
            }
            for (key, nested) in dict where !coverKeys.contains(key) && key != 
                && (nested is [String: Any] || nested is [Any]) {
                let marker = [, , , , , ]
                    .contains { key.lowercased().contains($0) }
                collect(nested, image: image || marker)
            }
        }
        collect(item, image: false)
        let trusted = [, , , , ]
        for var value in candidates where value.count <= 2048 {
            if value.hasPrefix() { value =  + value }
            guard let url = URL(string: value), url.scheme == ,
                  let host = url.host?.lowercased(),
                  trusted.contains(where: { host == $0 || host.hasSuffix( + $0) }) else { continue }
            return value
        }
        return nil
    }
}
