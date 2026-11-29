import AVFoundation
import SwiftUI
import Accelerate

// MARK: - Модель эквалайзера (5 полос)

final class EqualizerModel: ObservableObject {
    static let shared = EqualizerModel()

    static let defaultFrequencies: [Float] = [60, 230, 910, 3600, 14000]
    static let maxGain: Float = 12
    static let minFrequency: Float = 20
    static let maxFrequency: Float = 20000
    static let minQ: Float = 0.3
    static let maxQ: Float = 10

    struct Preset: Identifiable, Codable {
        let name: String
        let gains: [Float]
        var id: String { name }
    }

    static let presets: [Preset] = [
        Preset(name: "Плоский", gains: [0, 0, 0, 0, 0]),
        Preset(name: "Бас", gains: [6, 4, 0, -1, -2]),
        Preset(name: "Высокие", gains: [-2, -1, 0, 4, 6]),
        Preset(name: "Вокал", gains: [-2, 0, 4, 3, -1]),
        Preset(name: "Рок", gains: [5, 3, -2, 3, 5]),
        Preset(name: "Поп", gains: [-1, 3, 4, 2, -1]),
        Preset(name: "Электроника", gains: [5, 2, -1, 3, 4]),
        Preset(name: "Классика", gains: [3, 2, -1, 2, 3])
    ]

    let unit = AVAudioUnitEQ(numberOfBands: 5)
    @Published var enabled: Bool { didSet { apply(); save() } }
    @Published var gains: [Float] { didSet { apply(); save() } }
    @Published var frequencies: [Float] { didSet { apply(); save() } }
    @Published var qValues: [Float] { didSet { apply(); save() } }
    @Published var presetName: String?
    @Published private(set) var userPresets: [Preset] = []

    init() {
        let d = UserDefaults.standard
        enabled = d.object(forKey: "eq.enabled") as? Bool ?? true
        if let saved = d.array(forKey: "eq.gains") as? [Double], saved.count == 5 {
            gains = saved.map { Float($0) }
        } else {
            gains = [0, 0, 0, 0, 0]
        }
        let savedFrequencies = d.array(forKey: "eq.frequencies") as? [Double]
        frequencies = savedFrequencies?.count == 5
            ? savedFrequencies!.map { min(Self.maxFrequency, max(Self.minFrequency, Float($0))) }
            : Self.defaultFrequencies
        let savedQ = d.array(forKey: "eq.q") as? [Double]
        qValues = savedQ?.count == 5
            ? savedQ!.map { min(Self.maxQ, max(Self.minQ, Float($0))) }
            : Array(repeating: 1.0, count: 5)
        presetName = d.string(forKey: "eq.preset")
        if let data = d.data(forKey: "eq.user"),
           let decoded = try? JSONDecoder().decode([Preset].self, from: data) {
            userPresets = decoded
        }
        configureBands()
        apply()
    }

    var allPresets: [Preset] { Self.presets + userPresets }
    func isUserPreset(_ name: String) -> Bool { userPresets.contains { $0.name == name } }

    private func configureBands() {
        for (i, band) in unit.bands.enumerated() {
            band.filterType = i == 0 ? .lowShelf : (i == 4 ? .highShelf : .parametric)
            band.frequency = frequencies[i]
            band.bandwidth = Self.bandwidth(forQ: qValues[i])
            band.gain = 0
            band.bypass = false
        }
    }

    private func apply() {
        unit.bypass = !enabled
        for i in 0..<5 {
            unit.bands[i].frequency = frequencies[i]
            unit.bands[i].bandwidth = Self.bandwidth(forQ: qValues[i])
            unit.bands[i].gain = gains[i]
        }
        // Предусиление вниз, чтобы подъём полос не давал клиппинг
        unit.globalGain = -max(0, gains.max() ?? 0) * 0.7
    }

    private func save() {
        let d = UserDefaults.standard
        d.set(enabled, forKey: "eq.enabled")
        d.set(gains.map { Double($0) }, forKey: "eq.gains")
        d.set(frequencies.map { Double($0) }, forKey: "eq.frequencies")
        d.set(qValues.map { Double($0) }, forKey: "eq.q")
        d.set(presetName, forKey: "eq.preset")
    }

