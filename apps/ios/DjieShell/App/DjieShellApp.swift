import SwiftUI

@main
struct DjieShellApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppearanceMode.storageKey) private var appearance = AppearanceMode.system.rawValue

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .tint(Theme.accent)
                .preferredColorScheme(AppearanceMode(rawValue: appearance)?.scheme)
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .background: model.scene(active: false)
                    case .active:
                        model.scene(active: true)
                        // iOS memutus koneksi saat app di latar belakang: sambung ulang ketika kembali
                        if model.phase == .main { model.resumeSessions(); model.syncNow() }
                    default: break
                    }
                }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @State private var splash = true

    var body: some View {
        ZStack(alignment: .top) {
            Group {
                switch model.phase {
                case .welcome: WelcomeView().transition(.opacity)
                case .createPassword: CreatePasswordView().transition(.opacity)
                case .restore: RestoreView().transition(.opacity)
                case .locked: LockedView().transition(.opacity)
                case .main: MainTabs().transition(.opacity.combined(with: .scale(scale: 1.03)))
                }
            }
            .opacity(splash ? 0 : 1)

            if splash {
                SplashView().transition(.opacity.combined(with: .scale(scale: 1.08)))
                    .zIndex(1)
            }

            if let toast = model.toast {
                Label(toast, systemImage: "checkmark.circle.fill")
                    .font(.footnote.weight(.semibold))
                    .labelStyle(ToastLabel())
                    .padding(.horizontal, 16).padding(.vertical, 11)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(Capsule().strokeBorder(Theme.cardStroke))
                    .shadow(color: .black.opacity(0.2), radius: 12, y: 4)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .zIndex(2)
            }
        }
        .animation(.djie, value: model.phase)
        .task {
            try? await Task.sleep(for: .seconds(1.7))
            withAnimation(.easeInOut(duration: 0.55)) { splash = false }
        }
    }
}

private struct ToastLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.icon.foregroundStyle(Theme.accent)
            configuration.title
        }
    }
}

struct MainTabs: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.selectedTab) {
            Tab("Hosts", systemImage: "server.rack", value: 0) { HostsView() }
            Tab(L("Terminal"), systemImage: "apple.terminal", value: 1) { SessionsView() }
                .badge(model.sessions.count)
            Tab(L("Tunnel"), systemImage: "point.3.connected.trianglepath.dotted", value: 2) { ForwardingView() }
                .badge(model.tunnels.values.filter { $0.status == .running }.count)
            Tab("Database", systemImage: "cylinder.split.1x2", value: 3) { DatabaseView() }
            Tab(L("Pengaturan"), systemImage: "gearshape", value: 4) { SettingsView() }
        }
        #if DEBUG
        .onAppear { model.selectedTab = model.demoTab }
        #endif
    }
}
