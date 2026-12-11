import Foundation
import MediaPlayer
import AVFoundation
import UIKit

/// Biblioteca: músicas do app Música (sem DRM) + arquivos importados pelo usuário.
@MainActor
final class Library: ObservableObject {
    @Published var songs: [Song] = []
    @Published var status = MPMediaLibrary.authorizationStatus()
    @Published var loading = false

    private var items: [String: MPMediaItem] = [:]
    private var artData: [String: Data] = [:]
    private var metaCache: [String: FileMeta] = [:]
    private let artCache = NSCache<NSString, UIImage>()
    static let audioExt: Set<String> = ["mp3", "m4a", "aac", "wav", "aiff", "aif", "flac", "caf", "ogg", "opus"]

    struct FileMeta { var title: String; var artist: String; var album: String; var dur: TimeInterval; var art: Data? }

    func start() async {
        if status == .notDetermined {
            status = await withCheckedContinuation { c in MPMediaLibrary.requestAuthorization { c.resume(returning: $0) } }
        }
        await refresh()
    }

    func refresh() async {
        loading = true; defer { loading = false }
        purgeOldTrash()
        var out: [Song] = []
        var map: [String: MPMediaItem] = [:]

        if status == .authorized {
            for it in MPMediaQuery.songs().items ?? [] {
                guard let u = it.assetURL, !it.isCloudItem, !it.hasProtectedAsset else { continue }
                let id = "lib:\(it.persistentID)"
                map[id] = it
                let year = it.releaseDate.map { Calendar.current.component(.year, from: $0) } ?? 0
                out.append(Song(id: id, title: it.title ?? "?", artist: it.artist ?? "Desconhecido",
                                album: it.albumTitle ?? "Sem álbum", year: year, duration: it.playbackDuration, url: u, source: .library))
            }
        }
        items = map

        let files = (try? FileManager.default.contentsOfDirectory(at: Paths.music, includingPropertiesForKeys: nil)) ?? []
        for f in files where Library.audioExt.contains(f.pathExtension.lowercased()) {
            let name = f.lastPathComponent
            let m: FileMeta
            if let c = metaCache[name] { m = c } else { m = await Library.meta(for: f); metaCache[name] = m }
            let id = "file:\(name)"
            artData[id] = m.art
            out.append(Song(id: id, title: m.title, artist: m.artist, album: m.album, duration: m.dur, url: f, source: .imported))
        }
        out.sort { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        songs = out
    }

    nonisolated static func meta(for url: URL) async -> FileMeta {
        let asset = AVURLAsset(url: url)
        let base = url.deletingPathExtension().lastPathComponent
        let parts = base.components(separatedBy: " - ")
        var title = parts.count > 1 ? parts.dropFirst().joined(separator: " - ") : base
        var artist = parts.count > 1 ? parts[0] : "Desconhecido"
        var album = "Sem álbum"; var art: Data?
        if let md = try? await asset.load(.commonMetadata) {
            for it in md {
                guard let k = it.commonKey else { continue }
                switch k {
                case .commonKeyTitle: if let v = try? await it.load(.stringValue), !v.isEmpty { title = v }
                case .commonKeyArtist: if let v = try? await it.load(.stringValue), !v.isEmpty { artist = v }
                case .commonKeyAlbumName: if let v = try? await it.load(.stringValue), !v.isEmpty { album = v }
                case .commonKeyArtwork: art = try? await it.load(.dataValue)
                default: break
                }
            }
        }
        let dur = (try? await asset.load(.duration).seconds) ?? 0
        return FileMeta(title: title, artist: artist, album: album, dur: dur.isFinite ? dur : 0, art: art)
    }

    // MARK: Importar / lixeira

    @discardableResult
    func importFiles(_ urls: [URL]) async -> Int {
        var n = 0
        for u in urls {
            let scoped = u.startAccessingSecurityScopedResource()
            defer { if scoped { u.stopAccessingSecurityScopedResource() } }
            guard Library.audioExt.contains(u.pathExtension.lowercased()) else { continue }
            let dest = Paths.unique(Paths.music.appendingPathComponent(u.lastPathComponent))
            if (try? FileManager.default.copyItem(at: u, to: dest)) != nil { n += 1 }
        }
        await refresh(); return n
    }

    /// Move um arquivo importado para "Excluído recentemente" (30 dias).
    func moveToTrash(_ s: Song) async {
        guard s.isImported, let u = s.url else { return }
        let dest = Paths.unique(Paths.trash.appendingPathComponent(u.lastPathComponent))
        guard (try? FileManager.default.moveItem(at: u, to: dest)) != nil else { return }
        Store.shared.data.trash.append(TrashItem(key: s.key, fileName: dest.lastPathComponent, date: Date()))
        Store.shared.save()
        await refresh()
    }

    func restore(_ t: TrashItem) async {
        let src = Paths.trash.appendingPathComponent(t.fileName)
        try? FileManager.default.moveItem(at: src, to: Paths.unique(Paths.music.appendingPathComponent(t.fileName)))
        Store.shared.data.trash.removeAll { $0 == t }; Store.shared.save()
        await refresh()
    }

    func deleteForever(_ t: TrashItem) {
        try? FileManager.default.removeItem(at: Paths.trash.appendingPathComponent(t.fileName))
        Store.shared.data.trash.removeAll { $0 == t }
        Store.shared.purge(t.key)
    }

    private func purgeOldTrash() {
        let limit = Date().addingTimeInterval(-30 * 86400)
        for t in Store.shared.data.trash where t.date < limit { deleteForever(t) }
    }

    // MARK: Capas

    /// `px` = lado desejado em pixels (160 miniatura, 400 grade, 800 player).
    func artwork(for s: Song, px: CGFloat) async -> UIImage? {
        let key = "\(s.id)#\(Int(px))" as NSString
        if let c = artCache.object(forKey: key) { return c }
        var img: UIImage?
        if let it = items[s.id] { img = it.artwork?.image(at: CGSize(width: px, height: px)) }
        else if let d = artData[s.id] { img = UIImage(data: d) }
        if let img { artCache.setObject(img, forKey: key) }
        return img
    }
}
