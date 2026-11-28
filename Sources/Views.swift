import SwiftUI
import UniformTypeIdentifiers

struct Notice: Identifiable {
    let id = UUID()
    let title: String
    let text: String
}

// MARK: - Корень

struct RootView: View {
    @EnvironmentObject var player: PlayerManager
    @EnvironmentObject var library: LibraryStore
    @State private var showPlayer = false

    var body: some View {
        NavigationStack {
            PlaylistsView()
        }
        .tint(Theme.accentA)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if player.currentTrack != nil {
                MiniPlayer { showPlayer = true }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 6)
            }
        }
        .overlay {
            if let busy = library.busy { BusyCard(state: busy) }
        }
        .sheet(isPresented: $showPlayer) { FullPlayerView() }
        .preferredColorScheme(.dark)
    }
}

struct BusyCard: View {
    let state: BusyState

    var body: some View {
        VStack(spacing: 12) {
            if let f = state.fraction {
                ProgressView(value: f).tint(Theme.accentA)
            } else {
                ProgressView()
            }
            Text(state.title).font(.subheadline).multilineTextAlignment(.center)
        }
        .padding(20)
        .frame(width: 260)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(radius: 20)
    }
}

// MARK: - Список плейлистов

struct PlaylistsView: View {
    @EnvironmentObject var library: LibraryStore
    @State private var showImport = false
    @State private var showNewLocal = false
    @State private var showFolderImporter = false
    @State private var showEQ = false
    @State private var linkText = ""
    @State private var newTitle = ""
    @State private var isImporting = false
    @State private var notice: Notice?

    private let columns = [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)]

    var body: some View {
        ScrollView {
            if library.playlists.isEmpty && !isImporting {
                emptyState
            } else {
                LazyVGrid(columns: columns, spacing: 22) {
                    ForEach(library.playlists) { playlist in
                        NavigationLink(value: playlist.id) {
                            PlaylistCard(playlist: playlist)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Удалить", systemImage: "trash", role: .destructive) {
                                library.deletePlaylist(id: playlist.id)
                            }
                        }
                    }
                }
                .padding(16)
            }
        }
        .background { AppBackground() }
        .navigationTitle("Музыка")
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationDestination(for: UUID.self) { PlaylistDetailView(playlistID: $0) }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { showEQ = true } label: { Image(systemName: "slider.vertical.3") }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Импорт из VK", systemImage: "link") { linkText = ""; showImport = true }
                    Button("Импортировать папки", systemImage: "folder") { showFolderImporter = true }
                    Button("Новый плейлист", systemImage: "plus.rectangle.on.folder") { newTitle = ""; showNewLocal = true }
                } label: {
                    Image(systemName: "plus.circle.fill").font(.title3)
                }
            }
        }
        .overlay {
            if isImporting {
                ProgressView("Импорт…")
                    .padding(20)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .sheet(isPresented: $showEQ) { EqualizerView() }
        .fileImporter(isPresented: $showFolderImporter, allowedContentTypes: [.folder],
                      allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            Task {
                let r = await library.importFolders(urls)
                notice = r.tracks == 0
                    ? Notice(title: "Нет аудио", text: "В выбранных папках не найдено аудиофайлов.")
                    : Notice(title: "Готово", text: "Создано плейлистов: \(r.playlists), треков: \(r.tracks)")
            }
        }
        .alert("Импорт из VK", isPresented: $showImport) {
            TextField("Ссылка на плейлист или трек", text: $linkText)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Импортировать") { startImport() }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Вставь ссылку на публичный плейлист или на трек VK")
        }
        .alert("Новый плейлист", isPresented: $showNewLocal) {
            TextField("Название", text: $newTitle)
            Button("Создать") { library.createLocalPlaylist(title: newTitle) }
            Button("Отмена", role: .cancel) {}
        }
        .alert(item: $notice) { n in
            Alert(title: Text(n.title), message: Text(n.text), dismissButton: .default(Text("OK")))
        }
    }

    private var emptyState: some View {
        VStack(spacing: 18) {
            Image(systemName: "music.note.list")
                .font(.system(size: 64, weight: .semibold))
                .foregroundStyle(Theme.accentGradient)
            Text("Здесь пока пусто").font(.title3.bold())
            Text("Импортируй плейлист VK по ссылке или загрузи папки с музыкой с устройства")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button("Импорт из VK") { linkText = ""; showImport = true }
                .buttonStyle(GradientButtonStyle())
                .padding(.horizontal, 40)
            Button("Импортировать папки") { showFolderImporter = true }
                .buttonStyle(SoftButtonStyle())
        }
        .padding(32)
        .frame(maxWidth: .infinity)
        .padding(.top, 60)
    }

    private func startImport() {
        let link = linkText
        isImporting = true
        Task {
            do { try await library.importVKLink(link) }
            catch { notice = Notice(title: "Ошибка", text: error.localizedDescription) }
            isImporting = false
        }
    }
}

