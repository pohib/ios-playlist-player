import Foundation

/// Сопоставление треков по исполнителю и названию (регистр, ё/е, скобки и feat. не мешают)
enum TrackMatcher {
    static func fold(_ s: String) -> String {
        let lowered = s.lowercased().replacingOccurrences(of: "ё", with: "е")
        let plain = lowered.folding(options: [.diacriticInsensitive, .widthInsensitive], locale: nil)
        return String(String.UnicodeScalarView(plain.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }))
    }

    private static func stripFeat(_ s: String) -> String {
        s.replacingOccurrences(of: #"(?i)\s(feat|ft)\.?\s.*$"#, with: "", options: .regularExpression)
    }

    /// Название без (скобок), [скобок] и хвоста feat.
    static func relaxedTitle(_ s: String) -> String {
        let noBrackets = s.replacingOccurrences(of: #"[\(\[][^\)\]]*[\)\]]"#, with: " ", options: .regularExpression)
        return fold(stripFeat(noBrackets))
    }

    /// Первый исполнитель из «A, B & C feat. D»
    static func primaryArtist(_ s: String) -> String {
        let first = s.components(separatedBy: CharacterSet(charactersIn: ",&;/")).first ?? s
        return fold(stripFeat(first))
    }

    static func strictKey(artist: String, title: String) -> String { fold(artist) + "|" + fold(title) }
    static func relaxedKey(artist: String, title: String) -> String { primaryArtist(artist) + "|" + relaxedTitle(title) }

    /// Длительности совпадают с допуском; 0 означает «неизвестно»
    static func close(_ a: Int, _ b: Double, tolerance: Int) -> Bool {
        a == 0 || b <= 0 || abs(Double(a) - b) <= Double(tolerance)
    }

    /// «Artist - Title.mp3» -> (artist, title)
    static func fromFilename(_ url: URL) -> (artist: String, title: String) {
        let name = url.deletingPathExtension().lastPathComponent
        let parts = name.components(separatedBy: " - ")
        if parts.count >= 2 {
            return (parts[0].trimmingCharacters(in: .whitespaces),
                    parts.dropFirst().joined(separator: " - ").trimmingCharacters(in: .whitespaces))
        }
        return ("", name)
    }
}
