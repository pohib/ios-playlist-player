import AVFoundation
import SwiftUI
import Accelerate

// MARK: - Модель эквалайзера (5 полос)

final class EqualizerModel: ObservableObject {
    static let shared = EqualizerModel()

    static let frequencies: [Float] = [60, 230, 910, 3600, 14000]
    static let labels = ["60", "230", "910", "3.6k", "14k"]
    struct Preset: Identifiable {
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
    static let maxGain: Float = 12

    let unit = AVAudioUnitEQ(numberOfBands: 5)
    @Published var enabled: Bool { didSet { apply(); save() } }
    @Published var gains: [Float] { didSet { apply(); save() } }
    @Published var presetName: String?

    init() {
        let d = UserDefaults.standard
        enabled = d.object(forKey: "eq.enabled") as? Bool ?? true
        if let saved = d.array(forKey: "eq.gains") as? [Double], saved.count == 5 {
            gains = saved.map { Float($0) }
        } else {
            gains = [0, 0, 0, 0, 0]
        }
        presetName = d.string(forKey: "eq.preset")
        configureBands()
        apply()
    }

    private func configureBands() {
        for (i, band) in unit.bands.enumerated() {
            band.filterType = i == 0 ? .lowShelf : (i == 4 ? .highShelf : .parametric)
            band.frequency = Self.frequencies[i]
            band.bandwidth = 1.0
            band.gain = 0
            band.bypass = false
        }
    }

    private func apply() {
        unit.bypass = !enabled
        for i in 0..<5 { unit.bands[i].gain = gains[i] }
        // Предусиление вниз, чтобы подъём полос не давал клиппинг
        unit.globalGain = -max(0, gains.max() ?? 0) * 0.7
    }

    private func save() {
        let d = UserDefaults.standard
        d.set(enabled, forKey: "eq.enabled")
        d.set(gains.map { Double($0) }, forKey: "eq.gains")
        d.set(presetName, forKey: "eq.preset")
    }

    func setGain(_ band: Int, value: Float) {
        guard gains.indices.contains(band) else { return }
        let clamped = min(Self.maxGain, max(-Self.maxGain, value))
        guard clamped != gains[band] else { return }
        presetName = nil
        gains[band] = clamped
    }

    func apply(preset name: String) {
        guard let p = Self.presets.first(where: { $0.name == name }) else { return }
        presetName = name
        gains = p.gains
    }
}

// MARK: - Спектр

final class SpectrumModel: ObservableObject {
    static let shared = SpectrumModel()
    static let barCount = 40

    @Published var bars: [Float] = Array(repeating: 0, count: SpectrumModel.barCount)

    /// Вызывать только с главного потока
    func push(_ new: [Float]) {
        var out = bars
        for i in 0..<min(out.count, new.count) { out[i] = max(new[i], out[i] * 0.82) }
        bars = out
    }

    func decay() {
        guard bars.contains(where: { $0 > 0 }) else { return }
        bars = bars.map { $0 < 0.01 ? 0 : $0 * 0.8 }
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

struct SpectrumBars: View {
    @EnvironmentObject var spectrum: SpectrumModel
    var height: CGFloat = 40

    var body: some View {
        Canvas { ctx, size in
            let n = max(spectrum.bars.count, 1)
            let gap: CGFloat = 2
            let w = (size.width - gap * CGFloat(n - 1)) / CGFloat(n)
            let shading = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [Theme.accentA, Theme.accentB]),
                startPoint: CGPoint(x: 0, y: size.height), endPoint: CGPoint(x: 0, y: 0))
            for (i, v) in spectrum.bars.enumerated() {
                let h = max(2, size.height * CGFloat(v))
                let rect = CGRect(x: CGFloat(i) * (w + gap), y: size.height - h, width: w, height: h)
                ctx.fill(Path(roundedRect: rect, cornerRadius: w / 2), with: shading)
            }
        }
        .frame(height: height)
    }
}

struct EqualizerView: View {
    @EnvironmentObject var eq: EqualizerModel
    @EnvironmentObject var spectrum: SpectrumModel
    @EnvironmentObject var player: PlayerManager
    @Environment(\.dismiss) private var dismiss
    @State private var activeBand: Int?