    func setGain(_ band: Int, value: Float) {
        guard gains.indices.contains(band) else { return }
        let clamped = min(Self.maxGain, max(-Self.maxGain, value))
        guard clamped != gains[band] else { return }
        presetName = nil
        gains[band] = clamped
    }

    static func bandwidth(forQ rawQ: Float) -> Float {
        let q = min(maxQ, max(minQ, rawQ))
        let q2 = q * q
        let ratio = 2 * q2 + 1 + sqrt(4 * q2 + 1)
        return min(5, max(0.05, log2(ratio / (2 * q2))))
    }

    func frequencyRange(for band: Int) -> ClosedRange<Float> {
        let lower = band == 0 ? Self.minFrequency : frequencies[band - 1] * 1.03
        let upper = band == 4 ? Self.maxFrequency : frequencies[band + 1] / 1.03
        return min(lower, upper)...max(lower, upper)
    }

    func setFrequency(_ band: Int, value: Float) {
        guard frequencies.indices.contains(band) else { return }
        let range = frequencyRange(for: band)
        let next = min(range.upperBound, max(range.lowerBound, value))
        guard abs(next - frequencies[band]) > 0.1 else { return }
        presetName = nil
        frequencies[band] = next
    }

    func setQ(_ band: Int, value: Float) {
        guard qValues.indices.contains(band) else { return }
        let next = min(Self.maxQ, max(Self.minQ, value))
        guard abs(next - qValues[band]) > 0.001 else { return }
        presetName = nil
        qValues[band] = next
    }

    func nudge(_ band: Int, by delta: Float) {
        guard gains.indices.contains(band) else { return }
        setGain(band, value: gains[band] + delta)
    }

    func apply(preset name: String) {
        guard let p = allPresets.first(where: { $0.name == name }) else { return }
        presetName = name
        gains = p.gains
    }

    func saveUserPreset(named raw: String) {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !Self.presets.contains(where: { $0.name == name }) else { return }
        userPresets.removeAll { $0.name == name }
        userPresets.append(Preset(name: name, gains: gains))
        presetName = name
        persistUserPresets()
        save()
    }

    func deleteUserPreset(_ name: String) {
        userPresets.removeAll { $0.name == name }
        if presetName == name { presetName = nil; save() }
        persistUserPresets()
    }

    private func persistUserPresets() {
        if let data = try? JSONEncoder().encode(userPresets) {
            UserDefaults.standard.set(data, forKey: "eq.user")
        }
    }
}

// MARK: - Спектр

final class SpectrumModel: ObservableObject {
    static let shared = SpectrumModel()
    static let barCount = 40

    @Published var bars: [Float] = Array(repeating: 0, count: SpectrumModel.barCount)
    @Published var peaks: [Float] = Array(repeating: 0, count: SpectrumModel.barCount)
    @Published var history: [[Float]] = []
    private let historyLimit = 72

    /// Вызывать только с главного потока. Каждый массив — один FFT-кадр:
    /// X = время, Y = логарифмические частотные полосы.
    func push(_ new: [Float]) {
        guard new.count == Self.barCount else { return }
        bars = new
        for i in 0..<new.count {
            peaks[i] = max(new[i], peaks[i] - 0.012)
        }
        history.append(new)
        if history.count > historyLimit {
            history.removeFirst(history.count - historyLimit)
        }
    }

    func reset() {
        bars = Array(repeating: 0, count: Self.barCount)
        peaks = Array(repeating: 0, count: Self.barCount)
        history.removeAll(keepingCapacity: true)
    }

    func decay() {
        bars = bars.map { $0 < 0.01 ? 0 : $0 * 0.8 }
        peaks = peaks.map { $0 < 0.01 ? 0 : $0 - 0.03 }
    }
}

