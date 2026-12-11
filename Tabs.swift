import SwiftUI
import UniformTypeIdentifiers

// MARK: - Raiz

struct RootView: View {
    @EnvironmentObject var th: ThemeStore
    @EnvironmentObject var player: PlayerManager
    @EnvironmentObject var library: Library
    @EnvironmentObject var toast: Toaster
    @Environment(\.colorScheme) private var scheme

    @State private var section = 0
    @State private var showPlayer = false
    @State private var showSettings = false
    @State private var importing = false
    @State private var searching = false
    @State private var query = ""

    private let sections = ["Músicas", "Playlists", "Álbuns", "Artistas", "Online"]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                header
                chips
                content
            }
            .auroraScreen()
            .toolbar(.hidden, for: .navigationBar)
        }
        .safeAreaInset(edge: .bottom) { MiniPlayer { showPlayer = true } }
        .overlay(alignment: .top) { toastView }
        .sheet(isPresented: $showPlayer) { PlayerView() }
        .sheet(isPresented: $showSettings) { NavigationStack { SettingsView() } }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result {
                Task {
                    let n = await library.importFiles(urls)
                    toast.show(n > 0 ? "\(n) música(s) importada(s)" : "Nenhum áudio compatível")
                }
            }
        }
        .task { player.attach(library); await library.start() }
        .onAppear { th.systemDark = (scheme == .dark) }
        .onChange(of: scheme) { new in th.systemDark = (new == .dark) }
    }

    @ViewBuilder private var content: some View {
        switch section {
        case 0: SongsTab(query: $query, searching: searching, onImport: { importing = true })
        case 1: PlaylistsTab()
        case 2: AlbumsTab()
        case 3: ArtistsTab()
        default: OnlineTab()
        }
    }

    private var header: some View {
        HStack(spacing: 6) {
            Image("Logo").renderingMode(.template).resizable().scaledToFit()
                .frame(height: 26).foregroundColor(th.txt)
            Spacer()
            if section == 0 {
                iconButton("magnifyingglass") { searching.toggle(); if !searching { query = "" } }
            }
            iconButton("plus") { importing = true }
            iconButton("gearshape") { showSettings = true }
        }
        .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 10)
    }

    private func iconButton(_ name: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).font(.system(size: 20, weight: .semibold)).foregroundColor(th.txt).frame(width: 40, height: 40)
        }
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(sections.indices, id: \.self) { i in
                    Button { section = i } label: {
                        Text(sections[i]).font(.system(size: 15, weight: .bold))
                            .padding(.horizontal, 18).padding(.vertical, 10)
                            .foregroundColor(section == i ? th.onAccent : th.txt)
                            .background(section == i ? AnyShapeStyle(th.gradient) : AnyShapeStyle(th.chip))
                            .clipShape(Capsule())
                    }
                }
            }
            .padding(.horizontal, 20)
        }
        .padding(.bottom, 8)
    }

    @ViewBuilder private var toastView: some View {
        if let t = toast.text {
            Text(t).font(.system(size: 14, weight: .semibold)).foregroundColor(th.txt)
                .padding(.horizontal, 18).padding(.vertical, 12)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(th.accent.opacity(0.3)))
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}

// MARK: - Helpers de dados

extension Library {
    func visible(_ hidden: [String]) -> [Song] { songs.filter { !hidden.contains($0.key) } }
    func byKey() -> [String: Song] { Dictionary(songs.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a }) }
}

// MARK: - Músicas

struct SongsTab: View {
    @Binding var query: String
    var searching: Bool
    var onImport: () -> Void

    @EnvironmentObject var th: ThemeStore
    @EnvironmentObject var player: PlayerManager
    @EnvironmentObject var library: Library
    @EnvironmentObject var store: Store

    private var songs: [Song] {
        let v = library.visible(store.data.hidden)
        guard !query.isEmpty else { return v }
        return v.filter {
            $0.title.localizedCaseInsensitiveContains(query) || $0.artist.localizedCaseInsensitiveContains(query)
                || $0.album.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if searching {
                TextField("Pesquisar no iPhone", text: $query)
                    .padding(14).glassCard(26).padding(.horizontal, 16).padding(.bottom, 8)
                    .autocorrectionDisabled()
            }
            if library.songs.isEmpty && !library.loading {
                emptyState
            } else if th.layout == 1 {
                grid
            } else {
                list
            }
        }
    }

