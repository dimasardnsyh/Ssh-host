import SwiftUI

@main
struct DjieShellApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .tint(Theme.accent)
                .onChange(of: scenePhase) { _, phase in
                    // iOS memutus koneksi saat app di latar belakang: sambung ulang ketika kembali
                    if phase == .active, model.phase == .main { model.resumeSessions() }
                }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack(alignment: .top) {
            switch model.phase {
            case .welcome: WelcomeView().transition(.opacity)
            case .locked: LockedView().transition(.opacity)
            case .main: MainTabs().transition(.opacity)
            }
            if let toast = model.toast {
                Text(toast)
                    .font(.footnote.weight(.medium))
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(.regularMaterial, in: Capsule())
                    .shadow(radius: 8)
                    .padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.djie, value: model.phase)
    }
}

struct MainTabs: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        TabView {
            HostsView().tabItem { Label("Hosts", systemImage: "server.rack") }
            SessionsView()
                .tabItem { Label(L("Terminal"), systemImage: "terminal") }
                .badge(model.sessions.count)
            KeychainView().tabItem { Label(L("Keychain"), systemImage: "key") }
            SnippetsView().tabItem { Label(L("Snippets"), systemImage: "curlybraces") }
            SettingsView().tabItem { Label(L("Pengaturan"), systemImage: "gearshape") }
        }
    }
}
