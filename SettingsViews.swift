import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var th: ThemeStore
    @EnvironmentObject var store: Store
    @EnvironmentObject var player: PlayerManager
    @State private var showTimer = false

    private var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.0" }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                SCard {
                    nav { PlayTimeView() } row: { SRow(icon: "clock", title: "Tempo de reprodução", value: fmtH(store.data.playSeconds), chevron: true) }
                    nav { BackupView() } row: { SRow(icon: "icloud.and.arrow.up", title: "Backup e restauração", sub: "Playlists e histórico", chevron: true) }
                }
                SCard {
                    nav { ThemeView() } row: {
                        SRow(icon: "paintpalette", title: "Aparência e temas",
                             value: THEMES.indices.contains(th.theme) ? THEMES[th.theme].name : "Personalizado", chevron: true)
                    }
                    Button { showTimer = true } label: {
                        SRow(icon: "timer", title: "Timer", value: player.sleepEnd == nil ? "Desligado" : "Ligado")
                    }.buttonStyle(.plain)
                }
                SCard {
                    nav { HiddenView() } row: { SRow(icon: "eye.slash", title: "Arquivos ocultos", value: "\(store.data.hidden.count) arquivos", chevron: true) }
                    nav { TrashView() } row: { SRow(icon: "trash", title: "Excluído recentemente", value: "\(store.data.trash.count) arquivo(s)", chevron: true) }
                }
                SCard {
                    nav { AboutView() } row: { SRow(icon: "info.circle", title: "Sobre", value: version, chevron: true) }
                }
            }
            .padding(.horizontal, 16).padding(.top, 8)
        }
        .auroraScreen()
        .navigationTitle("Configurações")
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } } }
        .sheet(isPresented: $showTimer) { TimerSheet().presentationDetents([.medium]) }
    }

    private func nav<D: View, R: View>(@ViewBuilder _ dest: @escaping () -> D, @ViewBuilder row: () -> R) -> some View {
        NavigationLink { dest() } label: { row() }.buttonStyle(.plain)
    }
}

// MARK: - Tempo de reprodução

struct PlayTimeView: View {
    @EnvironmentObject var th: ThemeStore
    @EnvironmentObject var store: Store
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "clock").font(.system(size: 44)).foregroundColor(th.accent)
            Text("Tempo total de reprodução").foregroundColor(th.chipText)
            Text(fmtH(store.data.playSeconds)).font(.system(size: 40, weight: .black)).foregroundColor(th.txt)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .auroraScreen().navigationTitle("Tempo de reprodução").navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Backup

struct BackupView: View {
    @EnvironmentObject var th: ThemeStore
    @EnvironmentObject var store: Store
    @EnvironmentObject var toast: Toaster
    @State private var exportURL: URL?
    @State private var importing = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Text("O backup guarda suas playlists, álbuns editados, itens ocultos e histórico em um arquivo. Salve-o no iCloud Drive ou no app Arquivos e restaure quando quiser.")
                    .foregroundColor(th.chipText).frame(maxWidth: .infinity, alignment: .leading)
                if let u = exportURL {
                    ShareLink(item: u) { action("square.and.arrow.up", "Exportar backup", filled: true) }
                }
                Button { importing = true } label: { action("arrow.down.doc", "Restaurar de um arquivo", filled: false) }
            }
            .padding(20)
        }
        .auroraScreen().navigationTitle("Backup").navigationBarTitleDisplayMode(.inline)
        .onAppear { exportURL = store.exportData() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { r in
            if case .success(let u) = r { toast.show(store.restore(from: u) ? "Backup restaurado" : "Arquivo inválido") }
        }
    }

    @ViewBuilder private func action(_ icon: String, _ text: String, filled: Bool) -> some View {
        Label(text, systemImage: icon).font(.system(size: 17, weight: .bold)).frame(maxWidth: .infinity).padding(.vertical, 16)
            .foregroundColor(filled ? th.onAccent : th.accent)
            .background(filled ? AnyShapeStyle(th.gradient) : AnyShapeStyle(th.chip))
            .clipShape(RoundedRectangle(cornerRadius: th.r(26), style: .continuous))
    }
}

// MARK: - Aparência