/// FFT на 2048 отсчётов, логарифмические полосы 30 Гц — 16 кГц, автонормировка по пику.
/// Используется только из потока аудио-тапа.
final class SpectrumAnalyzer {
    private static let n = 2048
    private let log2n: vDSP_Length = 11
    private let setup: FFTSetup
    private let window: [Float]
    private var windowed = [Float](repeating: 0, count: SpectrumAnalyzer.n)
    private var real = [Float](repeating: 0, count: SpectrumAnalyzer.n / 2)
    private var imag = [Float](repeating: 0, count: SpectrumAnalyzer.n / 2)
    private var mags = [Float](repeating: 0, count: SpectrumAnalyzer.n / 2)
    private var ref: Float = 40
    private let bars: Int

    init(bars: Int) {
        self.bars = bars
        setup = vDSP_create_fftsetup(11, FFTRadix(kFFTRadix2))!
        var w = [Float](repeating: 0, count: SpectrumAnalyzer.n)
        vDSP_hann_window(&w, vDSP_Length(SpectrumAnalyzer.n), Int32(vDSP_HANN_NORM))
        window = w
    }

    deinit { vDSP_destroy_fftsetup(setup) }

    func analyze(_ buffer: AVAudioPCMBuffer) -> [Float]? {
        guard let data = buffer.floatChannelData?[0] else { return nil }
        let n = Self.n
        let count = min(Int(buffer.frameLength), n)
        guard count >= 256 else { return nil }

        vDSP_vclr(&windowed, 1, vDSP_Length(n))
        vDSP_vmul(data, 1, window, 1, &windowed, 1, vDSP_Length(count))

        real.withUnsafeMutableBufferPointer { rp in
            imag.withUnsafeMutableBufferPointer { ip in
                var split = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
                windowed.withUnsafeBufferPointer { wp in
                    wp.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: n / 2) { cp in
                        vDSP_ctoz(cp, 2, &split, 1, vDSP_Length(n / 2))
                    }
                }
                vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                mags.withUnsafeMutableBufferPointer { mp in
                    vDSP_zvmags(&split, 1, mp.baseAddress!, 1, vDSP_Length(n / 2))
                }
            }
        }

        let sr = Float(buffer.format.sampleRate)
        let binHz = sr / Float(n)
        let fMin: Float = 30
        let fMax: Float = min(16000, sr / 2 - 1)
        var dbs = [Float](repeating: -120, count: bars)
        for b in 0..<bars {
            let f0 = fMin * powf(fMax / fMin, Float(b) / Float(bars))
            let f1 = fMin * powf(fMax / fMin, Float(b + 1) / Float(bars))
            let i0 = max(1, Int(f0 / binHz))
            let i1 = max(i0, min(n / 2 - 1, Int(f1 / binHz)))
            var peak: Float = 0
            for i in i0...i1 { peak = max(peak, mags[i]) }
            let center = sqrtf(f0 * f1)
            // наклон +3 дБ/окт, чтобы высокие частоты не выглядели пустыми
            dbs[b] = 10 * log10f(max(peak, 1e-12)) + 3 * log2f(center / 1000)
        }
        let frameMax = dbs.max() ?? -120
        ref = max(frameMax, ref - 0.15, 10)
        return dbs.map { min(1, max(0, ($0 - (ref - 50)) / 50)) }
    }
}

// MARK: - Виджеты

struct SpectrogramView: View {
    @EnvironmentObject var spectrum: SpectrumModel
    var height: CGFloat = 40
    var cornerRadius: CGFloat = 7

    private func color(for level: Float) -> Color {
        let value = min(1, max(0, Double(level)))
        guard value > 0.025 else { return Color(red: 0.025, green: 0.025, blue: 0.075).opacity(0.55) }
        let hue = 0.76 - value * 0.62
        let saturation = 0.88 - value * 0.18
        let brightness = 0.24 + value * 0.76
        return Color(hue: hue, saturation: saturation, brightness: brightness)
            .opacity(0.35 + value * 0.65)
    }

