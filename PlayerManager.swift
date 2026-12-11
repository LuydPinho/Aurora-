import Foundation
import AVFoundation
import MediaPlayer
import UIKit

enum RepeatMode: Int { case off, all, one }

@MainActor
final class PlayerManager: ObservableObject {
    @Published private(set) var queue: [Song] = []
    @Published private(set) var current: Song?
    @Published private(set) var isPlaying = false
    @Published private(set) var position: TimeInterval = 0
    @Published private(set) var duration: TimeInterval = 0
    @Published var shuffle = false { didSet { applyShuffle() } }
    @Published var repeatMode: RepeatMode = .off
    @Published var speed: Float = 1 { didSet { player.defaultRate = speed; if isPlaying { player.rate = speed } } }
    @Published var sleepEnd: Date?

    private let player = AVPlayer()
    private var original: [Song] = []
    private var timeObs: Any?
    private var ticker: Timer?
    private weak var library: Library?
    private var tickCount = 0

    init() {
        let s = AVAudioSession.sharedInstance()
        try? s.setCategory(.playback, mode: .default)
        try? s.setActive(true)

        timeObs = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main) { [weak self] t in
            Task { @MainActor in self?.tick(t) }
        }
        NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.ended() }
        }
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            guard let raw = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt, let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            let opts = (n.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt).map { AVAudioSession.InterruptionOptions(rawValue: $0) } ?? []
            Task { @MainActor in
                guard let self else { return }
                if type == .began { self.isPlaying = false }
                else if opts.contains(.shouldResume) { self.resume() }
            }
        }
        ticker = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.secondTick() }
        }
        setupRemote()
    }

    func attach(_ lib: Library) { library = lib }

    // MARK: Controle

    func play(_ list: [Song], start: Song, shuffled: Bool? = nil) {
        original = list
        queue = list
        if let sh = shuffled { shuffle = sh }
        if shuffle { applyShuffle(keep: start) }
        load(start)
    }

    func playShuffled(_ list: [Song]) {
        guard let first = list.randomElement() else { return }
        shuffle = true
        original = list; queue = list
        applyShuffle(keep: first)
        load(first)
    }

    private func load(_ s: Song) {
        guard let url = s.url else { next(); return }
        current = s
        duration = s.duration; position = 0
        let item = AVPlayerItem(url: url)
        player.replaceCurrentItem(with: item)
        player.defaultRate = speed
        player.play()
        isPlaying = true
        Store.shared.played(s.key)
        updateNowPlaying(artwork: true)
    }

    func toggle() {
        if isPlaying { player.pause(); isPlaying = false }
        else if current != nil { resume() }
        updateNowPlaying()
    }
    private func resume() { try? AVAudioSession.sharedInstance().setActive(true); player.play(); isPlaying = true; updateNowPlaying() }
    func pause() { player.pause(); isPlaying = false; updateNowPlaying() }

    func next() {
        guard let c = current, let i = queue.firstIndex(of: c) else { return }
        if i + 1 < queue.count { load(queue[i + 1]) }
        else if repeatMode == .all, let f = queue.first { load(f) }
        else { player.pause(); isPlaying = false; seek(0) }
    }

    func previous() {
        guard let c = current, let i = queue.firstIndex(of: c) else { return }
        if position > 3 || i == 0 { seek(0) } else { load(queue[i - 1]) }
    }

    func seek(_ t: TimeInterval) {
        player.seek(to: CMTime(seconds: t, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        position = t; updateNowPlaying()
    }

    func cycleRepeat() { repeatMode = RepeatMode(rawValue: (repeatMode.rawValue + 1) % 3) ?? .off }

    func stopAndClear() { player.pause(); player.replaceCurrentItem(with: nil); current = nil; isPlaying = false; queue = []; MPNowPlayingInfoCenter.default().nowPlayingInfo = nil }

    func setSleep(minutes: Int?) { sleepEnd = minutes.map { Date().addingTimeInterval(Double($0) * 60) } }

    private func applyShuffle(keep: Song? = nil) {
        guard !original.isEmpty else { return }
        let anchor = keep ?? current
        if shuffle {
            var rest = original.filter { $0 != anchor }; rest.shuffle()
            queue = (anchor.map { [$0] } ?? []) + rest
        } else {
            queue = original
        }
    }

    // MARK: Eventos

    private func ended() {
        if repeatMode == .one, let c = current { load(c); return }
        if sleepEnd != nil, sleepEnd! <= Date() { finishSleep(); return }
        next()
    }

    private func tick(_ t: CMTime) {
        guard t.seconds.isFinite else { return }
        position = t.seconds
        if let d = player.currentItem?.duration.seconds, d.isFinite, d > 0, abs(d - duration) > 0.5 { duration = d; updateNowPlaying() }
    }

    private func secondTick() {
        if isPlaying { Store.shared.addPlayTime(1); tickCount += 1; if tickCount % 30 == 0 { Store.shared.save() } }
        if let end = sleepEnd, end <= Date(), isPlaying { finishSleep() }
    }

    private func finishSleep() { pause(); sleepEnd = nil }

    // MARK: Tela de bloqueio / Central de Controle

    private func setupRemote() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget { [weak self] _ in Task { @MainActor in self?.resume() }; return .success }
        c.pauseCommand.addTarget { [weak self] _ in Task { @MainActor in self?.pause() }; return .success }
        c.togglePlayPauseCommand.addTarget { [weak self] _ in Task { @MainActor in self?.toggle() }; return .success }
        c.nextTrackCommand.addTarget { [weak self] _ in Task { @MainActor in self?.next() }; return .success }
        c.previousTrackCommand.addTarget { [weak self] _ in Task { @MainActor in self?.previous() }; return .success }
        c.changePlaybackPositionCommand.addTarget { [weak self] e in
            if let e = e as? MPChangePlaybackPositionCommandEvent { Task { @MainActor in self?.seek(e.positionTime) } }
            return .success
        }
    }

    private func updateNowPlaying(artwork: Bool = false) {
        guard let s = current else { return }
        var info = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
        info[MPMediaItemPropertyTitle] = s.title
        info[MPMediaItemPropertyArtist] = s.artist
        info[MPMediaItemPropertyAlbumTitle] = s.album
        info[MPMediaItemPropertyPlaybackDuration] = duration
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = position
        info[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? Double(speed) : 0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        guard artwork else { return }
        Task {
            var img: UIImage?
            if let u = s.artworkURL { img = (try? await URLSession.shared.data(from: u)).flatMap { UIImage(data: $0.0) } }
            else if let lib = library { img = await lib.artwork(for: s, px: 800) }
            guard let img, self.current == s else { return }
            var i = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
            i[MPMediaItemPropertyArtwork] = MPMediaItemArtwork(boundsSize: img.size) { _ in img }
            MPNowPlayingInfoCenter.default().nowPlayingInfo = i
        }
    }
}