    private var list: some View {
        List {
            PlayHeader(songs: songs, title: "\(songs.count) músicas")
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
            ForEach(songs) { s in
                SongRow(song: s) { player.play(songs, start: s) }
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
        }
        .listStyle(.plain).scrollContentBackground(.hidden)
    }

    private var grid: some View {
        ScrollView {
            PlayHeader(songs: songs, title: "\(songs.count) músicas").padding(.horizontal, 20)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 18) {
                ForEach(songs) { s in SongCell(song: s) { player.play(songs, start: s) } }
            }
            .padding(.horizontal, 20).padding(.bottom, 20)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "music.note.list").font(.system(size: 54)).foregroundColor(th.accent)
            Text("Nenhuma música por aqui").font(.system(size: 22, weight: .bold)).foregroundColor(th.txt)
            Text(library.status == .authorized
                 ? "Importe arquivos de áudio do app Arquivos ou baixe músicas livres na aba Online."
                 : "Permita o acesso à biblioteca de música nos Ajustes do iPhone, importe arquivos ou use a aba Online.")
                .multilineTextAlignment(.center).foregroundColor(th.chipText).padding(.horizontal, 30)
            Button(action: onImport) {
                Label("Importar arquivos", systemImage: "square.and.arrow.down").font(.system(size: 16, weight: .bold))
                    .padding(.horizontal, 24).padding(.vertical, 14).background(th.gradient).foregroundColor(th.onAccent).clipShape(Capsule())
            }
            if library.status == .denied {
                Button("Abrir Ajustes do iPhone") {
                    if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) }
                }.foregroundColor(th.accent)
            }
            Spacer()
        }
    }
}

// MARK: - Lista genérica (playlist, álbum, artista…)

struct SongListScreen: View {
    let title: String
    var playlist: String? = nil
    var fixed: [Song] = []

    @EnvironmentObject var th: ThemeStore
    @EnvironmentObject var player: PlayerManager
    @EnvironmentObject var library: Library
    @EnvironmentObject var store: Store
    @State private var picking = false

    private var songs: [Song] {
        if let p = playlist {
            let d = library.byKey()
            return (store.data.playlists[p] ?? []).compactMap { d[$0] }
        }
        return fixed
    }

    var body: some View {
        List {
            PlayHeader(songs: songs, title: "\(songs.count) músicas")
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
            if playlist != nil {
                Button { picking = true } label: { Label("Adicionar músicas", systemImage: "plus.circle.fill").foregroundColor(th.accent) }
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
            ForEach(songs) { s in
                SongRow(song: s, playlist: playlist) { player.play(songs, start: s) }
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
        }
        .listStyle(.plain).scrollContentBackground(.hidden)
        .auroraScreen()
        .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $picking) { if let p = playlist { PickSongsSheet(playlist: p) } }
    }
}

struct PickSongsSheet: View {
    let playlist: String
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var library: Library
    @EnvironmentObject var store: Store
    @EnvironmentObject var th: ThemeStore
    @State private var sel: Set<String> = []

    var body: some View {
        NavigationStack {
            List(library.visible(store.data.hidden)) { s in
                Button {
                    if sel.contains(s.key) { sel.remove(s.key) } else { sel.insert(s.key) }
                } label: {
                    HStack(spacing: 12) {
                        CoverView(song: s, size: 40)
                        VStack(alignment: .leading) { Text(s.title).lineLimit(1); Text(s.artist).font(.caption).foregroundColor(.secondary).lineLimit(1) }
                        Spacer()
                        Image(systemName: sel.contains(s.key) ? "checkmark.circle.fill" : "circle").foregroundColor(th.accent)
                    }
                }
                .buttonStyle(.plain)
            }
            .listStyle(.plain)
            .navigationTitle("Adicionar músicas").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { store.add(sel.sorted(), to: playlist); dismiss() }.disabled(sel.isEmpty)
                }
            }
        }
    }
}

// MARK: - Playlists

struct PlaylistsTab: View {
    @EnvironmentObject var th: ThemeStore
    @EnvironmentObject var library: Library
    @EnvironmentObject var store: Store
    @State private var creating = false
    @State private var newName = ""