    private func syntheticLevel(phase: Double, position: Double, frequency: Double) -> Float {
        let phaseFrequency: Double = 1.7 + frequency * 3.8
        let firstPhase: Double = phase * phaseFrequency - position * 13.0
        let secondPhase: Double = phase * 2.4 + position * 21.0 + frequency * 8.0
        let waveA: Double = Foundation.sin(firstPhase)
        let waveB: Double = Foundation.cos(secondPhase)
        let wave: Double = waveA + 0.48 * waveB
        let envelopeInput: Double = max(0.0, (wave + 1.48) / 2.96)
        let envelope: Double = 0.12 + 0.88 * Foundation.pow(envelopeInput, 1.7)
        let movingBand: Double = 0.25 + 0.13 * Foundation.sin(phase * 0.45)
        let bandDistance: Double = Foundation.abs(frequency - movingBand)
        let bandShape: Double = 0.35 + 0.65 * (1.0 - bandDistance * 1.6)
        let pulse: Double = 0.55 + 0.45 * Foundation.sin(position * 9.0 + phase)
        let rawLevel: Double = envelope * bandShape * pulse
        return Float(min(1.0, max(0.0, rawLevel)))
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 18.0, paused: !spectrum.history.isEmpty)) { timeline in
            Canvas { context, size in
                guard size.width > 0, size.height > 0 else { return }
                let bins = SpectrumModel.barCount
                let cellHeight = size.height / CGFloat(bins)
                let frames = spectrum.history

                if !frames.isEmpty {
                    // Real mode: columns are successive FFT frames (time), rows are frequency bins.
                    let columns = min(frames.count, 72)
                    let cellWidth = size.width / CGFloat(columns)
                    for column in 0..<columns {
                        let frame = frames[frames.count - columns + column]
                        for bin in 0..<min(frame.count, bins) {
                            let row = bins - 1 - bin
                            let rect = CGRect(x: CGFloat(column) * cellWidth,
                                              y: CGFloat(row) * cellHeight,
                                              width: max(1, cellWidth + 0.35),
                                              height: max(1, cellHeight + 0.35))
                            context.fill(Path(roundedRect: rect, cornerRadius: min(1.5, cellHeight * 0.22)),
                                         with: .color(color(for: frame[bin])))
                        }
                    }
                    let marker = CGRect(x: max(0, size.width - 1.5), y: 0, width: 1.5, height: size.height)
                    context.fill(Path(marker), with: .color(Color.white.opacity(0.42)))
                } else {
                    // Fallback mode for AVPlayer/HLS and other sources without PCM tap data.
                    // This is intentionally synthetic and is never presented as measured audio.
                    let columns = 48
                    let cellWidth = size.width / CGFloat(columns)
                    let phase = timeline.date.timeIntervalSinceReferenceDate
                    for column in 0..<columns {
                        let t = Double(column) / Double(columns)
                        for bin in 0..<bins {
                            let frequency = Double(bin) / Double(bins)
                            let level = syntheticLevel(phase: phase, position: t, frequency: frequency)
                            let row = bins - 1 - bin
                            let rect = CGRect(x: CGFloat(column) * cellWidth,
                                              y: CGFloat(row) * cellHeight,
                                              width: max(1, cellWidth + 0.35),
                                              height: max(1, cellHeight + 0.35))
                            context.fill(Path(roundedRect: rect, cornerRadius: min(1.5, cellHeight * 0.22)),
                                         with: .color(color(for: level)))
                        }
                    }
                }
            }
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .accessibilityLabel(spectrum.history.isEmpty
            ? "Анимированная визуализация, не измерение аудиосигнала"
            : "Спектрограмма: частоты во времени")
    }
}

struct EqualizerView: View {
    @EnvironmentObject var eq: EqualizerModel
    @EnvironmentObject var spectrum: SpectrumModel
    @EnvironmentObject var player: PlayerManager
    @Environment(\.dismiss) private var dismiss
    @State private var selected = 2
    @State private var dragging = false
    @State private var lastStep = 0
    @State private var showSave = false
    @State private var presetName = ""

    // Геометрия графика
    private let insetX: CGFloat = 18
    private let top: CGFloat = 34
    private let bottom: CGFloat = 32
    private let fLow: Double = 20
    private let fHigh: Double = 20000

    private func frequencyLabel(_ frequency: Float) -> String {
        if frequency >= 1000 { return String(format: "%.1fk", frequency / 1000).replacingOccurrences(of: ".0k", with: "k") }
        return "\(Int(frequency.rounded()))"
    }

