import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct DownloadPanel: View {
    let playlist: Playlist
    let onNotice: (Notice) -> Void
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var downloads: DownloadManager
    @State private var confirmRemove = false

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
    }

    var body: some View {
        let total = playlist.downloadableTracks.count
        let done = playlist.downloadedCount
        if total > 0 {
            VStack(alignment: .leading, spacing: 15) {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .fill(LinearGradient(
                                colors: [Theme.accentA.opacity(0.30), Theme.accentB.opacity(0.16)],
                                startPoint: .topLeading, endPoint: .bottomTrailing
                            ))
                        Image(systemName: "arrow.down.to.line.compact")
                            .font(.system(size: 19, weight: .bold))
                            .foregroundStyle(Theme.accentGradient)
                    }
                    .frame(width: 46, height: 46)
                    .overlay(RoundedRectangle(cornerRadius: 15).stroke(Theme.accentA.opacity(0.28), lineWidth: 1))

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Офлайн-доступ")
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                        Text("\(done) из \(total) треков скачано")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    if done == total {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.system(size: 21, weight: .semibold))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.green, .green.opacity(0.18))
                    } else {
                        Text("\(Int(Double(done) / Double(max(total, 1)) * 100))%")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(Theme.accentA)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Theme.accentA.opacity(0.12), in: Capsule())
                    }
                }

                GeometryReader { geometry in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.09))
                        Capsule()
                            .fill(LinearGradient(
                                colors: [Theme.accentA, Theme.accentB, Theme.accentA.opacity(0.8)],
                                startPoint: .leading, endPoint: .trailing
                            ))
                            .frame(width: geometry.size.width * min(1, Double(done) / Double(max(total, 1))))
                            .shadow(color: Theme.accentA.opacity(0.35), radius: 5, y: 1)
                    }
                }
                .frame(height: 6)

                if let job = downloads.jobs[playlist.id] {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .center, spacing: 8) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Скачивание \(job.done + job.failed) из \(job.total)")
                                    .font(.caption.weight(.bold).monospacedDigit())
                                    .foregroundStyle(.primary)
                                Text(job.current.isEmpty ? "Подготовка файлов…" : job.current)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 4)
                            Button { downloads.cancel(playlist.id) } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(.primary.opacity(0.78))
                                    .frame(width: 32, height: 32)
                                    .background(Color.white.opacity(0.09), in: Circle())
                                    .overlay(Circle().stroke(Color.white.opacity(0.10), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Остановить скачивание")
                        }
                        if job.failed > 0 {
                            Label("Не удалось скачать: \(job.failed)", systemImage: "exclamationmark.triangle.fill")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.orange)
                        }
                    }
                    .padding(12)
                    .background(Color.black.opacity(0.13), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color.white.opacity(0.07), lineWidth: 1))
                } else {
                    HStack(spacing: 10) {
                        Button {
                            downloads.start(playlistID: playlist.id, library: library)
                        } label: {
                            HStack(spacing: 7) {
                                Image(systemName: done == total ? "checkmark.circle.fill" : "arrow.down.circle.fill")
                                    .foregroundStyle(Color.white)
                                Text(done == total ? "Всё скачано" : (done == 0 ? "Скачать все" : "Докачать"))
                                    .foregroundStyle(Color.white)
                            }
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.82)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, minHeight: 40)
                            .background(Theme.accentGradient, in: Capsule())
                            .overlay(Capsule().stroke(Color.white.opacity(0.24), lineWidth: 0.7))
                            .shadow(color: Theme.accentA.opacity(0.28), radius: 8, y: 3)
                        }
                        .buttonStyle(.plain)
                        .layoutPriority(1)
                        .disabled(done == total)

                        if done > 0 {
                            Button(role: .destructive) {
                                confirmRemove = true
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 15, weight: .semibold))
                                    .frame(width: 40, height: 40)
                                    .foregroundStyle(.red.opacity(0.9))
                                    .background(Color.red.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.red.opacity(0.22), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Удалить скачанные файлы")
                        }
                    }
                    if let result = downloads.results[playlist.id] {
                        Text(result)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 2)
                    }
                }
            }
            .padding(16)
            .background {
                ZStack {
                    cardShape.fill(LinearGradient(
                        colors: [
                            Color(red: 0.13, green: 0.10, blue: 0.22).opacity(0.98),
                            Theme.accentA.opacity(0.17),
                            Theme.accentB.opacity(0.16),
                            Color(red: 0.09, green: 0.08, blue: 0.17).opacity(0.98)
                        ],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ))
                    cardShape.stroke(
                        LinearGradient(
                            colors: [Theme.accentA.opacity(0.34), Color.white.opacity(0.12), Theme.accentB.opacity(0.22)],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
                }
                .shadow(color: Theme.accentA.opacity(0.10), radius: 18, y: 8)
            }
            .padding(.horizontal, 18)
            .confirmationDialog("Удалить скачанные файлы?", isPresented: $confirmRemove, titleVisibility: .visible) {
                Button("Удалить \(done) файлов", role: .destructive) {
                    let count = library.removeDownloads(in: playlist.id)
                    onNotice(Notice(title: "Готово", text: "Удалено офлайн-файлов: \(count). Треки остались в плейлисте."))
                }
                Button("Отмена", role: .cancel) {}
            } message: {
                Text("Будут удалены только локальные аудиокопии. Сами треки останутся в плейлисте и смогут воспроизводиться онлайн.")
            }
        }
    }
}