    // Геометрия графика
    private let insetX: CGFloat = 16
    private let top: CGFloat = 24
    private let bottom: CGFloat = 30
    private let fLow: Double = 30
    private let fHigh: Double = 16000

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 20) {
                    HStack {
                        Text("Эквалайзер").font(.title2.bold())
                        Spacer()
                        Toggle("", isOn: $eq.enabled).labelsHidden().tint(Theme.accentA)
                        Button("Готово") { dismiss() }.padding(.leading, 8)
                    }

                    graph
                        .frame(height: 280)
                        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .opacity(eq.enabled ? 1 : 0.5)

                    if !player.fxAvailable {
                        Text("Для текущего трека эквалайзер и спектр недоступны (поток HLS).")
                            .font(.caption).foregroundStyle(.orange).multilineTextAlignment(.center)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(EqualizerModel.presets) { preset in
                                Button(preset.name) { eq.apply(preset: preset.name); Theme.haptic() }
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Color.white)
                                    .padding(.vertical, 9).padding(.horizontal, 14)
                                    .background(
                                        Capsule().fill(eq.presetName == preset.name
                                                       ? AnyShapeStyle(Theme.accentGradient)
                                                       : AnyShapeStyle(Color.white.opacity(0.12))))
                            }
                        }
                    }

                    Text("Тяни точки вверх и вниз. Спектр показывает, что звучит сейчас.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .padding(20)
            }
        }
        .preferredColorScheme(.dark)
        .presentationDragIndicator(.visible)
    }

    // MARK: график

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
        let g = Float(0.5 - t) * 2 * EqualizerModel.maxGain
        return (g * 2).rounded() / 2
    }

    private var graph: some View {
        GeometryReader { geo in
            Canvas { ctx, size in
                let plotBottom = size.height - bottom
                let plotHeight = size.height - top - bottom

                // Сетка по дБ
                for g in [-12, -6, 0, 6, 12] {
                    let yy = y(for: Float(g), height: size.height)
                    var line = Path()
                    line.move(to: CGPoint(x: insetX, y: yy))
                    line.addLine(to: CGPoint(x: size.width - insetX, y: yy))
                    ctx.stroke(line, with: .color(Color.white.opacity(g == 0 ? 0.25 : 0.08)), lineWidth: 1)
                    ctx.draw(Text(g > 0 ? "+\(g)" : "\(g)").font(.system(size: 9)).foregroundColor(.secondary),
                             at: CGPoint(x: 4, y: yy), anchor: .leading)
                }

                // Спектр на фоне
                let n = max(spectrum.bars.count, 1)
                let gap: CGFloat = 2
                let span = size.width - insetX * 2
                let w = (span - gap * CGFloat(n - 1)) / CGFloat(n)
                for (i, v) in spectrum.bars.enumerated() {
                    let h = max(1.5, plotHeight * CGFloat(v))
                    let rect = CGRect(x: insetX + CGFloat(i) * (w + gap), y: plotBottom - h, width: w, height: h)
                    ctx.fill(Path(roundedRect: rect, cornerRadius: w / 2),
                             with: .color(Theme.accentB.opacity(0.55)))
                }

                // Кривая через 5 точек
                let pts: [CGPoint] = (0..<5).map { i in
                    CGPoint(x: x(for: Double(EqualizerModel.frequencies[i]), width: size.width),
                            y: y(for: eq.gains[i], height: size.height))
                }
                var curve = Path()
                curve.move(to: pts[0])
                for i in 0..<4 {
                    let a = pts[i], b = pts[i + 1]
                    let dx = (b.x - a.x) / 2
                    curve.addCurve(to: b, control1: CGPoint(x: a.x + dx, y: a.y),
                                   control2: CGPoint(x: b.x - dx, y: b.y))
                }
                var fill = curve
                let zeroY = y(for: 0, height: size.height)
                fill.addLine(to: CGPoint(x: pts[4].x, y: zeroY))
                fill.addLine(to: CGPoint(x: pts[0].x, y: zeroY))
                fill.closeSubpath()
                ctx.fill(fill, with: .color(Theme.accentA.opacity(0.16)))
                ctx.stroke(curve, with: .linearGradient(
                    Gradient(colors: [Theme.accentA, Theme.accentB]),
                    startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: size.width, y: 0)),
                           lineWidth: 3.5)

                // Точки и подписи
                for i in 0..<5 {
                    let p = pts[i]
                    let isActive = activeBand == i
                    let r: CGFloat = isActive ? 15 : 12
                    ctx.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                             with: .color(.white))
                    let inner = r - 4
                    ctx.fill(Path(ellipseIn: CGRect(x: p.x - inner, y: p.y - inner, width: inner * 2, height: inner * 2)),
                             with: .linearGradient(Gradient(colors: [Theme.accentA, Theme.accentB]),
                                                   startPoint: CGPoint(x: p.x - inner, y: p.y - inner),
                                                   endPoint: CGPoint(x: p.x + inner, y: p.y + inner)))
                    let g = eq.gains[i]
                    let label = (g > 0 ? "+" : "") + String(format: "%.1f", g)
                    ctx.draw(Text(label).font(.system(size: isActive ? 12 : 10, weight: .bold)).foregroundColor(.white),
                             at: CGPoint(x: p.x, y: p.y - r - 9))
                    ctx.draw(Text(EqualizerModel.labels[i] + " Гц").font(.system(size: 10)).foregroundColor(.secondary),
                             at: CGPoint(x: p.x, y: size.height - 11))
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        let size = geo.size
                        if activeBand == nil {
                            let xs = (0..<5).map { x(for: Double(EqualizerModel.frequencies[$0]), width: size.width) }
                            activeBand = xs.enumerated()
                                .min(by: { abs($0.element - v.startLocation.x) < abs($1.element - v.startLocation.x) })?.offset
                            Theme.haptic(.soft)
                        }
                        if let band = activeBand {
                            eq.setGain(band, value: gain(forY: v.location.y, height: size.height))
                        }
                    }
                    .onEnded { _ in activeBand = nil }
            )
        }
    }
}
