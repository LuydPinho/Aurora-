import SwiftUI

struct PlayerView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var th: ThemeStore
    @EnvironmentObject var player: PlayerManager

    @State private var showLyrics = false
    @State private var lyrics: Lyrics.Result?
    @State private var dragging = false
    @State private var dragValue: Double = 0
    @State private var showTimer = false

    var body: some View {
        ZStack {
            AuroraBackground()
            if let s = player.current {
                VStack(spacing: 18) {
                    topBar
                    artArea(s)
                    titleBlock(s)
                    seekBar
                    controls
                    bottomBar(s)
                }
                .padding(.horizontal, 26).padding(.bottom, 12)
            } else {
                Text("Nada tocando").foregroundColor(th.chipText)
            }
        }
        .sheet(isPresented: $showTimer) { TimerSheet().presentationDetents([.medium]) }
        .task(id: player.current?.id) {
            lyrics = nil
            if showLyrics { await loadLyrics() }
        }
        .onChange(of: showLyrics) { on in
            if on && lyrics == nil { Task { await loadLyrics() } }
        }
    }

    // MARK: Partes

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.down").font(.system(size: 20, weight: .bold)).foregroundColor(th.txt).frame(width: 44, height: 44)
            }
            Spacer()
            Text("TOCANDO AGORA").font(.system(size: 12, weight: .bold)).tracking(3).foregroundColor(th.olive)
            Spacer()
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.top, 8)
    }

    @ViewBuilder private func artArea(_ s: Song) -> some View {
        Group {
            if showLyrics { lyricsPanel } else { cover(s) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private func cover(_ s: Song) -> some View {
        if th.vinyl {
            TimelineView(.animation(minimumInterval: 1 / 30, paused: !player.isPlaying)) { ctx in
                ZStack {
                    Circle().fill(Color.black)
                    CoverView(song: s, size: nil, px: 800).clipShape(Circle()).padding(34)
                    Circle().fill(th.bg).frame(width: 26, height: 26)
                }
                .rotationEffect(.degrees(ctx.date.timeIntervalSinceReferenceDate * 36))
                .shadow(color: th.accent.opacity(th.glow * 0.5), radius: 30)
            }
            .aspectRatio(1, contentMode: .fit)
        } else {
            CoverView(song: s, size: nil, px: 800)
                .shadow(color: th.accent.opacity(th.glow * 0.5), radius: 30)
                .scaleEffect(player.isPlaying ? 1 : 0.92)
                .animation(.spring(response: 0.4, dampingFraction: 0.7), value: player.isPlaying)
        }
    }

    private func titleBlock(_ s: Song) -> some View {
        VStack(spacing: 4) {
            Text(s.title).font(.system(size: 26, weight: .black)).foregroundColor(th.txt).lineLimit(1).minimumScaleFactor(0.7)
            Text(s.artist).font(.system(size: 17)).foregroundColor(th.olive).lineLimit(1)
        }
    }

    private var seekBar: some View {
        let shown = dragging ? dragValue : player.position
        return VStack(spacing: 2) {
            Slider(value: Binding(get: { shown }, set: { dragValue = $0 }),
                   in: 0...max(player.duration, 1)) { editing in
                if editing { dragValue = player.position }
                dragging = editing
                if !editing { player.seek(dragValue) }
            }
            .tint(th.accent)
            HStack {
                Text(fmt(shown))
                Spacer()
                Text("-" + fmt(max(player.duration - shown, 0)))
            }
            .font(.system(size: 13)).foregroundColor(th.chipText)
        }
    }

    private var controls: some View {
        HStack {
            Button { player.shuffle.toggle() } label: {
                Image(systemName: "shuffle").font(.system(size: 22)).foregroundColor(player.shuffle ? th.accent : th.chipText)
            }
            Spacer()
            Button { player.previous() } label: { Image(systemName: "backward.fill").font(.system(size: 30)).foregroundColor(th.txt) }
            Spacer()
            Button { player.toggle() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 32)).foregroundColor(th.onAccent)
                    .frame(width: 76, height: 76).background(th.gradient).clipShape(Circle())
                    .shadow(color: th.accent.opacity(0.5), radius: 14)
            }
            Spacer()
            Button { player.next() } label: { Image(systemName: "forward.fill").font(.system(size: 30)).foregroundColor(th.txt) }
            Spacer()
            Button { player.cycleRepeat() } label: {
                Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat").font(.system(size: 22))
                    .foregroundColor(player.repeatMode == .off ? th.chipText : th.accent)
            }
        }
    }

    private func bottomBar(_ s: Song) -> some View {
        HStack {
            Menu {
                ForEach([0.5, 0.75, 1.0, 1.25, 1.5, 2.0], id: \.self) { x in
                    Button { player.speed = Float(x) } label: {
                        Text("\(x.formatted())x" + (Double(player.speed) == x ? "  ✓" : ""))
                    }
                }
            } label: {
                Text("\(Double(player.speed).formatted())x").font(.system(size: 15, weight: .bold)).foregroundColor(th.txt).frame(width: 56, height: 44)
            }
            Spacer()
            Button { showTimer = true } label: {
                Image(systemName: "timer").font(.system(size: 22)).foregroundColor(player.sleepEnd == nil ? th.txt : th.accent).frame(width: 56, height: 44)
            }
            Spacer()
            Button { showLyrics.toggle() } label: {
                Image(systemName: "quote.bubble").font(.system(size: 22)).foregroundColor(showLyrics ? th.accent : th.txt).frame(width: 56, height: 44)
            }
            Spacer()
            ShareLink(item: "\(s.title) - \(s.artist)") {
                Image(systemName: "square.and.arrow.up").font(.system(size: 22)).foregroundColor(th.txt).frame(width: 56, height: 44)
            }
        }
    }

    // MARK: Letra

    private var lineIndex: Int {
        guard let l = lyrics else { return 0 }
        return l.synced.lastIndex(where: { $0.t <= player.position + 0.3 }) ?? 0
    }

    @ViewBuilder private var lyricsPanel: some View {
        if let l = lyrics {
            if l.synced.isEmpty {
                ScrollView(showsIndicators: false) {
                    Text(l.plain).font(.system(size: 19, weight: .semibold)).foregroundColor(th.txt)
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.vertical, 20)
                }
            } else {
                ScrollViewReader { proxy in
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 16) {
                            ForEach(Array(l.synced.enumerated()), id: \.offset) { item in
                                Text(item.element.text.isEmpty ? "♪" : item.element.text)
                                    .font(.system(size: 24, weight: .bold))
                                    .foregroundColor(item.offset == lineIndex ? th.txt : th.chipText.opacity(0.6))
                                    .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                                    .id(item.offset)
                            }
                        }
                        .padding(.vertical, 90)
                    }
                    .onChange(of: lineIndex) { n in withAnimation(.easeInOut) { proxy.scrollTo(n, anchor: .center) } }
                }
            }
        } else {
            ProgressView().tint(th.accent)
        }
    }

    private func loadLyrics() async {
        guard let s = player.current else { return }
        let r = await Lyrics.fetch(artist: s.artist, title: s.title)
        if player.current == s { lyrics = r }
    }
}

// MARK: - Timer para pausar

struct TimerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var player: PlayerManager
    @State private var custom = false
    @State private var minutes = ""

    var body: some View {
        NavigationStack {
            List {
                if let e = player.sleepEnd {
                    Text("Pausa às \(e.formatted(date: .omitted, time: .shortened))").foregroundColor(.secondary)
                    Button("Desligar timer", role: .destructive) { player.setSleep(minutes: nil); dismiss() }
                }
                ForEach([15, 30, 45, 60], id: \.self) { m in
                    Button("\(m) minutos") { player.setSleep(minutes: m); dismiss() }
                }
                Button("Personalizado…") { custom = true }
            }
            .navigationTitle("Timer para pausar").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Fechar") { dismiss() } } }
            .alert("Timer personalizado", isPresented: $custom) {
                TextField("Minutos", text: $minutes).keyboardType(.numberPad)
                Button("OK") {
                    if let m = Int(minutes), m > 0 { player.setSleep(minutes: m); dismiss() }
                    minutes = ""
                }
                Button("Cancelar", role: .cancel) { minutes = "" }
            }
        }
    }
}
