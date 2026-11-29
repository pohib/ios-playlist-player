import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct Notice: Identifiable {
    let id = UUID()
    let title: String
    let text: String

    var isError: Bool {
        ["Ошибка", "Ошибка импорта аудио", "Импорт завершён частично", "Не удалось импортировать", "Нет звука", "Нет аудио", "Сначала войди в Яндекс"].contains(title)
            || title.localizedCaseInsensitiveContains("ошиб")
            || title.localizedCaseInsensitiveContains("не удалось")
    }

    var isWarning: Bool {
        !isError && (title.localizedCaseInsensitiveContains("не всё")
            || title.localizedCaseInsensitiveContains("частично")
            || title.localizedCaseInsensitiveContains("предупреж")
            || title.localizedCaseInsensitiveContains("сопостав")
            || title.localizedCaseInsensitiveContains("нет файлов")
            || title.localizedCaseInsensitiveContains("нет аудио"))
    }
}


struct NoticeToast: View {
    let notice: Notice
    let onDismiss: () -> Void

    private var tint: Color { notice.isError || notice.isWarning ? .orange : Color.green }
    private var accent: Color { notice.isWarning ? Color(red: 1.0, green: 0.68, blue: 0.28) : tint }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: notice.isError || notice.isWarning ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(accent)
                .frame(width: 38, height: 38)
                .background(tint.opacity(0.18), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text(notice.title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                Text(notice.text)
                    .font(.footnote)
                    .foregroundStyle(Color.white.opacity(0.82))
                    .fixedSize(horizontal: false, vertical: true)
                    .lineLimit(4)
            }
            Spacer(minLength: 4)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.78))
                    .frame(width: 26, height: 26)
                    .background(Color.white.opacity(0.10), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Закрыть уведомление")
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(red: 0.075, green: 0.065, blue: 0.12))
                .overlay {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(LinearGradient(
                            colors: [
                                Color(red: 0.22, green: 0.13, blue: 0.30).opacity(0.98),
                                accent.opacity(0.24),
                                Color(red: 0.10, green: 0.09, blue: 0.19).opacity(0.98)
                            ],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        ))
                }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(LinearGradient(
                    colors: [accent.opacity(0.72), Color.white.opacity(0.18), accent.opacity(0.34)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ), lineWidth: 1.15)
        }
        .shadow(color: .black.opacity(0.48), radius: 22, y: 10)
        .shadow(color: accent.opacity(0.16), radius: 12, y: 3)
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}

struct IDBox: Identifiable {
    let id: UUID
}

private enum MainLocalImportKind {
    case audio
    case folders
}


struct MiniPlayerInset: ViewModifier {
    @EnvironmentObject var player: PlayerManager

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            Color.clear.frame(height: player.currentTrack != nil ? 96 : 0)
        }
    }
}

extension View {
    func miniPlayerInset() -> some View { modifier(MiniPlayerInset()) }
}



