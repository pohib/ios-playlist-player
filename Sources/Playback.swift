import Foundation
import AVFoundation

/// Общий интерфейс двух способов воспроизведения:
/// EngineBackend — локальный файл через AVAudioEngine (эквалайзер + спектр),
/// StreamBackend — запасной вариант для HLS через AVPlayer (без эквалайзера).
protocol PlaybackBackend: AnyObject {
    var onEnded: (() -> Void)? { get set }
    var onFailed: ((String) -> Void)? { get set }
    var isPlaying: Bool { get }
    var currentTime: Double { get }
    var duration: Double { get }
    var rate: Float { get set }
    func play()
    func pause()
    func seek(to seconds: Double)
    func stop()
}

final class EngineBackend: PlaybackBackend {
    var onEnded: (() -> Void)?
    var onFailed: ((String) -> Void)?
    private(set) var isPlaying = false
    private(set) var duration: Double = 0
    /// Скорость воспроизведения без смены тона
    var rate: Float = 1 { didSet { timePitch.rate = rate } }

    private let engine = AVAudioEngine()
    private let node = AVAudioPlayerNode()
    private let timePitch = AVAudioUnitTimePitch()
    private let eq: EqualizerModel
    private let spectrum: SpectrumModel
    private let analyzer = SpectrumAnalyzer(bars: SpectrumModel.barCount)
    private var file: AVAudioFile?
    private var connectedFormat: AVAudioFormat?
    private var startFrame: AVAudioFramePosition = 0
    private var generation = 0
    private var lastTime: Double = 0

    init(eq: EqualizerModel, spectrum: SpectrumModel) {
        self.eq = eq
        self.spectrum = spectrum
        engine.attach(node)
        engine.attach(timePitch)
        engine.attach(eq.unit)
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange,
                                               object: engine, queue: .main) { [weak self] _ in
            self?.recoverFromConfigChange()
        }
    }

    var currentTime: Double {
        guard isPlaying, let nodeTime = node.lastRenderTime,
              let playerTime = node.playerTime(forNodeTime: nodeTime) else { return lastTime }
        let t = Double(startFrame + playerTime.sampleTime) / playerTime.sampleRate
        lastTime = min(max(t, 0), max(duration, 0))
        return lastTime
    }

    func load(url: URL) throws {
        spectrum.reset()
        generation += 1
        node.stop()
        isPlaying = false
        let f = try AVAudioFile(forReading: url)
        file = f
        duration = Double(f.length) / f.processingFormat.sampleRate
        startFrame = 0
        lastTime = 0
        try prepareGraph(for: f.processingFormat)
        schedule(from: 0)
    }

    func play() {
        guard file != nil else { return }
        if !engine.isRunning { try? engine.start() }
        node.play()
        isPlaying = true
    }

    func pause() {
        lastTime = currentTime
        node.pause()
        isPlaying = false
    }

    func seek(to seconds: Double) {
        guard let f = file else { return }
        let wasPlaying = isPlaying
        generation += 1
        node.stop()
        let target = min(max(seconds, 0), max(duration - 0.05, 0))
        startFrame = AVAudioFramePosition(target * f.processingFormat.sampleRate)
        lastTime = target
        schedule(from: startFrame)
        if wasPlaying { node.play() }
    }

    func stop() {
        generation += 1
        node.stop()
        isPlaying = false
        lastTime = 0
    }

    // MARK: внутреннее

    private func prepareGraph(for format: AVAudioFormat) throws {
        let same = connectedFormat.map {
            $0.sampleRate == format.sampleRate && $0.channelCount == format.channelCount
        } ?? false
        if !same || !engine.isRunning {
            engine.mainMixerNode.removeTap(onBus: 0)
            if engine.isRunning { engine.stop() }
            engine.connect(node, to: timePitch, format: format)
            engine.connect(timePitch, to: eq.unit, format: format)
            engine.connect(eq.unit, to: engine.mainMixerNode, format: format)
            installTap()
            engine.prepare()
            connectedFormat = format
        }
        if !engine.isRunning { try engine.start() }
    }

    private func installTap() {
        let analyzer = self.analyzer
        let sink = self.spectrum
        engine.mainMixerNode.installTap(onBus: 0, bufferSize: 2048, format: nil) { buffer, _ in
            guard let bars = analyzer.analyze(buffer) else { return }
            DispatchQueue.main.async { sink.push(bars) }
        }
    }

    private func schedule(from frame: AVAudioFramePosition) {
        guard let f = file else { return }
        let remaining = f.length - frame
        guard remaining > 0 else { return }
        let gen = generation
        node.scheduleSegment(f, startingFrame: frame, frameCount: AVAudioFrameCount(remaining),
                             at: nil, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.generation == gen else { return }
                self.isPlaying = false
                self.onEnded?()
            }
        }
    }

    /// Смена наушников/маршрута останавливает engine — перезапускаем и продолжаем с того же места
    private func recoverFromConfigChange() {
        guard let f = file else { return }
        let wasPlaying = isPlaying
        let t = lastTime
        generation += 1
        node.stop()
        connectedFormat = nil
        try? prepareGraph(for: f.processingFormat)
        startFrame = AVAudioFramePosition(t * f.processingFormat.sampleRate)
        schedule(from: startFrame)
        if wasPlaying { node.play() }
    }
}

final class StreamBackend: PlaybackBackend {
    var onEnded: (() -> Void)?
    var onFailed: ((String) -> Void)?
    private(set) var duration: Double = 0
    var rate: Float = 1 {
        didSet {
            player.defaultRate = rate
            if player.timeControlStatus != .paused { player.rate = rate }
        }
    }

    private let player = AVPlayer()
    private var endObserver: NSObjectProtocol?
    private var statusObserver: NSKeyValueObservation?

    var isPlaying: Bool { player.timeControlStatus != .paused }

    var currentTime: Double {
        let t = player.currentTime().seconds
        return t.isFinite ? t : 0
    }

    func load(url: URL, headers: [String: String]) {
        let asset = AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
        let item = AVPlayerItem(asset: asset)
        duration = 0
        if let o = endObserver { NotificationCenter.default.removeObserver(o) }
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            self?.onEnded?()
        }
        statusObserver = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            let status = item.status
            let message = item.error?.localizedDescription ?? "ошибка воспроизведения"
            let seconds = item.duration.seconds
            DispatchQueue.main.async {
                if status == .readyToPlay, seconds.isFinite, seconds > 0 { self?.duration = seconds }
                if status == .failed { self?.onFailed?(message) }
            }
        }
        player.replaceCurrentItem(with: item)
    }

    func play() { player.play() }
    func pause() { player.pause() }

    func seek(to seconds: Double) {
        player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600))
    }

    func stop() {
        player.pause()
        player.replaceCurrentItem(with: nil)
    }
}