struct PlaylistCard: View {
    let playlist: Playlist
    @EnvironmentObject var downloads: DownloadManager

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .bottomTrailing) {
                PlaylistCover(playlist: playlist)
                    .shadow(color: .black.opacity(0.35), radius: 10, y: 6)
                badge.padding(8)
            }
            Text(playlist.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                .multilineTextAlignment(.leading)
            Text(playlist.summary + (playlist.sourceURL != nil ? " · VK" : ""))
                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
    }

    @ViewBuilder private var badge: some View {
        if downloads.isRunning(playlist.id) {
            ProgressView().padding(7).background(.ultraThinMaterial, in: Circle())
        } else if !playlist.vkTracks.isEmpty && playlist.downloadedVKCount == playlist.vkTracks.count {
            Image(systemName: "arrow.down.circle.fill")
                .foregroundStyle(Color.white)
                .padding(5).background(Theme.accentGradient, in: Circle())
        }
    }
}

// MARK: - Плейлист

struct PlaylistDetailView: View {
    let playlistID: UUID
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var player: PlayerManager
    @EnvironmentObject var downloads: DownloadManager
    @State private var isBusy = false
    @State private var notice: Notice?
    @State private var showFileImporter = false
    @State private var showTrackAlert = false
    @State private var trackLink = ""

    var body: some View {
        if let playlist = library.playlist(id: playlistID) {
            content(playlist)
        } else {
            Text("Плейлист удалён").foregroundStyle(.secondary)
        }
    }