    private var recent: [Song] { let d = library.byKey(); return store.data.recent.compactMap { d[$0] } }
    private var top: [Song] {
        let d = library.byKey()
        return store.data.plays.sorted { $0.value > $1.value }.prefix(50).compactMap { d[$0.key] }
    }

    var body: some View {
        List {
            Button { creating = true } label: { Label("Nova playlist", systemImage: "plus.circle.fill").foregroundColor(th.accent).font(.system(size: 17, weight: .bold)) }
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
            link("clock.fill", "Recentemente tocado", recent.count) { SongListScreen(title: "Recentemente tocado", fixed: recent) }
            link("flame.fill", "Mais tocado", top.count) { SongListScreen(title: "Mais tocado", fixed: top) }
            ForEach(store.data.playlistNames, id: \.self) { n in
                link("music.note.list", n, store.data.playlists[n]?.count ?? 0) { SongListScreen(title: n, playlist: n) }
                    .swipeActions {
                        Button(role: .destructive) { store.deletePlaylist(n) } label: { Label("Excluir", systemImage: "trash") }
                    }
            }
        }
        .listStyle(.plain).scrollContentBackground(.hidden)
        .alert("Nova playlist", isPresented: $creating) {
            TextField("Nome", text: $newName)
            Button("Criar") { store.createPlaylist(newName); newName = "" }
            Button("Cancelar", role: .cancel) { newName = "" }
        }
    }

    private func link<D: View>(_ icon: String, _ name: String, _ count: Int, @ViewBuilder dest: @escaping () -> D) -> some View {
        NavigationLink { dest() } label: {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.system(size: 22)).foregroundColor(th.onAccent)
                    .frame(width: 52, height: 52).background(th.gradient)
                    .clipShape(RoundedRectangle(cornerRadius: th.r(14), style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.system(size: 17, weight: .bold)).foregroundColor(th.txt)
                    Text("\(count) músicas").font(.system(size: 13)).foregroundColor(th.chipText)
                }
            }
        }
        .listRowBackground(Color.clear).listRowSeparator(.hidden)
    }
}

// MARK: - Álbuns e Artistas

struct SongGroup: Identifiable { let name: String; let songs: [Song]; var id: String { name } }

struct AlbumsTab: View {
    @EnvironmentObject var th: ThemeStore
    @EnvironmentObject var library: Library
    @EnvironmentObject var store: Store

    private var groups: [SongGroup] {
        let d = Dictionary(grouping: library.visible(store.data.hidden), by: { store.album(of: $0) })
        return d.map { SongGroup(name: $0.key, songs: $0.value) }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 18) {
                ForEach(groups) { g in
                    NavigationLink { SongListScreen(title: g.name, fixed: g.songs) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            CoverView(song: g.songs[0], size: nil, px: 400)
                            Text(g.name).font(.system(size: 15, weight: .bold)).foregroundColor(th.txt).lineLimit(1)
                            Text("\(g.songs.count) músicas").font(.system(size: 12)).foregroundColor(th.chipText)
                        }
                    }
                }
            }
            .padding(.horizontal, 20).padding(.bottom, 20)
        }
    }
}

struct ArtistsTab: View {
    @EnvironmentObject var th: ThemeStore
    @EnvironmentObject var library: Library
    @EnvironmentObject var store: Store

    private var groups: [SongGroup] {
        let d = Dictionary(grouping: library.visible(store.data.hidden), by: { $0.artist })
        return d.map { SongGroup(name: $0.key, songs: $0.value) }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    var body: some View {
        List(groups) { g in
            NavigationLink { SongListScreen(title: g.name, fixed: g.songs) } label: {
                HStack(spacing: 14) {
                    Text(String(g.name.prefix(1)).uppercased()).font(.system(size: 22, weight: .black)).foregroundColor(th.onAccent)
                        .frame(width: 52, height: 52).background(th.gradient).clipShape(Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(g.name).font(.system(size: 17, weight: .bold)).foregroundColor(th.txt).lineLimit(1)
                        Text("\(g.songs.count) músicas").font(.system(size: 13)).foregroundColor(th.chipText)
                    }
                }
            }
            .listRowBackground(Color.clear).listRowSeparator(.hidden)
        }
        .listStyle(.plain).scrollContentBackground(.hidden)
    }
}

// MARK: - Online (Jamendo: música livre e licenciada)

struct OnlineTab: View {
    @EnvironmentObject var th: ThemeStore
    @EnvironmentObject var player: PlayerManager

