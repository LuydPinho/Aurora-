import Foundation
import SwiftUI

struct Remote: Hashable, Identifiable {
    var id: String { stream }
    let name: String
    let artist: String
    let url: String       // endpoint de download
    let stream: String    // endpoint de streaming
    var album: String = ""
    var year: Int = 0
    var image: String = ""
    var dur: TimeInterval = 0
}

struct Song: Identifiable, Hashable {
    enum Source: String { case library, imported, online }

    let id: String
    var title: String
    var artist: String
    var album: String
    var year: Int = 0
    var duration: TimeInterval = 0
    var url: URL?
    var source: Source
    var artworkURL: URL? = nil
    var remote: Remote? = nil

    /// Chave estável usada em playlists, ocultos, etc. (igual ao app Android).
    var key: String { "\(artist)|\(title)" }
    var fileName: String { "\(artist) - \(title).mp3".replacingOccurrences(of: "/", with: "_") }
    var isImported: Bool { source == .imported }
    var isOnline: Bool { source == .online }
}

extension Remote {
    var asSong: Song {
        Song(id: "remote:\(stream)", title: name, artist: artist,
             album: album.isEmpty ? "Jamendo" : album, year: year, duration: dur,
             url: URL(string: stream), source: .online,
             artworkURL: image.isEmpty ? nil : URL(string: image), remote: self)
    }
}

struct TrashItem: Codable, Hashable, Identifiable {
    var id: String { fileName }
    let key: String
    let fileName: String
    let date: Date
}

struct StoreData: Codable {
    var playlistNames: [String] = []
    var playlists: [String: [String]] = [:]
    var albumOv: [String: String] = [:]
    var hidden: [String] = []
    var recent: [String] = []
    var plays: [String: Int] = [:]
    var trash: [TrashItem] = []
    var playSeconds: Double = 0
}

/// Estado persistente do usuário (equivalente ao `Store` do Android).
final class Store: ObservableObject {
    static let shared = Store()
    @Published var data = StoreData()

    private var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("state.json")
    }

    init() { load() }

    func load() {
        guard let d = try? Data(contentsOf: fileURL), let s = try? JSONDecoder().decode(StoreData.self, from: d) else { return }
        data = s
    }
    func save() { if let d = try? JSONEncoder().encode(data) { try? d.write(to: fileURL, options: .atomic) } }
    func exportData() -> URL? {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("aurora-backup.json")
        guard let d = try? JSONEncoder().encode(data) else { return nil }
        try? d.write(to: u, options: .atomic); return u
    }
    func restore(from url: URL) -> Bool {
        let scoped = url.startAccessingSecurityScopedResource(); defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let d = try? Data(contentsOf: url), let s = try? JSONDecoder().decode(StoreData.self, from: d) else { return false }
        data = s; save(); return true
    }

    // Reprodução
    func played(_ key: String) {
        data.recent.removeAll { $0 == key }
        data.recent.insert(key, at: 0)
        if data.recent.count > 50 { data.recent.removeLast(data.recent.count - 50) }
        data.plays[key, default: 0] += 1
        save()
    }
    func addPlayTime(_ s: Double) { data.playSeconds += s }

    // Playlists
    func createPlaylist(_ name: String) {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, data.playlists[n] == nil else { return }
        data.playlistNames.append(n); data.playlists[n] = []; save()
    }
    func deletePlaylist(_ name: String) { data.playlistNames.removeAll { $0 == name }; data.playlists[name] = nil; save() }
    func add(_ keys: [String], to name: String) {
        var l = data.playlists[name] ?? []
        for k in keys where !l.contains(k) { l.append(k) }
        data.playlists[name] = l
        if !data.playlistNames.contains(name) { data.playlistNames.append(name) }
        save()
    }
    func remove(_ key: String, from name: String) { data.playlists[name]?.removeAll { $0 == key }; save() }

    // Ocultar / editar
    func hide(_ key: String) { if !data.hidden.contains(key) { data.hidden.append(key); save() } }
    func unhide(_ key: String) { data.hidden.removeAll { $0 == key }; save() }
    func album(of s: Song) -> String { data.albumOv[s.key] ?? s.album }
    func setAlbum(_ a: String, for s: Song) { data.albumOv[s.key] = a; save() }
    func purge(_ key: String) {
        for n in data.playlistNames { data.playlists[n]?.removeAll { $0 == key } }
        data.albumOv[key] = nil; data.hidden.removeAll { $0 == key }; save()
    }
}

func fmt(_ t: TimeInterval) -> String {
    guard t.isFinite, t > 0 else { return "0:00" }
    let s = Int(t); return String(format: "%d:%02d", s / 60, s % 60)
}
func fmtH(_ t: TimeInterval) -> String {
    let s = Int(t), h = s / 3600, m = (s % 3600) / 60
    return h > 0 ? "\(h) h \(m) min" : "\(m) min"
}