    private func content(_ playlist: Playlist) -> some View {
        List {
            header(playlist)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

            ForEach(Array(playlist.tracks.enumerated()), id: \.element.id) { index, track in
                let isCurrent = player.currentTrack?.id == track.id
                TrackRow(track: track, isCurrent: isCurrent, isPlaying: isCurrent && player.isPlaying)
                    .contentShape(Rectangle())
                    .onTapGesture { player.play(playlist.tracks, startAt: index) }
                    .contextMenu {
                        Button("Играть следующим", systemImage: "text.insert") { player.playNext(track) }
                        Button("Добавить в очередь", systemImage: "text.append") { player.enqueue(track) }
                    }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
            .onDelete { library.deleteTracks(at: $0, in: playlistID) }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background { AppBackground() }
        .navigationTitle(playlist.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if isBusy {
                    ProgressView()
                } else if playlist.sourceURL != nil {
                    Button { sync() } label: { Image(systemName: "arrow.triangle.2.circlepath") }
                }
                Menu {
                    if !playlist.vkTracks.isEmpty {
                        Button("Скачать для офлайн", systemImage: "arrow.down.circle") {
                            downloads.start(playlistID: playlistID, library: library)
                        }
                        if playlist.downloadedVKCount > 0 {
                            Button("Удалить загрузки", systemImage: "trash", role: .destructive) {
                                library.removeDownloads(in: playlistID)
                            }
                        }
                    }
                    Button("Добавить трек VK по ссылке", systemImage: "link") {
                        trackLink = ""
                        showTrackAlert = true
                    }
                    Button("Добавить локальные файлы", systemImage: "doc.badge.plus") {
                        showFileImporter = true
                    }
                    if playlist.sourceURL != nil {
                        Toggle("Удалять пропавшие в VK при обновлении", isOn: Binding(
                            get: { playlist.removeMissingOnSync ?? false },
                            set: { library.setRemoveMissing($0, id: playlistID) }))
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.audio],
                      allowsMultipleSelection: true) { result in
            guard case .success(let urls) = result else { return }
            Task {
                let n = await library.addLocalFiles(urls, to: playlistID)
                notice = Notice(title: "Готово", text: "Добавлено файлов: \(n)")
            }
        }
        .alert("Трек VK", isPresented: $showTrackAlert) {
            TextField("Ссылка на трек", text: $trackLink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Добавить") { addTrack() }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Ссылка вида vk.com/audio-123_456_abc")
        }
        .alert(item: $notice) { n in
            Alert(title: Text(n.title), message: Text(n.text), dismissButton: .default(Text("OK")))
        }
    }

    private func header(_ playlist: Playlist) -> some View {
        VStack(spacing: 14) {
            PlaylistCover(playlist: playlist)
                .frame(width: 210)
                .shadow(color: .black.opacity(0.45), radius: 18, y: 10)
            VStack(spacing: 4) {
                Text(playlist.title).font(.title2.bold()).multilineTextAlignment(.center)
                Text(playlist.summary).font(.subheadline).foregroundStyle(.secondary)
                if let date = playlist.lastSyncedAt {
                    Text("Обновлён \(date.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 12) {
                Button {
                    player.shuffle = false
                    player.play(playlist.tracks, startAt: 0)
                } label: {
                    Label("Играть", systemImage: "play.fill")
                }
                .buttonStyle(GradientButtonStyle())

                Button {
                    player.shuffle = true
                    player.play(playlist.tracks, startAt: Int.random(in: 0..<max(playlist.tracks.count, 1)))
                } label: {
                    Image(systemName: "shuffle")
                }
                .buttonStyle(SoftButtonStyle())
            }
            .disabled(playlist.tracks.isEmpty)

            DownloadPanel(playlist: playlist)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private func sync() {
        isBusy = true
        Task {
            do {
                let r = try await library.syncPlaylist(id: playlistID)
                var parts: [String] = []
                if r.added > 0 { parts.append("Добавлено: \(r.added)") }
                if r.removed > 0 { parts.append("Удалено: \(r.removed)") }
                notice = Notice(title: "Обновление",
                                text: parts.isEmpty ? "Изменений нет, плейлист актуален" : parts.joined(separator: "\n"))
            } catch {
                notice = Notice(title: "Ошибка", text: error.localizedDescription)
            }
            isBusy = false
        }
    }

    private func addTrack() {
        let link = trackLink
        isBusy = true
        Task {
            do {
                let added = try await library.addVKTrack(url: link, to: playlistID)
                notice = Notice(title: "Готово", text: added ? "Трек добавлен" : "Этот трек уже есть в плейлисте")
            } catch {
                notice = Notice(title: "Ошибка", text: error.localizedDescription)
            }
            isBusy = false
        }
    }
}

struct DownloadPanel: View {
    let playlist: Playlist
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var downloads: DownloadManager

    var body: some View {
        let total = playlist.vkTracks.count
        if total > 0 {
            VStack(spacing: 8) {
                if let job = downloads.jobs[playlist.id] {
                    HStack(spacing: 10) {
                        ProgressView(value: Double(job.done + job.failed), total: Double(max(job.total, 1)))
                            .tint(Theme.accentA)
                        Button { downloads.cancel(playlist.id) } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        }
                    }
                    Text("Скачивание \(job.done + job.failed) из \(job.total) · \(job.current)")
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                } else {
                    let done = playlist.downloadedVKCount
                    Button {
                        downloads.start(playlistID: playlist.id, library: library)
                    } label: {
                        Label(done == total ? "Скачано для офлайн"
                              : (done == 0 ? "Скачать для офлайн" : "Докачать (\(total - done))"),
                              systemImage: done == total ? "checkmark.circle.fill" : "arrow.down.circle")
                    }
                    .buttonStyle(SoftButtonStyle())
                    .disabled(done == total)
                    if let result = downloads.results[playlist.id] {
                        Text(result).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                }
            }
            .padding(.horizontal, 24)
        }
    }
}

// MARK: - Строка трека

struct TrackRow: View {
    let track: Track
    let isCurrent: Bool
    let isPlaying: Bool

    var body: some View {
        HStack(spacing: 12) {
            TrackCover(track: track, size: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text(track.title).lineLimit(1)
                    .foregroundStyle(isCurrent ? Theme.accentA : Color.primary)
                Text(track.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            if isCurrent {
                Image(systemName: "waveform")
                    .foregroundStyle(Theme.accentA)
                    .symbolEffect(.variableColor.iterative, isActive: isPlaying)
            }
            if track.localFilename != nil {
                Image(systemName: track.source == .vk ? "arrow.down.circle.fill" : "internaldrive")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text(formatTime(Double(track.duration))).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Плееры

struct MiniPlayer: View {
    @EnvironmentObject var player: PlayerManager
    @EnvironmentObject var clock: PlaybackClock
    let onTap: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                TrackCover(track: player.currentTrack, size: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text(player.currentTrack?.title ?? "").font(.subheadline.weight(.semibold)).lineLimit(1)
                    if let error = player.errorMessage {
                        Text(error).font(.caption2).foregroundStyle(.red).lineLimit(2)
                    } else {
                        Text(player.currentTrack?.artist ?? "").font(.caption)
                            .foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer()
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
                    }
                }
                Button { player.next() } label: {
                    Image(systemName: "forward.fill").font(.title3).foregroundStyle(Color.white)
                }
            }
            .padding(10)

            GeometryReader { g in
                let progress = clock.duration > 0 ? min(1, clock.currentTime / clock.duration) : 0
                Capsule().fill(Theme.accentGradient)
                    .frame(width: g.size.width * progress, height: 2.5)
            }
            .frame(height: 2.5)
            .padding(.horizontal, 14)
            .padding(.bottom, 7)
        }
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.1)))
        .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }
}

struct FullPlayerView: View {
    @EnvironmentObject var player: PlayerManager
    @EnvironmentObject var clock: PlaybackClock
    @State private var scrubbing = false
    @State private var scrubValue = 0.0
    @State private var showQueue = false
    @State private var showEQ = false

    var body: some View {
        VStack(spacing: 20) {
            Spacer(minLength: 8)
            TrackCover(track: player.currentTrack, size: 300)
                .shadow(color: .black.opacity(0.5), radius: 28, y: 16)
                .scaleEffect(player.isPlaying ? 1 : 0.88)
                .animation(.spring(response: 0.5, dampingFraction: 0.72), value: player.isPlaying)

            SpectrumBars(height: 34).padding(.horizontal, 12)

            VStack(spacing: 4) {
                Text(player.currentTrack?.title ?? "").font(.title3.bold()).lineLimit(2)
                Text(player.currentTrack?.artist ?? "").foregroundStyle(.secondary).lineLimit(1)
            }
            .multilineTextAlignment(.center)

            VStack(spacing: 2) {
                Slider(
                    value: Binding(get: { scrubbing ? scrubValue : clock.currentTime },
                                   set: { scrubValue = $0 }),
                    in: 0...max(clock.duration, 1),
                    onEditingChanged: { editing in
                        if editing { scrubbing = true; scrubValue = clock.currentTime }
                        else { player.seek(to: scrubValue); scrubbing = false }
                    })
                .tint(Theme.accentA)
                HStack {
                    Text(formatTime(scrubbing ? scrubValue : clock.currentTime))
                    Spacer()
                    Text(formatTime(clock.duration))
                }
                .font(.caption).foregroundStyle(.secondary)
            }

            HStack(spacing: 30) {
                Button { player.shuffle.toggle() } label: {
                    Image(systemName: "shuffle")
                        .foregroundStyle(player.shuffle ? Theme.accentA : Color.secondary)
                }
                Button { player.previous() } label: { Image(systemName: "backward.fill").font(.title) }
                Button {
                    Theme.haptic(.medium)
                    player.togglePlay()
                } label: {
                    ZStack {
                        Circle().fill(Theme.accentGradient).frame(width: 76, height: 76)
                        if player.isLoading {
                            ProgressView().tint(.white)
                        } else {
                            Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 30)).foregroundStyle(Color.white)
                        }
                    }
                }
                Button { player.next() } label: { Image(systemName: "forward.fill").font(.title) }
                Button { player.cycleRepeat() } label: {
                    Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat")
                        .foregroundStyle(player.repeatMode == .off ? Color.secondary : Theme.accentA)
                }
            }
            .font(.title2)
            .foregroundStyle(Color.white)

            HStack(spacing: 12) {
                Button { showEQ = true } label: { Label("Эквалайзер", systemImage: "slider.vertical.3") }
                    .buttonStyle(SoftButtonStyle())
                Button { showQueue = true } label: { Label("Очередь", systemImage: "list.bullet") }
                    .buttonStyle(SoftButtonStyle())
            }

            if let error = player.errorMessage {
                Text(error).font(.caption).foregroundStyle(.red).multilineTextAlignment(.center)
            }
            Spacer(minLength: 8)
        }
        .padding(24)
        .background {
            ZStack {
                AppBackground()
                TrackCover(track: player.currentTrack, size: 700, corner: 0)
                    .blur(radius: 80)
                    .opacity(0.45)
            }
            .clipped()
            .ignoresSafeArea()
        }
        .preferredColorScheme(.dark)
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $showQueue) { QueueView() }
        .sheet(isPresented: $showEQ) { EqualizerView() }
    }
}

// MARK: - Очередь

struct QueueView: View {
    @EnvironmentObject var player: PlayerManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(Array(player.queue.enumerated()), id: \.element.id) { index, track in
                    let isCurrent = index == player.position
                    TrackRow(track: track, isCurrent: isCurrent, isPlaying: isCurrent && player.isPlaying)
                        .contentShape(Rectangle())
                        .onTapGesture { player.jump(to: index) }
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
                .onMove { player.moveInQueue(from: $0, to: $1) }
                .onDelete { player.removeFromQueue(at: $0) }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
            .navigationTitle("Очередь")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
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