    private func frequency(forX xPos: CGFloat, width: CGFloat) -> Float {
        let t = min(1, max(0, Double((xPos - insetX) / max(1, width - insetX * 2))))
        return Float(pow(10, log10(fLow) + t * (log10(fHigh) - log10(fLow))))
    }

    private func logSliderValue(_ frequency: Float, band: Int) -> Double {
        let range = eq.frequencyRange(for: band)
        return (log10(Double(frequency)) - log10(Double(range.lowerBound)))
            / (log10(Double(range.upperBound)) - log10(Double(range.lowerBound)))
    }

    private func frequency(fromLogSlider value: Double, band: Int) -> Float {
        let range = eq.frequencyRange(for: band)
        let low = log10(Double(range.lowerBound))
        let high = log10(Double(range.upperBound))
        return Float(pow(10, low + min(1, max(0, value)) * (high - low)))
    }

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 18) {
                    header
                    graphCard
                    bandSelector
                    fineTune
                    presetsSection
                    Text("Тяни точки по графику. Пунктир показывает вклад выбранной полосы: чем выше Q, тем уже её влияние.")
                        .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .padding(20)
            }
        }
        .preferredColorScheme(.dark)
        .presentationDragIndicator(.visible)
        .alert("Свой пресет", isPresented: $showSave) {
            TextField("Название", text: $presetName)
            Button("Сохранить") { eq.saveUserPreset(named: presetName) }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Текущие настройки будут сохранены в список пресетов")
        }
    }

    // MARK: Шапка

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Эквалайзер").font(.title2.bold())
                Text(eq.presetName ?? "Свои настройки")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.accentA)
            }
            Spacer()
            Toggle("", isOn: $eq.enabled).labelsHidden().tint(Theme.accentA)
            Button { dismiss() } label: {
                Image(systemName: "xmark.circle.fill").font(.title2).foregroundStyle(.secondary)
            }
        }
    }

    // MARK: График

    private func x(for frequency: Double, width: CGFloat) -> CGFloat {
        let t = (log10(frequency) - log10(fLow)) / (log10(fHigh) - log10(fLow))
        return insetX + CGFloat(t) * (width - insetX * 2)
    }

    private func y(for gain: Float, height: CGFloat) -> CGFloat {
        let t = 1 - CGFloat((gain + EqualizerModel.maxGain) / (EqualizerModel.maxGain * 2))
        return top + t * (height - top - bottom)
    }

    private func gain(forY yPos: CGFloat, height: CGFloat) -> Float {
        let t = (yPos - top) / (height - top - bottom)
        var g = Float(0.5 - t) * 2 * EqualizerModel.maxGain
        g = (g * 2).rounded() / 2
        return abs(g) < 0.5 ? 0 : g           // «примагничивание» к нулю
    }

    private var graphCard: some View {
        GeometryReader { geo in
            Canvas { ctx, size in
                drawGraph(ctx, size)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        let size = geo.size
                        if !dragging {
                            dragging = true
                            let xs = (0..<5).map { x(for: Double(eq.frequencies[$0]), width: size.width) }
                            selected = xs.enumerated()
                                .min(by: { abs($0.element - v.startLocation.x) < abs($1.element - v.startLocation.x) })?.offset ?? selected
                            Theme.haptic(.soft)
                        }
                        let g = gain(forY: v.location.y, height: size.height)
                        let step = Int((g * 2).rounded())
                        if step != lastStep { lastStep = step; Theme.haptic(.rigid) }
                        eq.setGain(selected, value: g)
                        eq.setFrequency(selected, value: frequency(forX: v.location.x, width: size.width))
                    }
                    .onEnded { _ in dragging = false }
            )
        }
        .frame(height: 310)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(LinearGradient(colors: [Color.white.opacity(0.08), Color.white.opacity(0.03)],
                                     startPoint: .top, endPoint: .bottom)))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.white.opacity(0.08)))
        .opacity(eq.enabled ? 1 : 0.45)
    }

    private func drawGraph(_ ctx: GraphicsContext, _ size: CGSize) {
        var ctx = ctx
        let plotBottom = size.height - bottom
        let plotHeight = size.height - top - bottom
        let accent = Gradient(colors: [Theme.accentA, Theme.accentB])

        // Горизонтальная сетка по дБ
        for g in [-12, -6, 0, 6, 12] {
            let yy = y(for: Float(g), height: size.height)
            var line = Path()
            line.move(to: CGPoint(x: insetX, y: yy))
            line.addLine(to: CGPoint(x: size.width - insetX, y: yy))
            ctx.stroke(line, with: .color(Color.white.opacity(g == 0 ? 0.28 : 0.07)),
                       style: StrokeStyle(lineWidth: 1, dash: g == 0 ? [] : [3, 4]))
            ctx.draw(Text(g > 0 ? "+\(g)" : "\(g)").font(.system(size: 9)).foregroundColor(.secondary),
                     at: CGPoint(x: 5, y: yy), anchor: .leading)
        }

        // Вертикальные направляющие полос
        for i in 0..<5 {
            let xx = x(for: Double(eq.frequencies[i]), width: size.width)
            var line = Path()
            line.move(to: CGPoint(x: xx, y: top - 6))
            line.addLine(to: CGPoint(x: xx, y: plotBottom))
            ctx.stroke(line, with: .color(Color.white.opacity(selected == i ? 0.22 : 0.06)),
                       style: StrokeStyle(lineWidth: 1, dash: [2, 4]))
        }

        // Спектр: градиентные столбики + пики
        let n = max(spectrum.bars.count, 1)
        let gap: CGFloat = 2
        let span = size.width - insetX * 2
        let w = (span - gap * CGFloat(n - 1)) / CGFloat(n)
        let barShading = GraphicsContext.Shading.linearGradient(
            Gradient(colors: [Theme.accentB.opacity(0.15), Theme.accentA.opacity(0.65)]),
            startPoint: CGPoint(x: 0, y: plotBottom), endPoint: CGPoint(x: 0, y: top))
        for (i, v) in spectrum.bars.enumerated() {
            let h = max(1.5, plotHeight * CGFloat(v))
            let xx = insetX + CGFloat(i) * (w + gap)
            ctx.fill(Path(roundedRect: CGRect(x: xx, y: plotBottom - h, width: w, height: h), cornerRadius: w / 2),
                     with: barShading)
            if i < spectrum.peaks.count, spectrum.peaks[i] > 0.03 {
                let py = plotBottom - plotHeight * CGFloat(spectrum.peaks[i])
                ctx.fill(Path(roundedRect: CGRect(x: xx, y: py - 2, width: w, height: 2), cornerRadius: 1),
                         with: .color(Color.white.opacity(0.7)))
            }
        }

        // Частотная характеристика: ширина каждой полосы зависит от Q.
        // Низкий Q даёт широкую полосу, высокий — узкий и выраженный пик.
        func response(_ frequency: Double, only band: Int? = nil) -> Float {
            let logF = log2(frequency)
            var total: Float = 0
            for i in 0..<5 where band == nil || band == i {
                let center = max(20, Double(eq.frequencies[i]))
                let octaves = logF - log2(center)
                let q = max(Double(EqualizerModel.minQ), Double(eq.qValues[i]))
                let sigma = 1.0 / sqrt(q)
                let weight = exp(-0.5 * pow(octaves / sigma, 2))
                total += eq.gains[i] * Float(weight)
            }
            return min(EqualizerModel.maxGain, max(-EqualizerModel.maxGain, total))
        }

        let sampleCount = 220
        var curve = Path()
        var selectedCurve = Path()
        var fill = Path()
        for sample in 0...sampleCount {
            let t = Double(sample) / Double(sampleCount)
            let frequency = pow(10, log10(fLow) + t * (log10(fHigh) - log10(fLow)))
            let xx = insetX + CGFloat(t) * (size.width - insetX * 2)
            let yy = y(for: response(frequency), height: size.height)
            let selectedY = y(for: response(frequency, only: selected), height: size.height)
            let point = CGPoint(x: xx, y: yy)
            let selectedPoint = CGPoint(x: xx, y: selectedY)
            if sample == 0 {
                curve.move(to: point)
                selectedCurve.move(to: selectedPoint)
                fill.move(to: CGPoint(x: xx, y: y(for: 0, height: size.height)))
                fill.addLine(to: point)
            } else {
                curve.addLine(to: point)
                selectedCurve.addLine(to: selectedPoint)
                fill.addLine(to: point)
            }
        }
        fill.addLine(to: CGPoint(x: size.width - insetX, y: y(for: 0, height: size.height)))
        fill.closeSubpath()

        ctx.fill(fill, with: .linearGradient(Gradient(colors: [Theme.accentA.opacity(0.30), Theme.accentB.opacity(0.02)]),
                                             startPoint: CGPoint(x: 0, y: top), endPoint: CGPoint(x: 0, y: plotBottom)))

        // Подсветка вклада выбранной полосы помогает сразу увидеть влияние Q.
        ctx.stroke(selectedCurve, with: .color(Theme.accentB.opacity(0.9)),
                   style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [5, 4]))
        ctx.drawLayer { layer in
            layer.addFilter(.blur(radius: 9))
            layer.stroke(curve, with: .color(Theme.accentA.opacity(0.8)), lineWidth: 8)
        }
        ctx.stroke(curve, with: .linearGradient(accent, startPoint: CGPoint(x: 0, y: 0),
                                                endPoint: CGPoint(x: size.width, y: 0)),
                   style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))

        // Частотные маркеры остаются привязаны к центрам полос, а не к вершинам общей кривой.
        let pts: [CGPoint] = (0..<5).map { i in
            CGPoint(x: x(for: Double(eq.frequencies[i]), width: size.width),
                    y: y(for: response(Double(eq.frequencies[i])), height: size.height))
        }

        // Точки, подписи частот
        for i in 0..<5 {
            let p = pts[i]
            let isSel = selected == i
            if isSel {
                let halo: CGFloat = dragging ? 26 : 20
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - halo, y: p.y - halo, width: halo * 2, height: halo * 2)),
                         with: .color(Theme.accentA.opacity(0.25)))
            }
            let r: CGFloat = isSel ? 13 : 10
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(.white))
            let inner = r - 4
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - inner, y: p.y - inner, width: inner * 2, height: inner * 2)),
                     with: .linearGradient(accent, startPoint: CGPoint(x: p.x - inner, y: p.y - inner),
                                           endPoint: CGPoint(x: p.x + inner, y: p.y + inner)))
            ctx.draw(Text(frequencyLabel(eq.frequencies[i]))
                        .font(.system(size: 10, weight: isSel ? .bold : .regular))
                        .foregroundColor(isSel ? .white : .secondary),
                     at: CGPoint(x: p.x, y: size.height - 12))
        }

        // Подсказка у выбранной точки
        let sp = pts[selected]
        let g = eq.gains[selected]
        let tip = (g > 0 ? "+" : "") + String(format: "%.1f дБ · Q %.2f", g, eq.qValues[selected])
        let tipW: CGFloat = 112, tipH: CGFloat = 24
        let tipX = min(max(sp.x - tipW / 2, 4), size.width - tipW - 4)
        let tipY = max(sp.y - 46, 4)
        ctx.fill(Path(roundedRect: CGRect(x: tipX, y: tipY, width: tipW, height: tipH), cornerRadius: 11),
                 with: .color(Color.black.opacity(0.65)))
        ctx.draw(Text(tip).font(.system(size: 11, weight: .bold)).foregroundColor(.white),
                 at: CGPoint(x: tipX + tipW / 2, y: tipY + tipH / 2))
    }

    // MARK: Выбор полосы и точная подстройка

    private var bandSelector: some View {
        HStack(spacing: 8) {
            ForEach(0..<5, id: \.self) { i in
                let g = eq.gains[i]
                Button {
                    selected = i
                    Theme.haptic(.soft)
                } label: {
                    VStack(spacing: 2) {
                        Text(frequencyLabel(eq.frequencies[i])).font(.subheadline.weight(.bold))
                        Text((g > 0 ? "+" : "") + String(format: "%.1f", g))
                            .font(.caption2).foregroundStyle(selected == i ? Color.white : Color.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(selected == i ? AnyShapeStyle(Theme.accentGradient)
                                                : AnyShapeStyle(Color.white.opacity(0.08))))
                    .foregroundStyle(Color.white)
                }
            }
        }
    }

    private var fineTune: some View {
        VStack(spacing: 14) {
            HStack(spacing: 16) {
                roundButton("minus") { eq.nudge(selected, by: -0.5); Theme.haptic(.rigid) }
                VStack(spacing: 2) {
                    Text("Усиление").font(.caption).foregroundStyle(.secondary)
                    let g = eq.gains[selected]
                    Text((g > 0 ? "+" : "") + String(format: "%.1f дБ", g))
                        .font(.title2.bold().monospacedDigit())
                }
                .frame(maxWidth: .infinity)
                roundButton("plus") { eq.nudge(selected, by: 0.5); Theme.haptic(.rigid) }
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Частота")
                    Spacer()
                    Text(frequencyLabel(eq.frequencies[selected]) + " Гц")
                        .monospacedDigit().foregroundStyle(Theme.accentA)
                }
                Slider(value: Binding(
                    get: { logSliderValue(eq.frequencies[selected], band: selected) },
                    set: { eq.setFrequency(selected, value: frequency(fromLogSlider: $0, band: selected)) }
                ), in: 0...1).tint(Theme.accentA)
                let range = eq.frequencyRange(for: selected)
                HStack {
                    Text(frequencyLabel(range.lowerBound) + " Гц")
                    Spacer()
                    Text(frequencyLabel(range.upperBound) + " Гц")
                }
                .font(.caption2).foregroundStyle(.tertiary)
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Добротность Q · ширина полосы")
                    Spacer()
                    Text(String(format: "%.2f", eq.qValues[selected]))
                        .monospacedDigit().foregroundStyle(Theme.accentA)
                }
                Slider(value: Binding(
                    get: { Double(eq.qValues[selected]) },
                    set: { eq.setQ(selected, value: Float($0)) }
                ), in: Double(EqualizerModel.minQ)...Double(EqualizerModel.maxQ))
                    .tint(Theme.accentB)
                HStack { Text("Широкая"); Spacer(); Text("Узкая") }
                    .font(.caption2).foregroundStyle(.tertiary)
            }
        }
        .font(.subheadline.weight(.medium))
        .padding(14)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func roundButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.headline).foregroundStyle(Color.white)
                .frame(width: 44, height: 44)
                .background(Color.white.opacity(0.12), in: Circle())
        }
    }

    // MARK: Пресеты

    private var presetsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Пресеты").font(.headline)
                Spacer()
                Button { eq.apply(preset: "Плоский"); Theme.haptic() } label: {
                    Label("Сброс", systemImage: "arrow.counterclockwise")
                }
                .font(.subheadline).foregroundStyle(Theme.accentA)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(eq.allPresets) { preset in
                        Button { eq.apply(preset: preset.name); Theme.haptic() } label: {
                            Text(preset.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.white)
                                .padding(.vertical, 9).padding(.horizontal, 14)
                                .background(Capsule().fill(eq.presetName == preset.name
                                                           ? AnyShapeStyle(Theme.accentGradient)
                                                           : AnyShapeStyle(Color.white.opacity(0.12))))
                        }
                        .contextMenu {
                            if eq.isUserPreset(preset.name) {
                                Button("Удалить пресет", systemImage: "trash", role: .destructive) {
                                    eq.deleteUserPreset(preset.name)
                                }
                            }
                        }
                    }
                    Button { presetName = ""; showSave = true } label: {
                        Label("Сохранить", systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.white)
                            .padding(.vertical, 9).padding(.horizontal, 14)
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                    }
                }
            }
            if !player.fxAvailable {
                Text("Для текущего трека эквалайзер и спектр недоступны (поток HLS).")
                    .font(.caption).foregroundStyle(.orange)
            }
        }
    }
}