struct CustomSearchField: View {
    @Binding var text: String
    let prompt: String
    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.accentA.opacity(0.95))
            TextField(prompt, text: $text)
                .font(.system(size: 16, weight: .regular))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Очистить поиск")
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(LinearGradient(
                    colors: [Color.white.opacity(0.105), Color.white.opacity(0.045)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(LinearGradient(
                    colors: [Theme.accentA.opacity(0.38), Color.white.opacity(0.12)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ), lineWidth: 1)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var player: PlayerManager
    @EnvironmentObject var library: LibraryStore
    @AppStorage("app.keepScreenAwake") private var keepScreenAwake = false
    @AppStorage("app.accentTheme") private var accentTheme = AccentTheme.systemDefault.rawValue
    @State private var showPlayer = false

    var body: some View {
        NavigationStack {
            PlaylistsView()
        }
        .tint(Theme.accentA)
        .fontDesign(.rounded)
        .overlay(alignment: .bottom) {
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
        .onAppear { updateIdleTimer() }
        .onChange(of: player.isPlaying) { _, _ in updateIdleTimer() }
        .onChange(of: keepScreenAwake) { _, _ in updateIdleTimer() }
        .preferredColorScheme(.dark)
    }

    private func updateIdleTimer() {
        UIApplication.shared.isIdleTimerDisabled = keepScreenAwake && player.isPlaying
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



private struct PlaylistGridReorderDelegate: DropDelegate {
    @Binding var draggingPlaylistID: UUID?
    @Binding var dragExitWorkItem: DispatchWorkItem?
    let targetPlaylistID: UUID
    let library: LibraryStore

    func dropEntered(info: DropInfo) {
        dragExitWorkItem?.cancel()
        dragExitWorkItem = nil

        guard let draggingPlaylistID,
              draggingPlaylistID != targetPlaylistID,
              draggingPlaylistID != LibraryStore.favoritesID,
              targetPlaylistID != LibraryStore.favoritesID else { return }

        let ordered = library.orderedPlaylists.filter { $0.id != LibraryStore.favoritesID }
        guard let source = ordered.firstIndex(where: { $0.id == draggingPlaylistID }),
              let target = ordered.firstIndex(where: { $0.id == targetPlaylistID }),
              (ordered[source].isPinned == true) == (ordered[target].isPinned == true) else { return }

        let destination = source < target ? target + 1 : target
        withAnimation(.interactiveSpring(response: 0.30, dampingFraction: 0.82)) {
            library.reorderPlaylists(from: IndexSet(integer: source), to: destination)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func dropExited(info: DropInfo) {
        // SwiftUI doesn't expose a drag-cancel callback for onDrag. Delay cleanup
        // briefly so moving between cards doesn't terminate an active reorder.
        dragExitWorkItem?.cancel()
        let cleanup = DispatchWorkItem {
            draggingPlaylistID = nil
            dragExitWorkItem = nil
        }
        dragExitWorkItem = cleanup
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: cleanup)
    }

    func performDrop(info: DropInfo) -> Bool {
        dragExitWorkItem?.cancel()
        dragExitWorkItem = nil
        draggingPlaylistID = nil
        return true
    }
}

struct PlaylistsView: View {
    @EnvironmentObject var library: LibraryStore
    @EnvironmentObject var player: PlayerManager
    @State private var showImport = false
    @State private var showNewLocal = false
    @State private var showLocalImporter = false
    @State private var localImporterKind: MainLocalImportKind = .audio
    @State private var showEQ = false
    @State private var showSettings = false
    @State private var showYandexPlaylists = false
    @State private var showAppleMusicPlaylists = false
    @State private var showSpotifyPlaylists = false
    @State private var linkText = ""
    @State private var newTitle = ""
    @State private var isImporting = false
    @State private var notice: Notice?
    @State private var query = ""
    @State private var editing: IDBox?
    @State private var showPlaylistManager = false
    @State private var draggingPlaylistID: UUID?
    @State private var dragExitWorkItem: DispatchWorkItem?

    private let columns = [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)]

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                CustomSearchField(text: $query, prompt: "Треки и плейлисты")
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                if !query.trimmingCharacters(in: .whitespaces).isEmpty {
                    searchContent
                } else if library.playlists.isEmpty && !isImporting {
                    emptyState
                } else {
                    grid
                }
            }
        }
        .miniPlayerInset()
        .background { AppBackground() }
        .navigationTitle("Музыка")
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationDestination(for: UUID.self) { PlaylistDetailView(playlistID: $0) }
        .toolbar {
            ToolbarItemGroup(placement: .topBarLeading) {
                Button { showSettings = true } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.accentA)
                        .frame(width: 36, height: 36)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Theme.accentA.opacity(0.28), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Настройки")

                Button { showEQ = true } label: {
                    Image(systemName: "slider.vertical.3")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Эквалайзер")
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    Button { showPlaylistManager = true } label: {
                        Image(systemName: "pencil").font(.system(size: 16, weight: .semibold))
                    }
                    .accessibilityLabel("Редактировать плейлисты")
                }
                Menu {
                    Button("Добавить трек или плейлист по ссылке", systemImage: "link") { linkText = ""; showImport = true }
                    if YandexCredentials.token != nil {
                        Button("Плейлисты аккаунта Яндекс", systemImage: "music.note.list") { showYandexPlaylists = true }
                    }
                    Button("Плейлисты Apple Music", systemImage: "apple.logo") { showAppleMusicPlaylists = true }
                    Button("Плейлисты аккаунта Spotify", systemImage: "music.note.list") {
                        showSpotifyPlaylists = true
                    }
                    .disabled(!SpotifyCredentials.isConnected)
                    Button("Добавить аудиофайлы", systemImage: "doc.badge.plus") {
                        localImporterKind = .audio
                        showLocalImporter = true
                    }
                    Button("Импортировать папки", systemImage: "folder") {
                        localImporterKind = .folders
                        showLocalImporter = true
                    }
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
        .sheet(isPresented: $showSettings) { AppSettingsView() }
        .sheet(isPresented: $showYandexPlaylists) { YandexAccountPlaylistsSheet() }
        .sheet(isPresented: $showAppleMusicPlaylists) { AppleMusicAccountPlaylistsSheet() }
        .sheet(isPresented: $showSpotifyPlaylists) { SpotifyAccountPlaylistsSheet() }
        .sheet(item: $editing) { PlaylistEditSheet(playlistID: $0.id) }
        .sheet(isPresented: $showPlaylistManager) { PlaylistManagementSheet() }
        .fileImporter(
            isPresented: $showLocalImporter,
            allowedContentTypes: localImporterKind == .folders ? [.folder] : [.audio],
            allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls):
                guard !urls.isEmpty else {
                    notice = Notice(title: "Нет файлов", text: "Ничего не выбрано. Выбери аудиофайлы или папки ещё раз.")
                    return
                }
                Task {
                    switch localImporterKind {
                    case .audio:
                        let count = await library.importLocalTracks(urls)
                        let failure = library.lastLocalImportError
                        let importTitle: String
                        if count == urls.count {
                            importTitle = "Готово"
                        } else if count > 0 {
                            importTitle = "Импорт завершён частично"
                        } else {
                            importTitle = "Ошибка импорта аудио"
                        }
                        var importMessage = "Добавлено треков: \\(count) из \\(urls.count)."
                        if let failure, !failure.isEmpty {
                            importMessage += "\\n\\nНе удалось импортировать:\\n\\(failure)"
                        }
                        notice = Notice(title: importTitle, text: importMessage)
                    case .folders:
                        let result = await library.importFolders(urls)
                        notice = result.tracks == 0
                            ? Notice(title: "Нет аудио", text: "В выбранных папках не найдено аудиофайлов.")
                            : Notice(title: "Готово", text: "Создано плейлистов: \\(result.playlists), треков: \\(result.tracks).")
                    }
                }
            case .failure(let error):
                notice = Notice(title: "Ошибка выбора файлов", text: error.localizedDescription)
            }
        }
        .sheet(isPresented: $showImport) {
            ImportLinkSheet { link in
                linkText = link
                startImport(link)
            }
        }
        .alert("Новый плейлист", isPresented: $showNewLocal) {
            TextField("Название", text: $newTitle)
            Button("Создать") {
                let name = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { return }
                _ = library.createLocalPlaylist(title: name)
                notice = Notice(title: "Готово", text: "Плейлист «\(name)» создан.")
            }
            Button("Отмена", role: .cancel) {}
        }
        .overlay(alignment: .top) {
            if let notice {
                NoticeToast(notice: notice) {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) { self.notice = nil }
                }
                .padding(.horizontal, 14)
                .padding(.top, 8)
                .zIndex(20)
            }
        }
        .task(id: notice?.id) {
            guard notice != nil else { return }
            try? await Task.sleep(nanoseconds: 4_500_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) { notice = nil }
        }
    }

    private var libraryStats: String {
        let p = library.playlists.count
        let t = library.playlists.reduce(0) { $0 + $1.tracks.count }
        let s = library.playlists.reduce(0) { $0 + $1.totalSeconds }
        return "Плейлистов: \(p) · \(t) \(trackWord(t))" + (s > 0 ? " · \(formatDuration(s))" : "")
    }

    private var grid: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(libraryStats).font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4)
        LazyVGrid(columns: columns, spacing: 22) {
            ForEach(library.orderedPlaylists) { playlist in
                NavigationLink(value: playlist.id) {
                    PlaylistCard(playlist: playlist)
                }
                // A plain style avoids a stale pressed/highlight appearance when
                // the system context menu or drag interaction is dismissed.
                .buttonStyle(.plain)
                .onDrag {
                    draggingPlaylistID = playlist.id
                    return NSItemProvider(object: playlist.id.uuidString as NSString)
                }
                .onDrop(
                    of: [UTType.text],
                    delegate: PlaylistGridReorderDelegate(
                        draggingPlaylistID: $draggingPlaylistID,
                        dragExitWorkItem: $dragExitWorkItem,
                        targetPlaylistID: playlist.id,
                        library: library
                    )
                )
                .contextMenu {
                    if playlist.id != LibraryStore.favoritesID {
                        Button(playlist.isPinned == true ? "Открепить" : "Закрепить", systemImage: playlist.isPinned == true ? "pin.slash" : "pin") {
                            library.setPlaylistPinned(id: playlist.id, isPinned: playlist.isPinned != true)
                        }
                        Button("Переместить выше", systemImage: "arrow.up") {
                            library.movePlaylist(id: playlist.id, offset: -1)
                        }
                        Button("Переместить ниже", systemImage: "arrow.down") {
                            library.movePlaylist(id: playlist.id, offset: 1)
                        }
                    }
                    Button("Название и обложка", systemImage: "pencil") { editing = IDBox(id: playlist.id) }
                    Button("Дублировать", systemImage: "plus.square.on.square") {
                        if let copyID = library.duplicatePlaylist(id: playlist.id) {
                            let copyName = library.playlist(id: copyID)?.title ?? "Копия плейлиста"
                            notice = Notice(title: "Готово", text: "Создан «\(copyName)».")
                        } else {
                            notice = Notice(title: "Ошибка", text: "Не удалось создать копию плейлиста.")
                        }
                    }
                    Button("Удалить", systemImage: "trash", role: .destructive) {
                        library.deletePlaylist(id: playlist.id)
                    }
                }
            }
        }
        }
        .padding(16)
    }

    private var searchContent: some View {
        let hits = library.search(query)
        let matching = library.orderedPlaylists.filter { $0.title.localizedCaseInsensitiveContains(query) }
        return VStack(alignment: .leading, spacing: 10) {
            if !matching.isEmpty {
                Text("Плейлисты").font(.headline).padding(.top, 4)
                ForEach(matching) { p in
                    NavigationLink(value: p.id) {
                        HStack(spacing: 12) {
                            PlaylistCover(playlist: p).frame(width: 52)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.title).lineLimit(1)
                                Text(p.summary).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            if !hits.isEmpty {
                Text("Треки").font(.headline).padding(.top, 8)
                ForEach(hits) { hit in
                    VStack(alignment: .leading, spacing: 2) {
                        TrackRow(track: hit.track, isCurrent: false, isPlaying: false)
                        Text("в плейлисте «\(hit.playlistTitle)»")
                            .font(.caption2).foregroundStyle(.secondary).padding(.leading, 60)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { play(hit) }
                }
            }
            if matching.isEmpty && hits.isEmpty {
                Text("Ничего не найдено").foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity).padding(.top, 40)
            }
        }
        .padding(16)
    }

    private func play(_ hit: SearchHit) {
        guard let p = library.playlist(id: hit.playlistID) else { return }
        let list = p.playable
        if let idx = list.firstIndex(where: { $0.id == hit.track.id }) {
            player.play(list, startAt: idx)
        } else {
            notice = Notice(title: "Нет звука", text: "Открой плейлист и привяжи к треку VK-ссылку или файл.")
        }
    }

    private var emptyState: some View {
        VStack(spacing: 22) {
            ZStack {
                Circle()
                    .fill(Theme.accentGradient)
                    .opacity(0.18)
                    .frame(width: 156, height: 156)
                    .blur(radius: 18)
                RoundedRectangle(cornerRadius: 38, style: .continuous)
                    .fill(LinearGradient(
                        colors: [Color.white.opacity(0.13), Color.white.opacity(0.035)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ))
                    .frame(width: 126, height: 126)
                    .overlay {
                        Image(systemName: "music.note.list")
                            .font(.system(size: 54, weight: .medium))
                            .foregroundStyle(Theme.accentGradient)
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 38, style: .continuous)
                            .stroke(Theme.accentGradient.opacity(0.42), lineWidth: 1)
                    }
                    .shadow(color: Theme.accentA.opacity(0.20), radius: 24, y: 12)
            }
            VStack(spacing: 8) {
                Text("Твоя музыка начинается здесь")
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)
                Text("Создай библиотеку: добавь отдельные аудиофайлы, импортируй папку или перенеси плейлист из VK и Яндекс Музыки.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(3)
            }
            VStack(spacing: 10) {
                Button {
                    linkText = ""
                    showImport = true
                } label: {
                    Label("Импортировать по ссылке", systemImage: "link")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(GradientButtonStyle())
                Button {
                    localImporterKind = .audio
                    showLocalImporter = true
                } label: {
                    Label("Добавить аудиофайлы", systemImage: "music.note.badge.plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SoftButtonStyle())
                Button {
                    localImporterKind = .folders
                    showLocalImporter = true
                } label: {
                    Label("Импортировать папку с музыкой", systemImage: "folder.badge.plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SoftButtonStyle())
            }
            .padding(14)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.white.opacity(0.10), lineWidth: 1))
            VStack(spacing: 4) {
                Text("Поддерживаются локальные аудиофайлы")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Text("После импорта треки появятся в отдельном плейлисте.")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 30)
        .frame(maxWidth: .infinity)
        .padding(.top, 28)
    }

    private func startImport(_ rawLink: String? = nil) {
        let link = rawLink ?? linkText
        let isYandexLink = YandexURL.isPlaylist(link) || YandexURL.isTrack(link)
        guard !isYandexLink || YandexCredentials.token != nil else {
            notice = Notice(title: "Сначала войди в Яндекс", text: "Подключи аккаунт Яндекса в настройках, затем повтори импорт. Плейлисты VK по-прежнему импортируются без входа.")
            return
        }
        isImporting = true
        Task {
            do {
                let importedID = try await library.importLink(link)
                let imported = library.playlist(id: importedID)
                let title = imported?.title ?? "Импорт завершён"
                let count = imported?.tracks.count ?? 0
                notice = Notice(title: "Готово", text: "«\(title)»: добавлено треков — \(count).")
            } catch {
                notice = Notice(title: "Ошибка", text: error.localizedDescription)
            }
            isImporting = false
        }
    }
}

private struct PlaylistManagementRow: View {
    let playlist: Playlist
    let onTogglePin: () -> Void
    let onDelete: () -> Void

    private var isPinned: Bool { playlist.isPinned == true }

    var body: some View {
        HStack(spacing: 12) {
            PlaylistCover(playlist: playlist).frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text(playlist.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(playlist.summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            Button(action: onTogglePin) {
                pinIcon
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isPinned ? "Открепить" : "Закрепить")
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(LinearGradient(
                    colors: [
                        Theme.accentA.opacity(isPinned ? 0.30 : 0.23),
                        Color(red: 0.16, green: 0.14, blue: 0.27).opacity(0.98),
                        Theme.accentB.opacity(isPinned ? 0.22 : 0.14)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [Theme.accentA.opacity(0.58), Color.white.opacity(0.12), Theme.accentB.opacity(0.42)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                }
                .shadow(color: Theme.accentA.opacity(0.10), radius: 10, y: 4)
        }
        .listRowInsets(EdgeInsets(top: 5, leading: 14, bottom: 5, trailing: 14))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive, action: onDelete) {
                Label("Удалить", systemImage: "trash")
            }
        }
    }

    private var pinIcon: some View {
        Group {
            if isPinned {
                Image(systemName: "pin.fill").foregroundStyle(Theme.accentA)
            } else {
                Image(systemName: "pin").foregroundStyle(.secondary)
            }
        }
    }
}

struct PlaylistManagementSheet: View {
    @EnvironmentObject private var library: LibraryStore
    @Environment(\.dismiss) private var dismiss
    @State private var playlistToDelete: UUID?

    private var playlists: [Playlist] {
        library.orderedPlaylists.filter { $0.id != LibraryStore.favoritesID }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(playlists) { playlist in
                        PlaylistManagementRow(
                            playlist: playlist,
                            onTogglePin: { library.setPlaylistPinned(id: playlist.id, isPinned: playlist.isPinned != true) },
                            onDelete: { playlistToDelete = playlist.id }
                        )
                    }
                    .onMove { source, destination in
                        library.reorderPlaylists(from: source, to: destination)
                    }
                } footer: {
                    Text("Перетаскивай плейлисты за значок справа, закрепляй кнопкой с булавкой или смахни строку влево для удаления.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Плейлисты")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Готово") { dismiss() }
                }
            }
            .confirmationDialog("Удалить плейлист?", isPresented: Binding(
                get: { playlistToDelete != nil },
                set: { if !$0 { playlistToDelete = nil } }
            ), titleVisibility: .visible) {
                Button("Удалить", role: .destructive) {
                    if let id = playlistToDelete { library.deletePlaylist(id: id) }
                    playlistToDelete = nil
                }
                Button("Отмена", role: .cancel) { playlistToDelete = nil }
            } message: {
                Text("Плейлист и его локальные данные будут удалены.")
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct PlaylistCard: View {
    let playlist: Playlist
    @EnvironmentObject var downloads: DownloadManager

    private var sourceLabel: String {
        if playlist.appleMusicID != nil { return " · Apple Music" }
        if playlist.spotifyID != nil || playlist.tracks.contains(where: { $0.source == .spotify }) { return " · Spotify" }
        guard let url = playlist.sourceURL else { return "" }
        if YandexURL.isPlaylist(url) { return " · Яндекс" }
        if AppleMusicURL.isPlaylist(url) { return " · Apple Music" }
        return " · VK"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .bottomTrailing) {
                PlaylistCover(playlist: playlist)
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color.white.opacity(0.12), lineWidth: 0.5))
                    .shadow(color: .black.opacity(0.4), radius: 12, y: 8)
                badge.padding(8)
                if playlist.isPinned == true {
                    Image(systemName: "pin.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(7)
                        .background(.ultraThinMaterial, in: Circle())
                        .padding(8)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                }
            }
            Text(playlist.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                .multilineTextAlignment(.leading)
            Text(playlist.summary + sourceLabel)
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



struct PlaylistEditSheet: View {
    let playlistID: UUID
    @EnvironmentObject var library: LibraryStore
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var pickerItem: PhotosPickerItem?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                if let playlist = library.playlist(id: playlistID) {
                    VStack(spacing: 18) {
                        PlaylistCover(playlist: playlist)
                            .frame(width: 220)
                            .shadow(color: .black.opacity(0.4), radius: 16, y: 8)

                        HStack(spacing: 12) {
                            PhotosPicker(selection: $pickerItem, matching: .images) {
                                Label("Выбрать обложку", systemImage: "photo")
                            }
                            .buttonStyle(SoftButtonStyle())
                            if playlist.customCoverFilename != nil {
                                Button { library.removeCover(id: playlistID) } label: {
                                    Label("Сбросить", systemImage: "arrow.uturn.backward")
                                }
                                .buttonStyle(SoftButtonStyle())
                            }
                        }

                        TextField("Название плейлиста", text: $title)
                            .textFieldStyle(GlassTextFieldStyle())

                        Text("Название и обложка хранятся только на этом устройстве. Обновление плейлиста из VK или Яндекс Музыки их не меняет.")
                            .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)

                        if let error { Text(error).font(.footnote).foregroundStyle(.red) }
                    }
                    .padding(24)
                }
            }
            .background { AppBackground() }
            .navigationTitle("Изменить плейлист")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") {
                        library.renamePlaylist(id: playlistID, title: title)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear { title = library.playlist(id: playlistID)?.title ?? "" }
            .onChange(of: pickerItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       library.setCover(id: playlistID, data: data) {
                        error = nil
                    } else {
                        error = "Не удалось загрузить изображение."
                    }
                    pickerItem = nil
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}



struct PlaylistPickerSheet: View {
    let excluding: UUID
    let title: String
    let onPick: (UUID) -> Void
    @EnvironmentObject var library: LibraryStore
    @Environment(\.dismiss) private var dismiss
    @State private var showNew = false
    @State private var newTitle = ""

    var body: some View {
        NavigationStack {
            List {
                Button {
                    newTitle = ""
                    showNew = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "plus")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 46, height: 46)
                            .background(Theme.accentGradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Новый плейлист").font(.subheadline.weight(.semibold))
                            Text("Создать место для выбранных треков")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
                    }
                    .padding(10)
                    .glassCard(corner: 18)
                }
                .buttonStyle(.plain)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

                ForEach(library.orderedPlaylists.filter { $0.id != excluding }) { p in
                    Button {
                        onPick(p.id)
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            PlaylistCover(playlist: p).frame(width: 54)
                                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                            VStack(alignment: .leading, spacing: 4) {
                                Text(p.title).font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Color.primary).lineLimit(1)
                                Text(p.summary).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 4)
                            Image(systemName: "arrow.right.circle.fill")
                                .font(.title3).foregroundStyle(Theme.accentA.opacity(0.9))
                        }
                        .padding(10)
                        .glassCard(corner: 18)
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Отмена") { dismiss() } }
            }
            .alert("Новый плейлист", isPresented: $showNew) {
                TextField("Название", text: $newTitle)
                Button("Создать") {
                    let name = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !name.isEmpty else { return }
                    let id = library.createLocalPlaylist(title: name)
                    onPick(id)
                    dismiss()
                }
                Button("Отмена", role: .cancel) {}
            }
        }
        .preferredColorScheme(.dark)
    }
}


