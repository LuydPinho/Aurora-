import SwiftUI

@MainActor
final class Toaster: ObservableObject {
    @Published var text: String?
    func show(_ t: String) {
        text = t
        Task { try? await Task.sleep(nanoseconds: 2_500_000_000); if text == t { text = nil } }
    }
}

extension View {
    func auroraScreen() -> some View { background(AuroraBackground()) }
}

// MARK: - Capa

struct CoverView: View {
    let song: Song
    var size: CGFloat? = nil
    var px: CGFloat = 160
    @EnvironmentObject var library: Library
    @EnvironmentObject var th: ThemeStore
    @State private var image: UIImage?

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay(content)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: th.r((size ?? 120) * 0.22), style: .continuous))
            .task(id: song.id) {
                if song.artworkURL == nil { image = await library.artwork(for: song, px: px) }
            }
    }

    @ViewBuilder private var content: some View {
        ZStack {
            th.accent.opacity(0.18)
            Image(systemName: "music.note").font(.system(size: (size ?? 80) * 0.4)).foregroundColor(th.accent)
            if let url = song.artworkURL {
                AsyncImage(url: url) { p in
                    if let i = p.image { i.resizable().scaledToFill() } else { Color.clear }
                }
            } else if let image {
                Image(uiImage: image).resizable().scaledToFill()
            }
        }
    }
}

// MARK: - Cartões de configuração

struct SCard<Content: View>: View {
    @EnvironmentObject var th: ThemeStore
    let content: Content
    init(@ViewBuilder _ c: () -> Content) { content = c() }
    var body: some View {
        VStack(spacing: 0) { content }
            .padding(.vertical, 6)
            .glassCard(30)
            .padding(.bottom, 14)
    }
}

struct SRow: View {
    @EnvironmentObject var th: ThemeStore
    let icon: String
    let title: String
    var value: String = ""
    var sub: String = ""
    var chevron: Bool = false
    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: icon).font(.system(size: 20)).foregroundColor(th.accent).frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 17, weight: .semibold)).foregroundColor(th.txt)
                if !sub.isEmpty { Text(sub).font(.system(size: 13)).foregroundColor(th.chipText) }
            }
            Spacer()
            if !value.isEmpty { Text(value).font(.system(size: 15)).foregroundColor(th.chipText) }
            if chevron { Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundColor(th.chipText) }
        }
        .padding(.horizontal, 22).padding(.vertical, 16)
        .contentShape(Rectangle())
    }
}

struct SectionTitle: View {
    @EnvironmentObject var th: ThemeStore
    let text: String
    init(_ t: String) { text = t }
    var body: some View {
        Text(text).font(.system(size: 15, weight: .bold)).foregroundColor(th.chipText)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 4).padding(.top, 8).padding(.bottom, 8)
    }
}

// MARK: - Menu de ações de uma música

struct SongMenuItems: View {
    let song: Song
    var playlist: String?
    @Binding var add: Bool
    @Binding var info: Bool
    @Binding var del: Bool
    @EnvironmentObject var store: Store
    @EnvironmentObject var library: Library
    @EnvironmentObject var toast: Toaster

    var body: some View {
        if !song.isOnline {
            Button { add = true } label: { Label("Adicionar à playlist", systemImage: "text.badge.plus") }
        }
        if song.isImported, let u = song.url {
            ShareLink(item: u) { Label("Compartilhar", systemImage: "square.and.arrow.up") }
        } else {
            ShareLink(item: "\(song.title) - \(song.artist)") { Label("Compartilhar", systemImage: "square.and.arrow.up") }
        }
        Button { info = true } label: { Label("Informações", systemImage: "info.circle") }
        if let pl = playlist {
            Button(role: .destructive) { store.remove(song.key, from: pl) } label: { Label("Remover da playlist", systemImage: "minus.circle") }
        }
        if song.isOnline {
            Button { download() } label: { Label("Baixar", systemImage: "arrow.down.circle") }
        } else {
            Button { store.hide(song.key) } label: { Label("Ocultar", systemImage: "eye.slash") }
        }
        if song.isImported {
            Button(role: .destructive) { del = true } label: { Label("Excluir", systemImage: "trash") }
        }
    }

    private func download() {
        guard let r = song.remote else { return }
        toast.show("Baixando…")
        Task {
            do { try await Jamendo.download(r); await library.refresh(); toast.show("Baixada! Está na aba Músicas.") }
            catch { toast.show("Falha ao baixar.") }
        }
    }
}

struct SongSheets: ViewModifier {
    let song: Song
    @Binding var add: Bool
    @Binding var info: Bool
    @Binding var del: Bool
    @EnvironmentObject var library: Library

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $add) { AddToPlaylistSheet(song: song) }
            .sheet(isPresented: $info) { SongInfoSheet(song: song) }
            .confirmationDialog("Mover \"\(song.title)\" para Excluído recentemente? Ela fica lá por 30 dias.",
                                isPresented: $del, titleVisibility: .visible) {
                Button("Excluir", role: .destructive) { Task { await library.moveToTrash(song) } }
                Button("Cancelar", role: .cancel) {}
            }
    }
}