private struct AnimatedTrackGradientText: View {
    let value: String
    let font: Font

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            let shift = (sin(time * 0.9) + 1) / 2
            Text(value)
                .font(font)
                .lineLimit(1)
                .foregroundStyle(
                    LinearGradient(
                        colors: [
                            Color(red: 1.0, green: 0.68, blue: 0.86),
                            Color(red: 1.0, green: 0.78, blue: 0.91),
                            Color(red: 0.82, green: 0.70, blue: 1.0),
                            Color(red: 0.91, green: 0.78, blue: 1.0),
                            Color(red: 1.0, green: 0.68, blue: 0.86)
                        ],
                        startPoint: UnitPoint(x: shift - 0.65, y: 0),
                        endPoint: UnitPoint(x: shift + 0.65, y: 1)
                    )
                )
                .shadow(color: Color(red: 1.0, green: 0.58, blue: 0.82).opacity(0.20), radius: 3, y: 0)
        }
        .accessibilityLabel(value)
    }
}



struct TrackRow: View {
    let track: Track
    let isCurrent: Bool
    let isPlaying: Bool
    @AppStorage("app.spectrum.playlist.enabled") private var spectrumEnabled = false

    private var offlineAvailable: Bool {
        track.localFilename != nil && (track.isOfflineDownload == true || track.vkAudioId != nil || track.source == .yandex)
    }

