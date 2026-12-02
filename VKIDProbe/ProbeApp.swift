import SwiftUI
import UIKit

@main
struct VKIDProbeApp: App {
    var body: some Scene {
        WindowGroup {
            ProbeHomeView().preferredColorScheme(.dark)
        }
    }
}

struct ProbeHomeView: View {
    @AppStorage("vkidProbeServerURL") private var serverURL = ""
    @State private var errorMessage: String?

    private var validURL: URL? {
        let value = serverURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: value), url.scheme == "https", url.host != nil else { return nil }
        return url
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 22) {
                Image(systemName: "person.crop.circle.badge.checkmark")
                    .font(.system(size: 48)).foregroundStyle(.cyan)
                Text("VK ID Audio Probe").font(.largeTitle.bold())
                Text("Отдельный тест авторизации VK ID и доступа к аудиозаписям публичного профиля. Основной Playlist Player и playlist-bridge не затрагиваются.")
                    .foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Адрес тестового сервера").font(.headline)
                    TextField("https://xxxxx.trycloudflare.com", text: $serverURL)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                        .padding(14).background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    Text("Вставь HTTPS-адрес, который покажет start-vkid-probe.ps1 на компьютере.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Button {
                    guard let url = validURL else {
                        errorMessage = "Укажи корректный HTTPS-адрес Cloudflare Tunnel."
                        return
                    }
                    UIApplication.shared.open(url)
                } label: {
                    Label("Открыть тест VK ID", systemImage: "arrow.up.right.square")
                        .frame(maxWidth: .infinity).padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent).tint(.cyan).disabled(validURL == nil)
                if let errorMessage {
                    Text(errorMessage).font(.footnote).foregroundStyle(.orange)
                }
                Spacer()
                Text("Токен обрабатывается локальным сервером и не сохраняется в приложении. Используй только публично доступные аудиозаписи.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(red: 0.035, green: 0.055, blue: 0.09).ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}