struct AddToPlaylistSheet: View {
    let song: Song
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: Store
    @EnvironmentObject var th: ThemeStore
    @State private var creating = false
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            List {
                Button { creating = true } label: { Label("Nova playlist", systemImage: "plus.circle.fill") }
                ForEach(store.data.playlistNames, id: \.self) { n in
                    Button { store.add([song.key], to: n); dismiss() } label: {
                        HStack { Text(n); Spacer(); Text("\(store.data.playlists[n]?.count ?? 0)").foregroundColor(.secondary) }
                    }
                }
            }
            .navigationTitle("Adicionar à playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fechar") { dismiss() } } }
            .alert("Nova playlist", isPresented: $creating) {
                TextField("Nome", text: $newName)
                Button("Criar") {
                    let n = newName.trimmingCharacters(in: .whitespaces)
                    if !n.isEmpty { store.createPlaylist(n); store.add([song.key], to: n) }
                    newName = ""; dismiss()
                }
                Button("Cancelar", role: .cancel) { newName = "" }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct SongInfoSheet: View {
    let song: Song
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var store: Store

    var body: some View {
        NavigationStack {
            List {
                row("Título", song.title)
                row("Artista", song.artist)
                row("Álbum", store.album(of: song))
                if song.year > 0 { row("Ano", String(song.year)) }
                if song.duration > 0 { row("Duração", fmt(song.duration)) }
                row("Origem", song.isOnline ? "Online (Jamendo)" : (song.isImported ? "Importada" : "Biblioteca do iPhone"))
            }
            .navigationTitle("Informações")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } } }
        }
        .presentationDetents([.medium])
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack { Text(k).foregroundColor(.secondary); Spacer(); Text(v).multilineTextAlignment(.trailing) }
    }
}

// MARK: - Linha de música

struct SongRow: View {
    let song: Song
    var playlist: String? = nil
    var onPlay: () -> Void

    @EnvironmentObject var th: ThemeStore
    @EnvironmentObject var player: PlayerManager
    @State private var add = false
    @State private var info = false
    @State private var del = false

    private var isCurrent: Bool { player.current?.id == song.id }

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 14) {
                CoverView(song: song, size: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title).font(.system(size: 16, weight: .bold))
                        .foregroundColor(isCurrent ? th.accent : th.txt).lineLimit(1)
                    Text(song.artist).font(.system(size: 13)).foregroundColor(th.chipText).lineLimit(1)
                }
                Spacer(minLength: 0)
                if isCurrent {
                    Image(systemName: player.isPlaying ? "waveform" : "pause.fill").foregroundColor(th.accent)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onPlay)

            Menu { SongMenuItems(song: song, playlist: playlist, add: $add, info: $info, del: $del) } label: {
                Image(systemName: "ellipsis").foregroundColor(th.chipText).frame(width: 36, height: 44)
            }
        }
        .contextMenu { SongMenuItems(song: song, playlist: playlist, add: $add, info: $info, del: $del) }
        .modifier(SongSheets(song: song, add: $add, info: $info, del: $del))
    }
}

/// Célula da grade (layout "Grade" da biblioteca).
struct SongCell: View {
    let song: Song
    var onPlay: () -> Void
    @EnvironmentObject var th: ThemeStore
    @EnvironmentObject var player: PlayerManager
    @State private var add = false
    @State private var info = false
    @State private var del = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            CoverView(song: song, size: nil, px: 400)
            Text(song.title).font(.system(size: 15, weight: .bold))
                .foregroundColor(player.current?.id == song.id ? th.accent : th.txt).lineLimit(1)
            Text(song.artist).font(.system(size: 12)).foregroundColor(th.chipText).lineLimit(1)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onPlay)
        .contextMenu { SongMenuItems(song: song, playlist: nil, add: $add, info: $info, del: $del) }
        .modifier(SongSheets(song: song, add: $add, info: $info, del: $del))
    }
}

struct PlayHeader: View {
    let songs: [Song]
    let title: String
    @EnvironmentObject var th: ThemeStore
    @EnvironmentObject var player: PlayerManager

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).foregroundColor(th.chipText)
            HStack(spacing: 12) {
                Button {
                    if let f = songs.first { player.play(songs, start: f, shuffled: false) }
                } label: {
                    Label("Tocar", systemImage: "play.fill").font(.system(size: 16, weight: .bold))
                        .frame(maxWidth: .infinity).padding(.vertical, 14)
                        .background(th.gradient).foregroundColor(th.onAccent)
                        .clipShape(RoundedRectangle(cornerRadius: th.r(26), style: .continuous))
                }
                Button { player.playShuffled(songs) } label: {
                    Label("Aleatório", systemImage: "shuffle").font(.system(size: 16, weight: .bold))
                        .frame(maxWidth: .infinity).padding(.vertical, 14)
                        .glassCard(26).foregroundColor(th.accent)
                }
            }
            .buttonStyle(.plain)
            .disabled(songs.isEmpty)
        }
        .padding(.vertical, 6)
    }
}

// MARK: - Mini player

struct MiniPlayer: View {
    var onTap: () -> Void
    @EnvironmentObject var th: ThemeStore
    @EnvironmentObject var player: PlayerManager

    var body: some View {
        if let s = player.current {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    CoverView(song: s, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.title).font(.system(size: 15, weight: .bold)).foregroundColor(th.txt).lineLimit(1)
                        Text(s.artist).font(.system(size: 12)).foregroundColor(th.chipText).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Button { player.toggle() } label: {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 22)).foregroundColor(th.accent).frame(width: 44, height: 44)
                    }
                    Button { player.next() } label: {
                        Image(systemName: "forward.fill").font(.system(size: 20)).foregroundColor(th.txt).frame(width: 40, height: 44)
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                ProgressView(value: min(player.position, max(player.duration, 1)), total: max(player.duration, 1))
                    .tint(th.accent).padding(.horizontal, 16).padding(.bottom, 8)
            }
            .glassCard(24)
            .padding(.horizontal, 12).padding(.bottom, 6)
            .contentShape(Rectangle())
            .onTapGesture(perform: onTap)
        }
    }
}