    var body: some View {
        HStack(spacing: 11) {
            Group {
                if isCurrent && isPlaying {
                    AnimatedTrackCover(track: track, size: 48)
                } else {
                    TrackCover(track: track, size: 48)
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 0.7))
            VStack(alignment: .leading, spacing: 4) {
                if isCurrent && isPlaying {
                    AnimatedTrackGradientText(
                        value: track.title,
                        font: .subheadline.weight(.bold)
                    )
                } else {
                    Text(track.title)
                        .lineLimit(1)
                        .font(.subheadline.weight(isCurrent ? .bold : .semibold))
                        .foregroundStyle(isCurrent ? Color.white : Color.primary)
                        .shadow(color: .black.opacity(isCurrent ? 0.55 : 0), radius: 3, y: 1)
                }
                if isCurrent && isPlaying {
                    AnimatedTrackGradientText(value: track.artist, font: .caption)
                } else {
                    Text(track.artist)
                        .font(.caption)
                        .foregroundStyle(isCurrent ? Color.white.opacity(0.78) : Color.secondary)
                        .lineLimit(1)
                }
                if track.source == .appleMusic {
                    Label("Apple Music", systemImage: "apple.logo")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.accentB)
                        .lineLimit(1)
                } else if !track.isPlayable {
                    Label("Нужен звук", systemImage: "link.badge.plus")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.orange)
                        .lineLimit(1)
                } else if track.source == .yandex && !offlineAvailable {
                    Label("Яндекс", systemImage: "music.note")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.accentB)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .layoutPriority(1)

            HStack(spacing: 6) {
                if isCurrent {
                    Image(systemName: isPlaying ? "waveform" : "play.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.accentA)
                        .symbolEffect(.variableColor.iterative, options: .repeating, isActive: isPlaying)
                        .accessibilityLabel(isPlaying ? "Сейчас играет" : "Воспроизведение приостановлено")
                }
                if offlineAvailable {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.green)
                        .accessibilityLabel("Трек загружен")
                }
                Text(formatTime(Double(track.duration)))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(isCurrent ? Color.white.opacity(0.86) : .secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(isCurrent ? 0.12 : 0.075), in: Capsule())
            }
            .fixedSize()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isCurrent
                        ? LinearGradient(colors: [Theme.bgTop.opacity(0.94), Theme.bgBottom.opacity(0.88)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing)
                        : LinearGradient(colors: [Color.white.opacity(0.075), Color.white.opacity(0.035)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                if isCurrent {
                    LinearGradient(colors: [
                        Theme.accentA.opacity(isPlaying ? 0.16 : 0.08),
                        Theme.accentB.opacity(isPlaying ? 0.19 : 0.09)
                    ], startPoint: .leading, endPoint: .trailing)
                    .blur(radius: 18)
                    if spectrumEnabled {
                        SpectrumAnalyzerBackground(isActive: isPlaying)
                            .opacity(isPlaying ? 0.58 : 0.24)
                    }
                    LinearGradient(colors: [
                        Theme.bgTop.opacity(0.58),
                        Theme.bgBottom.opacity(0.18)
                    ], startPoint: .leading, endPoint: .trailing)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(.horizontal, 3)
            .padding(.vertical, 1)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(isCurrent && isPlaying
                    ? Theme.accentGradient
                    : (isCurrent
                        ? LinearGradient(colors: [Theme.accentA.opacity(0.62), Theme.accentB.opacity(0.50)],
                                         startPoint: .leading, endPoint: .trailing)
                        : LinearGradient(colors: [Color.white.opacity(0.16), Color.white.opacity(0.075)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing)), lineWidth: isCurrent && isPlaying ? 1.5 : 0.9)
                .shadow(color: isCurrent && isPlaying ? Theme.accentA.opacity(0.42) : .clear,
                        radius: isCurrent && isPlaying ? 8 : 0)
                .padding(.horizontal, 3)
                .padding(.vertical, 1)
        }
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .opacity(track.isPlayable ? 1 : 0.78)
        .animation(.easeInOut(duration: 0.22), value: isCurrent)
    }
}


private struct SpectrumAnalyzerBackground: View {
    let isActive: Bool

    private func fallbackLevel(index: Int, phase: Double) -> CGFloat {
        let x = Double(index)
        let envelope = 0.20 + 0.80 * abs(sin(x * 0.19 + phase * 0.82))
        let ripple = 0.25 + 0.75 * abs(sin(x * 0.43 - phase * 1.35))
        let lowBias = 0.38 + 0.62 * exp(-pow((x - 8.0) / 13.0, 2.0))
        return CGFloat(min(0.96, max(0.06, envelope * ripple * lowBias)))
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12.0, paused: !isActive)) { timeline in
            Canvas { context, size in
                guard size.width > 0, size.height > 0 else { return }
                let count = SpectrumModel.barCount
                let gap: CGFloat = 2.0
                let barWidth = max(1, (size.width - CGFloat(count - 1) * gap) / CGFloat(count))
                let phase = timeline.date.timeIntervalSinceReferenceDate
                
                let spectrum = SpectrumModel.shared
                let bars = spectrum.bars
                let hasRealFrames = !spectrum.history.isEmpty
                var barsPath = Path()

                for index in 0..<count {
                    let measured = CGFloat(bars[index])
                    let level = hasRealFrames ? max(0.035, measured) : fallbackLevel(index: index, phase: phase)
                    let barHeight = max(3, size.height * min(0.96, level * 1.08))
                    let x = CGFloat(index) * (barWidth + gap)
                    let rect = CGRect(x: x, y: size.height - barHeight, width: barWidth, height: barHeight)
                    barsPath.addRoundedRect(in: rect, cornerSize: CGSize(width: min(barWidth * 0.48, 3.5), height: min(barWidth * 0.48, 3.5)))
                }
                let gradient = Gradient(colors: [
                    Color(red: 0.22, green: 0.86, blue: 1.0).opacity(0.34),
                    Color(red: 0.42, green: 0.42, blue: 1.0).opacity(0.82),
                    Color(red: 0.88, green: 0.36, blue: 1.0).opacity(0.94)
                ])
                context.fill(barsPath, with: .linearGradient(
                    gradient,
                    startPoint: CGPoint(x: 0, y: size.height),
                    endPoint: CGPoint(x: 0, y: 0)
                ))
            }
        }
        .accessibilityHidden(true)
    }
}



struct MiniPlayer: View {
    @EnvironmentObject var player: PlayerManager
    @EnvironmentObject var clock: PlaybackClock
    @AppStorage("app.spectrum.mini.enabled") private var spectrumEnabled = false
    let onTap: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                AnimatedTrackCover(track: player.currentTrack, size: 46)
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color.white.opacity(0.14), lineWidth: 0.8))
                VStack(alignment: .leading, spacing: 3) {
                    Text(player.currentTrack?.title ?? "").font(.subheadline.weight(.semibold)).lineLimit(1)
                    if let error = player.errorMessage {
                        Text(error).font(.caption2).foregroundStyle(.red).lineLimit(2)
                    } else {
                        Text(player.currentTrack?.artist ?? "").font(.caption)
                            .foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                Button {
                    Theme.haptic(.soft)
                    player.previous()
                } label: {
                    Image(systemName: "backward.fill").font(.title3).foregroundStyle(Color.white)
                        .frame(width: 34, height: 40)
                }
                .accessibilityLabel("Предыдущий трек")
                if player.isLoading {
                    ProgressView().frame(width: 40, height: 40)
                } else {
                    Button {
                        Theme.haptic()
                        player.togglePlay()
                    } label: {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.headline).foregroundStyle(Color.white)
                            .frame(width: 40, height: 40)
                            .background(Theme.accentGradient, in: Circle())
                            .shadow(color: Theme.accentA.opacity(0.36), radius: 9, y: 3)
                    }
                }
                Button { player.next() } label: {
                    Image(systemName: "forward.fill").font(.title3).foregroundStyle(Color.white)
                        .frame(width: 34, height: 40)
                }
                .accessibilityLabel("Следующий трек")
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 5)