    @State private var q = ""
    @State private var found: [Remote]?
    @State private var popular: [Remote] = []
    @State private var albums: [Jamendo.Album] = []
    @State private var info = ""
    @State private var loading = false

    var body: some View {
        List {
            HStack {
                Image(systemName: "magnifyingglass").foregroundColor(th.chipText)
                TextField("Pesquisar músicas", text: $q).submitLabel(.search).autocorrectionDisabled().onSubmit { Task { await search() } }
                if !q.isEmpty { Button { q = ""; found = nil; info = "" } label: { Image(systemName: "xmark.circle.fill").foregroundColor(th.chipText) } }
            }
            .padding(14).glassCard(26)
            .listRowBackground(Color.clear).listRowSeparator(.hidden)

            if loading { ProgressView().frame(maxWidth: .infinity).listRowBackground(Color.clear).listRowSeparator(.hidden) }
            if !info.isEmpty { Text(info).foregroundColor(th.chipText).listRowBackground(Color.clear).listRowSeparator(.hidden) }

            if let f = found {
                tracks(f)
            } else {
                Text("Mixes de músicas").font(.system(size: 20, weight: .bold)).foregroundColor(th.txt)
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
                tracks(popular)
                if !albums.isEmpty {
                    Text("Álbuns em alta").font(.system(size: 20, weight: .bold)).foregroundColor(th.txt)
                        .listRowBackground(Color.clear).listRowSeparator(.hidden)
                    albumShelf.listRowBackground(Color.clear).listRowSeparator(.hidden)
                }
            }

            Text("Músicas livres do Jamendo (Creative Commons). Respeite a licença de cada faixa. Baixe só conteúdo seu, livre ou onde a lei do seu país permitir.")
                .font(.system(size: 12)).foregroundColor(th.chipText)
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
        }
        .listStyle(.plain).scrollContentBackground(.hidden)
        .task { await loadHome() }
    }

    @ViewBuilder private func tracks(_ list: [Remote]) -> some View {
        let songs = list.map { $0.asSong }
        ForEach(songs) { s in
            SongRow(song: s) { player.play(songs, start: s) }
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
        }
    }

    private var albumShelf: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
                ForEach(albums) { a in
                    NavigationLink { OnlineAlbumScreen(album: a) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            AsyncImage(url: URL(string: a.image)) { p in
                                if let i = p.image { i.resizable().scaledToFill() } else { th.accent.opacity(0.2) }
                            }
                            .frame(width: 130, height: 130)
                            .clipShape(RoundedRectangle(cornerRadius: th.r(22), style: .continuous))
                            Text(a.name).font(.system(size: 14, weight: .bold)).foregroundColor(th.txt).lineLimit(1).frame(width: 130, alignment: .leading)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func loadHome() async {
        guard popular.isEmpty else { return }
        loading = true; defer { loading = false }
        do { popular = try await Jamendo.popular(); albums = (try? await Jamendo.albums()) ?? [] }
        catch { info = "Sem conexão com o catálogo online." }
    }

    private func search() async {
        let t = q.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        loading = true; info = ""; defer { loading = false }
        do { let r = try await Jamendo.search(t); found = r; info = r.isEmpty ? "Nada encontrado." : "" }
        catch { info = "Erro na busca. Verifique a conexão." }
    }
}

struct OnlineAlbumScreen: View {
    let album: Jamendo.Album
    @EnvironmentObject var th: ThemeStore
    @EnvironmentObject var player: PlayerManager
    @State private var tracks: [Song] = []
    @State private var loading = true

    var body: some View {
        List {
            PlayHeader(songs: tracks, title: loading ? "Carregando…" : "\(tracks.count) músicas")
                .listRowBackground(Color.clear).listRowSeparator(.hidden)
            ForEach(tracks) { s in
                SongRow(song: s) { player.play(tracks, start: s) }
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
            }
        }
        .listStyle(.plain).scrollContentBackground(.hidden)
        .auroraScreen()
        .navigationTitle(album.name).navigationBarTitleDisplayMode(.inline)
        .task {
            tracks = ((try? await Jamendo.albumTracks(album.id)) ?? []).map { $0.asSong }
            loading = false
        }
    }
}
