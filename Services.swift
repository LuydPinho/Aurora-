import Foundation

/// Pastas do app dentro do container.
enum Paths {
    static var documents: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }
    static var music: URL { dir(documents.appendingPathComponent("Music")) }
    static var trash: URL { dir(documents.appendingPathComponent("Trash")) }
    private static func dir(_ u: URL) -> URL { try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u }

    static func unique(_ u: URL) -> URL {
        var out = u, n = 1
        let base = u.deletingPathExtension().lastPathComponent, ext = u.pathExtension
        while FileManager.default.fileExists(atPath: out.path) {
            out = u.deletingLastPathComponent().appendingPathComponent("\(base) (\(n))" + (ext.isEmpty ? "" : ".\(ext)")); n += 1
        }
        return out
    }
}

enum Net {
    static func json(_ base: String, _ query: [String: String]) async throws -> Any {
        var c = URLComponents(string: base)!
        c.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        var req = URLRequest(url: c.url!); req.timeoutInterval = 20
        let (d, _) = try await URLSession.shared.data(for: req)
        return try JSONSerialization.jsonObject(with: d)
    }
}

private func num(_ v: Any?) -> Double {
    if let d = v as? Double { return d }
    if let i = v as? Int { return Double(i) }
    if let s = v as? String { return Double(s) ?? 0 }
    return 0
}
private func str(_ v: Any?) -> String { (v as? String) ?? (v.map { "\($0)" } ?? "") }

// MARK: - Jamendo (música livre e licenciada)

enum Jamendo {
    private static func parse(_ o: [String: Any]) -> Remote? {
        guard let name = o["name"] as? String, let stream = o["audio"] as? String else { return nil }
        return Remote(name: name, artist: str(o["artist_name"]), url: str(o["audiodownload"]), stream: stream,
                      album: str(o["album_name"]), year: Int(str(o["releasedate"]).prefix(4)) ?? 0,
                      image: str(o["image"]), dur: num(o["duration"]))
    }

    private static func results(_ path: String, _ q: [String: String]) async throws -> [[String: Any]] {
        var p = q; p["client_id"] = Config.jamendoID; p["format"] = "json"
        let j = try await Net.json("https://api.jamendo.com/v3.0/\(path)", p) as? [String: Any]
        return j?["results"] as? [[String: Any]] ?? []
    }

    static func search(_ q: String) async throws -> [Remote] {
        try await results("tracks/", ["limit": "20", "audiodownload_allowed": "true", "search": q]).compactMap(parse)
    }
    static func popular() async throws -> [Remote] {
        try await results("tracks/", ["limit": "20", "order": "popularity_week", "audiodownload_allowed": "true"]).compactMap(parse)
    }
    struct Album: Identifiable, Hashable { let id: String; let name: String; let image: String }
    static func albums() async throws -> [Album] {
        try await results("albums/", ["limit": "12", "order": "popularity_week"]).map { Album(id: str($0["id"]), name: str($0["name"]), image: str($0["image"])) }
    }
    static func albumTracks(_ id: String) async throws -> [Remote] {
        guard let a = try await results("albums/tracks/", ["id": id]).first else { return [] }
        let tracks = a["tracks"] as? [[String: Any]] ?? []
        return tracks.map {
            Remote(name: str($0["name"]), artist: str(a["artist_name"]), url: str($0["audiodownload"]), stream: str($0["audio"]),
                   album: str(a["name"]), year: Int(str(a["releasedate"]).prefix(4)) ?? 0, image: str(a["image"]), dur: num($0["duration"]))
        }
    }

    /// Baixa a faixa para a pasta de músicas do app. fmt: mp31, mp32, ogg ou flac.
    static func download(_ r: Remote, fmt: String = "mp32") async throws {
        let u = r.url.replacingOccurrences(of: "/(mp31|mp32|ogg|flac)/?$", with: "/\(fmt)/", options: .regularExpression)
        guard let url = URL(string: u) else { throw URLError(.badURL) }
        let (tmp, _) = try await URLSession.shared.download(from: url)
        let ext = fmt == "flac" ? "flac" : (fmt == "ogg" ? "ogg" : "mp3")
        let name = "\(r.artist) - \(r.name).\(ext)".replacingOccurrences(of: "/", with: "_")
        try FileManager.default.moveItem(at: tmp, to: Paths.unique(Paths.music.appendingPathComponent(name)))
    }
}

// MARK: - Letras (lrclib.net)

enum Lyrics {
    struct Line: Hashable, Identifiable { let t: TimeInterval; let text: String; var id: TimeInterval { t } }
    struct Result { var plain: String; var synced: [Line] }

    static func fetch(artist: String, title: String) async -> Result {
        let none = Result(plain: "Letra não encontrada.", synced: [])
        do {
            guard let j = try await Net.json("https://lrclib.net/api/get", ["artist_name": artist, "track_name": title]) as? [String: Any] else { return none }
            let plain = (j["plainLyrics"] as? String) ?? ""
            let synced = parse((j["syncedLyrics"] as? String) ?? "")
            return Result(plain: plain.isEmpty ? none.plain : plain, synced: synced)
        } catch { return none }
    }

    static func parse(_ s: String) -> [Line] {
        guard let re = try? NSRegularExpression(pattern: #"^\[(\d+):(\d+(?:\.\d+)?)\](.*)$"#) else { return [] }
        return s.components(separatedBy: "\n").compactMap { raw in
            let l = raw.trimmingCharacters(in: .whitespaces)
            let ns = l as NSString
            guard let m = re.firstMatch(in: l, range: NSRange(location: 0, length: ns.length)), m.numberOfRanges == 4 else { return nil }
            let mm = Double(ns.substring(with: m.range(at: 1))) ?? 0
            let ss = Double(ns.substring(with: m.range(at: 2))) ?? 0
            return Line(t: mm * 60 + ss, text: ns.substring(with: m.range(at: 3)).trimmingCharacters(in: .whitespaces))
        }
    }
}