            if spectrumEnabled {
                SpectrumAnalyzerBackground(isActive: player.isPlaying)
                    .frame(height: 22)
                    .padding(.horizontal, 14)
                    .opacity(player.isPlaying ? 0.78 : 0.32)
                    .padding(.bottom, 5)
            }

            GeometryReader { g in
                let progress = clock.duration > 0 ? min(1, clock.currentTime / clock.duration) : 0
                Capsule().fill(Color.white.opacity(0.10))
                Capsule().fill(Theme.accentGradient)
                    .frame(width: g.size.width * progress, height: 3)
            }
            .frame(height: 3)
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
        }
        .background {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Theme.accentGradient.opacity(0.12))
                        .blur(radius: 18)
                        .padding(8)
                }
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .stroke(player.isPlaying ? Theme.accentA.opacity(0.52) : Color.white.opacity(0.12), lineWidth: 1))
        .shadow(color: Theme.accentB.opacity(player.isPlaying ? 0.18 : 0.07), radius: 18, y: 7)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }
}

struct FullPlayerView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var player: PlayerManager
    @AppStorage("app.spectrum.full.enabled") private var spectrumEnabled = true
    @EnvironmentObject var clock: PlaybackClock
    @EnvironmentObject var library: LibraryStore
    @State private var scrubbing = false
    @State private var scrubValue = 0.0
    @State private var showQueue = false
    @State private var showSleepTimer = false
    @State private var coverDragOffset: CGFloat = 0
    @State private var showTrackTransfer = false
    @State private var transferMovesTrack = false
    @State private var editCurrentTrack: Track?
    @State private var linkCurrentTrack: Track?

    private var currentTrackPlaylist: Playlist? {
        guard let track = player.currentTrack else { return nil }
        return library.playlists.first { playlist in playlist.tracks.contains { $0.id == track.id } }
    }

    private var currentTrackHasOfflineCopy: Bool {
        guard let track = player.currentTrack, track.localFilename != nil else { return false }
        return track.isOfflineDownload == true || track.vkAudioId != nil
            || track.source == .yandex || track.source == .spotify
    }

    private func rateLabel(_ r: Float) -> String {
        r == 1 ? "Обычная (1×)" : String(format: "%g×", r)
    }

    private var displayedTime: Double {
        scrubbing ? scrubValue : clock.currentTime
    }

    private var seekBar: some View {
        GeometryReader { geometry in
            let width = max(geometry.size.width, 1)
            let duration = max(clock.duration, 1)
            let progress = min(1, max(0, displayedTime / duration))
            let knobX = width * progress
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.13))
                    .frame(height: 7)
                Capsule().fill(Theme.accentGradient)
                    .frame(width: max(7, knobX), height: 7)
                Circle()
                    .fill(Color.white)
                    .frame(width: 19, height: 19)
                    .shadow(color: Theme.accentA.opacity(0.72), radius: 9, y: 0)
                    .shadow(color: Theme.accentB.opacity(0.42), radius: 15, y: 2)
                    .position(x: min(width - 9.5, max(9.5, knobX)), y: geometry.size.height / 2)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard clock.duration > 0 else { return }
                        scrubbing = true
                        let fraction = min(1, max(0, value.location.x / width))
                        scrubValue = fraction * clock.duration
                    }
                    .onEnded { _ in
                        guard clock.duration > 0 else { scrubbing = false; return }
                        player.seek(to: scrubValue)
                        scrubbing = false
                    }
            )
        }
        .frame(height: 28)
    }

    var body: some View {
        VStack(spacing: 14) {
            Spacer(minLength: 2)
            ZStack {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(LinearGradient(colors: [Color.white.opacity(0.10), Color.white.opacity(0.025)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 316, height: 316)
                    .overlay(RoundedRectangle(cornerRadius: 32, style: .continuous)
                        .stroke(LinearGradient(colors: [
                            Theme.accentA.opacity(0.38), Theme.accentB.opacity(0.34)
                        ], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1))
                AnimatedTrackCover(track: player.currentTrack, size: 292)
                    .shadow(color: Theme.accentA.opacity(0.22), radius: 26, y: 14)
                    .offset(x: coverDragOffset)
                    .scaleEffect(player.isPlaying ? 1 : 0.96)
                    .animation(AppPreferences.coverAnimationEnabled ? .spring(response: 0.5, dampingFraction: 0.72) : .none,
                               value: player.isPlaying)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 316)
            .overlay {
                HStack {
                    Button {
                        Theme.haptic(.soft)
                        player.previousTrack()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 25, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.43))
                            .frame(width: 48, height: 72)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Предыдущий трек")
                    Spacer(minLength: 0)
                    Button {
                        Theme.haptic(.soft)
                        player.next()
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 25, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.43))
                            .frame(width: 48, height: 72)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Следующий трек")
                }
                
                
                .padding(.horizontal, -20)
                .padding(.horizontal, 4)
                .shadow(color: .black.opacity(0.16), radius: 7)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 12)
                    .onChanged { value in
                        let horizontal = value.translation.width
                        let vertical = value.translation.height
                        guard abs(horizontal) > abs(vertical) * 1.15 else { return }
                        coverDragOffset = horizontal
                    }
                    .onEnded { value in
                        let horizontal = value.translation.width
                        let vertical = value.translation.height
                        if vertical > 72 && vertical > abs(horizontal) * 1.15 {
                            Theme.haptic(.soft)
                            dismiss()
                            return
                        }
                        guard abs(horizontal) > 65, abs(horizontal) > abs(vertical) * 1.25 else {
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                                coverDragOffset = 0
                            }
                            return
                        }
                        Theme.haptic(.soft)
                        let direction: CGFloat = horizontal < 0 ? -1 : 1
                        withAnimation(.easeOut(duration: 0.18), completionCriteria: .logicallyComplete) {
                            coverDragOffset = direction * UIScreen.main.bounds.width
                        } completion: {
                            if direction < 0 { player.next() } else { player.previousTrack() }
                            coverDragOffset = -direction * UIScreen.main.bounds.width
                            withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
                                coverDragOffset = 0
                            }
                        }
                    }
            )
            .accessibilityHint("Проведи влево или вправо, чтобы переключить трек")

            if spectrumEnabled {
                SpectrumAnalyzerBackground(isActive: player.isPlaying)
                    .frame(height: 26)
                    .padding(.horizontal, 16)
            }

            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(player.currentTrack?.title ?? "").font(.title3.bold()).lineLimit(2)
                    Text(player.currentTrack?.artist ?? "").font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                if let t = player.currentTrack {
                    let fav = library.isFavorite(t)
                    Button {
                        Theme.haptic()
                        library.toggleFavorite(t)
                    } label: {
                        Image(systemName: fav ? "heart.fill" : "heart")
                            .font(.title2)
                            .foregroundStyle(fav ? Theme.accentA : Color.white)
                            .frame(width: 42, height: 42)
                            .background(Color.white.opacity(0.07), in: Circle())
                    }
                    Menu {
                        if t.isPlayable {
                            Button("Играть следующим", systemImage: "text.insert") { player.playNext(t) }
                            Button("Добавить в очередь", systemImage: "text.append") { player.enqueue(t) }
                        }
                        Button(library.isFavorite(t) ? "Убрать из избранного" : "В избранное",
                               systemImage: library.isFavorite(t) ? "heart.slash" : "heart") {
                            library.toggleFavorite(t)
                        }
                        Button("Изменить название и исполнителя", systemImage: "pencil") {
                            editCurrentTrack = t
                        }
                        if let source = currentTrackPlaylist {
                            if t.source == .yandex || !t.isPlayable {
                                Button("Привязать звук (VK или файл)", systemImage: "link.badge.plus") {
                                    linkCurrentTrack = t
                                }
                            }
                            if let value = t.ymURL, let url = URL(string: value) {
                                Button("Открыть в Яндекс Музыке", systemImage: "arrow.up.forward.app") {
                                    UIApplication.shared.open(url)
                                }
                            }
                            if let value = t.appleMusicURL, let url = URL(string: value) {
                                Button("Открыть в Apple Music", systemImage: "apple.logo") {
                                    UIApplication.shared.open(url)
                                }
                            }
                            if let value = t.spotifyURL, let url = URL(string: value) {
                                Button("Открыть в Spotify", systemImage: "music.note") {
                                    UIApplication.shared.open(url)
                                }
                            }
                            Divider()
                            Button("Переместить в плейлист", systemImage: "arrowshape.turn.up.right") {
                                transferMovesTrack = true
                                showTrackTransfer = true
                            }
                            Button("Скопировать в плейлист", systemImage: "doc.on.doc") {
                                transferMovesTrack = false
                                showTrackTransfer = true
                            }
                            Button("Удалить из плейлиста", systemImage: "trash", role: .destructive) {
                                library.deleteTracks(ids: [t.id], in: source.id)
                            }
                            if currentTrackHasOfflineCopy {
                                Button("Удалить скачанный файл", systemImage: "arrow.down.circle", role: .destructive) {
                                    _ = library.removeDownload(trackID: t.id, in: source.id)
                                }
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(Color.white)
                            .frame(width: 42, height: 42)
                            .background(Color.white.opacity(0.07), in: Circle())
                    }
                    .accessibilityLabel("Настройки трека")
                }
            }

            VStack(spacing: 10) {
                VStack(spacing: 0) {
                    seekBar
                    HStack {
                        Text(formatTime(displayedTime))
                        Spacer()
                        Text(formatTime(clock.duration))
                    }
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                }

                HStack(spacing: 26) {
                    Button { player.shuffle.toggle() } label: {
                        Image(systemName: "shuffle")
                            .foregroundStyle(player.shuffle ? Theme.accentA : Color.secondary)
                    }
                    Button { player.previous() } label: { Image(systemName: "backward.fill").font(.title2) }
                    Button {
                        Theme.haptic(.medium)
                        player.togglePlay()
                    } label: {
                        ZStack {
                            Circle().fill(Theme.accentGradient).frame(width: 68, height: 68)
                                .shadow(color: Theme.accentA.opacity(0.45), radius: 14, y: 5)
                            if player.isLoading {
                                ProgressView().tint(.white)
                            } else {
                                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                    .font(.system(size: 27)).foregroundStyle(Color.white)
                            }
                        }
                    }
                    Button { player.next() } label: { Image(systemName: "forward.fill").font(.title2) }
                    Button { player.cycleRepeat() } label: {
                        Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat")
                            .foregroundStyle(player.repeatMode == .off ? Color.secondary : Theme.accentA)
                    }
                }
                .font(.title2)
                .foregroundStyle(Color.white)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .glassCard(corner: 22)

            HStack(spacing: 10) {
                Button { showQueue = true } label: { Label("Очередь", systemImage: "list.bullet") }
                    .buttonStyle(SoftButtonStyle())
                Button { showSleepTimer = true } label: { Label("Таймер", systemImage: "moon.zzz") }
                    .buttonStyle(SoftButtonStyle())
                Menu {
                    Picker("Скорость", selection: $player.playbackRate) {
                        ForEach([Float(0.75), 1.0, 1.25, 1.5, 2.0], id: \.self) { r in
                            Text(rateLabel(r)).tag(r)
                        }
                    }
                } label: {
                    Image(systemName: "speedometer")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.white)
                        .frame(width: 44, height: 40)
                        .background(Color.white.opacity(0.12), in: Capsule())
                }
                .accessibilityLabel("Скорость воспроизведения")
            }

            if let remaining = clock.sleepRemaining {
                Text("Таймер сна: \(formatTime(remaining))").font(.caption).foregroundStyle(.secondary)
            } else if player.sleepAfterTrack {
                Text("Остановится после этого трека").font(.caption).foregroundStyle(.secondary)
            }
            if player.playbackRate != 1 {
                Text("Скорость \(String(format: "%g×", player.playbackRate))").font(.caption).foregroundStyle(.secondary)
            }
            if let error = player.errorMessage {
                Text(error).font(.caption).foregroundStyle(.red).multilineTextAlignment(.center)
            }
            Spacer(minLength: 2)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background {
            ZStack(alignment: .bottom) {
                AppBackground()
                TrackCover(track: player.currentTrack, size: 700, corner: 0)
                    .blur(radius: 82)
                    .opacity(0.32)
                VStack(spacing: 0) {
                    Spacer()
                    if spectrumEnabled {
                        SpectrumAnalyzerBackground(isActive: player.isPlaying)
                            .frame(height: 190)
                            .opacity(player.isPlaying ? 0.30 : 0.08)
                            .mask(LinearGradient(colors: [.clear, .white, .white.opacity(0.15)],
                                                 startPoint: .top, endPoint: .bottom))
                            .padding(.horizontal, 12)
                            .padding(.bottom, 24)
                    }
                }
                .allowsHitTesting(false)
                RadialGradient(colors: [Theme.accentA.opacity(player.isPlaying ? 0.13 : 0.04), .clear],
                               center: .bottom, startRadius: 12, endRadius: 360)
            }
            .clipped()
            .ignoresSafeArea()
        }
        .preferredColorScheme(.dark)
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $showQueue) { QueueView() }
        .sheet(isPresented: $showSleepTimer) { SleepTimerSheet() }
        .sheet(item: $editCurrentTrack) { track in
            if let source = currentTrackPlaylist {
                TrackEditSheet(playlistID: source.id, track: track)
            }
        }
        .sheet(item: $linkCurrentTrack) { track in
            if let source = currentTrackPlaylist {
                TrackLinkSheet(playlistID: source.id, track: track)
            }
        }
        .sheet(isPresented: $showTrackTransfer) {
            NavigationStack {
                List {
                    let destinations = library.orderedPlaylists.filter { $0.id != currentTrackPlaylist?.id }
                    if destinations.isEmpty {
                        Text("Нет других плейлистов").foregroundStyle(.secondary)
                    } else {
                        ForEach(destinations) { destination in
                            Button {
                                guard let track = player.currentTrack,
                                      let source = currentTrackPlaylist else { return }
                                _ = library.transferTracks(
                                    ids: [track.id],
                                    from: source.id,
                                    to: destination.id,
                                    move: transferMovesTrack
                                )
                                showTrackTransfer = false
                            } label: {
                                HStack(spacing: 12) {
                                    PlaylistCover(playlist: destination).frame(width: 42)
                                    Text(destination.title).foregroundStyle(.primary)
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .scrollContentBackground(.hidden)
                .background { AppBackground() }
                .navigationTitle(transferMovesTrack ? "Переместить трек" : "Скопировать трек")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Готово") { showTrackTransfer = false }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
    }
}



struct SleepTimerSheet: View {
    @EnvironmentObject var player: PlayerManager
    @EnvironmentObject var clock: PlaybackClock
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Остановить воспроизведение") {
                    ForEach([15, 30, 45, 60], id: \.self) { minutes in
                        Button {
                            player.setSleepTimer(minutes: minutes)
                            dismiss()
                        } label: {
                            HStack {
                                Text("\(minutes) минут")
                                Spacer()
                                if clock.sleepRemaining != nil && abs((clock.sleepRemaining ?? 0) - Double(minutes * 60)) < 2 {
                                    Image(systemName: "checkmark").foregroundStyle(Theme.accentA)
                                }
                            }
                        }
                    }
                    Button("После этого трека") {
                        player.sleepAfterCurrentTrack()
                        dismiss()
                    }
                }
                if clock.sleepRemaining != nil || player.sleepAfterTrack {
                    Section {
                        Button("Выключить таймер", role: .destructive) {
                            player.setSleepTimer(minutes: nil)
                            dismiss()
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
            .navigationTitle("Таймер сна")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
        .preferredColorScheme(.dark)
    }
}



struct QueueView: View {
    @EnvironmentObject var player: PlayerManager
    @Environment(\.dismiss) private var dismiss
    @State private var isEditing = false

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(player.queue.enumerated()), id: \.element.id) { index, track in
                    let isCurrent = index == player.position
                    TrackRow(track: track, isCurrent: isCurrent, isPlaying: isCurrent && player.isPlaying)
                        .contentShape(Rectangle())
                        .onTapGesture { player.jump(to: index) }
                        .listRowInsets(EdgeInsets(top: 2, leading: 12, bottom: 2, trailing: 12))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            if !isEditing {
                                Button(role: .destructive) {
                                    player.removeFromQueue(at: IndexSet(integer: index))
                                } label: {
                                    Label("Удалить", systemImage: "trash")
                                }
                            }
                        }
                }
                .onMove { player.moveInQueue(from: $0, to: $1) }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.editMode, .constant(isEditing ? .active : .inactive))
            .background { AppBackground() }
            .navigationTitle("Очередь")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(isEditing ? "Готово" : "Изменить") { isEditing.toggle() }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Menu {
                        Button("Очистить очередь", systemImage: "trash", role: .destructive) {
                            player.clearUpcoming()
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    Button("Готово") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}



struct LinkWizardSheet: View {
    let playlistID: UUID
    @EnvironmentObject var library: LibraryStore
    @Environment(\.dismiss) private var dismiss
    @State private var skipped = Set<UUID>()
    @State private var manual = ""
    @State private var isBusy = false
    @State private var message: String?

    private var queue: [Track] {
        (library.playlist(id: playlistID)?.tracks ?? []).filter { !$0.isPlayable && !skipped.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let track = queue.first {
                        stepView(track)
                    } else {
                        VStack(spacing: 12) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 56)).foregroundStyle(Theme.accentGradient)
                            Text("Готово").font(.title3.bold())
                            Text(skipped.isEmpty
                                 ? "У всех треков есть звук. Теперь плейлист можно скачать для офлайн."
                                 : "Пропущено треков: \(skipped.count). Их можно привязать позже.")
                                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                            Button("Закрыть") { dismiss() }.buttonStyle(GradientButtonStyle())
                        }
                        .padding(.top, 40)
                    }
                }
                .padding(24)
            }
            .background { AppBackground() }
            .navigationTitle("Привязка звука")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Закрыть") { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func stepView(_ track: Track) -> some View {
        VStack(spacing: 16) {
            Text("Осталось: \(queue.count)").font(.footnote).foregroundStyle(.secondary)
            TrackCover(track: track, size: 140)
                .shadow(color: .black.opacity(0.4), radius: 16, y: 8)
            VStack(spacing: 4) {
                Text(track.title).font(.headline).multilineTextAlignment(.center)
                Text(track.artist).foregroundStyle(.secondary)
            }
            Text("1. Нажми «Найти в VK» и скопируй ссылку на нужный трек.\n2. Вернись сюда и нажми «Вставить». Следующий трек откроется сам.")
                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)

            Button { openSearch(track) } label: { Label("Найти в VK", systemImage: "magnifyingglass") }
                .buttonStyle(GradientButtonStyle())

            PasteButton(payloadType: String.self) { strings in
                if let s = strings.first { attach(s, to: track) }
            }
            .buttonBorderShape(.capsule)
            .tint(Theme.accentA)
            .disabled(isBusy)

            HStack(spacing: 8) {
                TextField("или вставь ссылку сюда", text: $manual)
                    .textFieldStyle(GlassTextFieldStyle())
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Привязать") { attach(manual, to: track) }
                    .buttonStyle(SoftButtonStyle())
                    .disabled(manual.trimmingCharacters(in: .whitespaces).isEmpty || isBusy)
            }

            Button("Пропустить трек") { skipped.insert(track.id); message = nil }
                .font(.subheadline).foregroundStyle(.secondary)

            if isBusy { ProgressView() }
            if let message { Text(message).font(.footnote).foregroundStyle(.red).multilineTextAlignment(.center) }
        }
    }

    private func openSearch(_ track: Track) {
        let query = "\(track.artist) \(track.title)"
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&+=#")
        let encoded = query.addingPercentEncoding(withAllowedCharacters: allowed) ?? query
        if let url = URL(string: "https://vk.ru/audio?q=\(encoded)") { UIApplication.shared.open(url) }
    }

    private func attach(_ link: String, to track: Track) {
        isBusy = true
        message = nil
        Task {
            do {
                try await library.linkVKTrack(trackID: track.id, in: playlistID, url: link)
                manual = ""
            } catch {
                message = error.localizedDescription
            }
            isBusy = false
        }
    }
}