struct ThemeView: View {
    @EnvironmentObject var th: ThemeStore

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                SectionTitle("Tema")
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 14) {
                    ForEach(THEMES.indices, id: \.self) { i in
                        Button { th.theme = i } label: {
                            VStack(spacing: 6) {
                                Circle().fill(LinearGradient(colors: [THEMES[i].a, THEMES[i].b], startPoint: .topLeading, endPoint: .bottomTrailing))
                                    .frame(width: 56, height: 56)
                                    .overlay(Image(systemName: "checkmark").foregroundColor(.white).opacity(th.theme == i ? 1 : 0))
                                Text(THEMES[i].name).font(.system(size: 12)).foregroundColor(th.txt).lineLimit(1)
                            }
                        }.buttonStyle(.plain)
                    }
                }
                SectionTitle("Cor personalizada")
                Slider(value: Binding(get: { th.hue }, set: { th.hue = $0; th.theme = -1 }), in: 0...360).tint(th.accent)
                    .padding(.horizontal, 4)

                SectionTitle("Modo")
                Picker("Modo", selection: $th.mode) { Text("Escuro").tag(0); Text("Claro").tag(1); Text("Sistema").tag(2) }
                    .pickerStyle(.segmented)

                SCard {
                    toggle("Preto puro (AMOLED)", $th.amoled).disabled(!th.dark)
                    toggle("Efeito vidro", $th.glass)
                    toggle("Fundo aurora animado", $th.anim)
                    toggle("Capa em vinil giratório", $th.vinyl)
                }.padding(.top, 14)

                SectionTitle("Brilho do fundo")
                Slider(value: $th.glow, in: 0...1).tint(th.accent).padding(.horizontal, 4)

                SectionTitle("Cantos")
                Picker("Cantos", selection: $th.round) { Text("Discreto").tag(0); Text("Normal").tag(1); Text("Arredondado").tag(2) }
                    .pickerStyle(.segmented)

                SectionTitle("Layout da biblioteca")
                Picker("Layout", selection: $th.layout) { Text("Lista").tag(0); Text("Grade").tag(1) }
                    .pickerStyle(.segmented)
            }
            .padding(.horizontal, 20).padding(.bottom, 30)
        }
        .auroraScreen().navigationTitle("Aparência").navigationBarTitleDisplayMode(.inline)
    }

    private func toggle(_ t: String, _ b: Binding<Bool>) -> some View {
        Toggle(t, isOn: b).tint(th.accent).foregroundColor(th.txt).font(.system(size: 17, weight: .semibold))
            .padding(.horizontal, 22).padding(.vertical, 10)
    }
}

// MARK: - Ocultos e lixeira

struct HiddenView: View {
    @EnvironmentObject var th: ThemeStore
    @EnvironmentObject var store: Store
    var body: some View {
        List {
            if store.data.hidden.isEmpty { Text("Nenhum arquivo oculto.").foregroundColor(th.chipText).listRowBackground(Color.clear) }
            ForEach(store.data.hidden, id: \.self) { k in
                HStack {
                    Text(k.replacingOccurrences(of: "|", with: " - ")).foregroundColor(th.txt).lineLimit(1)
                    Spacer()
                    Button("Mostrar") { store.unhide(k) }.buttonStyle(.borderless).foregroundColor(th.accent)
                }.listRowBackground(Color.clear)
            }
        }
        .listStyle(.plain).scrollContentBackground(.hidden)
        .auroraScreen().navigationTitle("Arquivos ocultos").navigationBarTitleDisplayMode(.inline)
    }
}

struct TrashView: View {
    @EnvironmentObject var th: ThemeStore
    @EnvironmentObject var store: Store
    @EnvironmentObject var library: Library

    private func daysLeft(_ t: TrashItem) -> Int { max(0, 30 - Int(Date().timeIntervalSince(t.date) / 86400)) }

    var body: some View {
        List {
            Text("Os arquivos ficam aqui por 30 dias e depois são apagados de vez.").font(.footnote).foregroundColor(th.chipText).listRowBackground(Color.clear)
            ForEach(store.data.trash) { t in
                VStack(alignment: .leading, spacing: 8) {
                    Text(t.key.replacingOccurrences(of: "|", with: " - ")).foregroundColor(th.txt).lineLimit(1)
                    Text("\(daysLeft(t)) dia(s) restantes").font(.caption).foregroundColor(th.chipText)
                    HStack(spacing: 20) {
                        Button("Restaurar") { Task { await library.restore(t) } }.foregroundColor(th.accent)
                        Button("Excluir", role: .destructive) { library.deleteForever(t) }
                    }.buttonStyle(.borderless)
                }.listRowBackground(Color.clear)
            }
        }
        .listStyle(.plain).scrollContentBackground(.hidden)
        .auroraScreen().navigationTitle("Excluído recentemente").navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Sobre

struct AboutView: View {
    @EnvironmentObject var th: ThemeStore
    @State private var licenses = false
    private var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.0" }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                VStack(spacing: 22) {
                    ZStack {
                        Circle().fill(th.gradient).frame(width: 110, height: 110)
                        Image("Mascot").resizable().scaledToFit().frame(width: 84, height: 84)
                    }
                    Image("Logo").renderingMode(.template).resizable().scaledToFit()
                        .frame(maxWidth: 220).foregroundColor(th.txt)
                    Text("Versão \(version)").font(.system(size: 18)).foregroundColor(th.chipText)
                }
                .padding(.vertical, 36)

                SCard {
                    ShareLink(item: Config.shareText) { SRow(icon: "square.and.arrow.up", title: "Compartilhar AURORA") }.buttonStyle(.plain)
                    Button { licenses = true } label: { SRow(icon: "checkmark.seal", title: "Licenças de código aberto") }.buttonStyle(.plain)
                }
                SCard {
                    SRow(icon: "person.fill", title: "Desenvolvedor", value: Config.developerName)
                    if let u = URL(string: Config.instagramURL) {
                        Link(destination: u) { SRow(icon: "link", title: "Instagram", value: Config.instagramHandle, chevron: true) }.buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .auroraScreen().navigationTitle("Sobre AURORA").navigationBarTitleDisplayMode(.inline)
        .alert("Licenças de código aberto", isPresented: $licenses) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("O AURORA usa apenas frameworks da Apple (SwiftUI, AVFoundation, MediaPlayer). Músicas online: Jamendo, sob licenças Creative Commons. Letras: lrclib.net.")
        }
    }
}