struct SpotifyAccountPlaylistsSheet: View {
    @EnvironmentObject private var library: LibraryStore
    @Environment(\.dismiss) private var dismiss
    @State private var playlists: [SpotifyAccountPlaylist] = []
    @State private var selected = Set<String>()
    @State private var isLoading = true
    @State private var isImporting = false
    @State private var includeSavedTracks = true
    @State private var errorMessage: String?
    @State private var resultMessage: String?

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView("Загружаем плейлисты Spotify…").frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let errorMessage {
                    ContentUnavailableView {
                        Label("Не удалось загрузить Spotify", systemImage: "exclamationmark.triangle")
                    } description: { Text(errorMessage) } actions: {
                        Button("Повторить") { load() }.buttonStyle(GradientButtonStyle())
                    }
                } else {
                    VStack(spacing: 0) {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Медиатека Spotify").font(.headline)
                                Text("\(playlists.count) плейлистов · выбрано \(selected.count)")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button(selected.count == playlists.count ? "Снять всё" : "Выбрать все") {
                                selected = selected.count == playlists.count ? [] : Set(playlists.map(\.id))
                            }
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accentA)
                        }.padding(16)
                        Toggle("Импортировать сохранённые треки", isOn: $includeSavedTracks)
                            .padding(.horizontal, 18).padding(.bottom, 8)
                        List(playlists) { item in
                            Button {
                                if selected.contains(item.id) { selected.remove(item.id) }
                                else { selected.insert(item.id) }
                            } label: {
                                HStack(spacing: 12) {
                                    AsyncImage(url: item.coverURL.flatMap(URL.init(string:))) { phase in
                                        if let image = phase.image { image.resizable().scaledToFill() }
                                        else { RoundedRectangle(cornerRadius: 9).fill(Theme.accentA.opacity(0.16)).overlay(Image(systemName: "music.note")) }
                                    }
                                    .frame(width: 48, height: 48).clipShape(RoundedRectangle(cornerRadius: 9))
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(item.title).foregroundStyle(.primary).lineLimit(2)
                                        Text("\(item.trackCount) треков").font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: selected.contains(item.id) ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(selected.contains(item.id) ? Theme.accentA : .secondary)
                                }
                            }
                            .listRowBackground(Color.white.opacity(0.045))
                            .listRowSeparator(.hidden)
                        }
                        .listStyle(.plain).scrollContentBackground(.hidden)
                        if let resultMessage {
                            Text(resultMessage).font(.footnote).foregroundStyle(.secondary)
                                .multilineTextAlignment(.center).padding(.horizontal, 16)
                        }
                        Button { importSelected() } label: {
                            if isImporting { ProgressView().tint(.white).frame(maxWidth: .infinity) }
                            else { Label("Импортировать выбранное · \(selected.count)", systemImage: "arrow.down.to.line").frame(maxWidth: .infinity) }
                        }
                        .buttonStyle(GradientButtonStyle())
                        .disabled(isImporting || (selected.isEmpty && !includeSavedTracks))
                        .padding(16)
                    }
                }
            }
            .background { AppBackground() }
            .navigationTitle("Плейлисты Spotify")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Закрыть") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { load() } label: { Image(systemName: "arrow.clockwise") }
                        .disabled(isLoading || isImporting)
                }
            }
        }
        .task { load() }
        .preferredColorScheme(.dark)
    }

    private func load() {
        guard !isLoading || playlists.isEmpty else { return }
        isLoading = true
        errorMessage = nil
        Task {
            do {
                playlists = try await SpotifyClient.shared.fetchAccountPlaylists()
                selected = Set(playlists.map(\.id))
            } catch { errorMessage = error.localizedDescription }
            isLoading = false
        }
    }

    private func importSelected() {
        isImporting = true
        resultMessage = nil
        Task {
            var imported = 0
            var failed: [String] = []
            for item in playlists where selected.contains(item.id) {
                do { _ = try await library.importSpotifyPlaylist(item); imported += 1 }
                catch { failed.append("\(item.title): \(error.localizedDescription)") }
            }
            if includeSavedTracks {
                do { _ = try await library.importSpotifySavedTracks() }
                catch { failed.append("Сохранённые треки: \(error.localizedDescription)") }
            }
            resultMessage = "Импортировано плейлистов: \(imported). Ошибок: \(failed.count)." +
                (failed.isEmpty ? "" : "\n" + failed.joined(separator: "\n"))
            isImporting = false
        }
    }
}

