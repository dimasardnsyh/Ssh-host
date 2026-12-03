import SwiftUI

/// Dock melayang di bawah layar untuk pindah ke fitur lain dari host yang sama
/// (Terminal, SFTP, Info Server, Docker) — selalu terlihat, tidak tersembunyi di menu ⋯.
struct HostQuickActions: View {
    enum Item { case terminal, sftp, server, docker }

    @Environment(AppModel.self) private var model
    let host: Host
    /// Fitur yang sedang dibuka (tidak ditampilkan).
    let current: Item
    /// Folder awal terminal (dari SFTP).
    var terminalDir: String?
    @State private var appear = false

    var body: some View {
        HStack(spacing: 6) {
            if current != .terminal {
                terminal
            }
            if current != .sftp { item("SFTP", "folder.fill", "#5B9CF5") { model.openSftp(host) } }
            if current != .server { item(L("Server"), "gauge.with.dots.needle.67percent", "#3FD0B4") { model.openServer(host) } }
            if current != .docker { item("Docker", "shippingbox.fill", "#9D7CF2") { model.openDocker(host) } }
        }
        .padding(6)
        .background {
            Capsule().fill(.ultraThinMaterial)
            Capsule().fill(Theme.accent.opacity(Theme.calm ? 0 : 0.06))
        }
        .overlay(Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom)))
        .shadow(color: .black.opacity(0.35), radius: 22, y: 10)
        .shadow(color: Theme.accent.opacity(Theme.calm ? 0 : 0.18), radius: 18)
        .scaleEffect(appear ? 1 : 0.85)
        .opacity(appear ? 1 : 0)
        .offset(y: appear ? 0 : 24)
        .onAppear { withAnimation(.spring(response: 0.5, dampingFraction: 0.72).delay(0.15)) { appear = true } }
    }

    /// Tombol utama: gradien merek dengan label.
    private var terminal: some View {
        Button { tap { model.connect(host, cd: terminalDir) } } label: {
            HStack(spacing: 7) {
                Image(systemName: "apple.terminal.fill").font(.system(size: 15, weight: .bold))
                Text(L("Terminal")).font(.system(size: 14, weight: .bold, design: .rounded))
            }
            .foregroundStyle(Color.black.opacity(0.85))
            .padding(.horizontal, 16)
            .frame(height: 46)
            .background(Theme.brandGradient, in: Capsule())
            .shadow(color: Theme.accent.opacity(Theme.calm ? 0 : 0.45), radius: 10, y: 3)
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(L("Buka Terminal"))
    }

    /// Tombol sekunder: ikon berwarna dengan label kecil.
    private func item(_ title: String, _ icon: String, _ color: String, action: @escaping () -> Void) -> some View {
        Button { tap(action) } label: {
            VStack(spacing: 2) {
                Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(Color(hex: color))
                Text(title).font(.system(size: 10, weight: .semibold, design: .rounded)).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(width: 62, height: 46)
            .background(Color(hex: color).opacity(0.12), in: Capsule())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(title)
    }

    private func tap(_ action: @escaping () -> Void) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        action()
    }
}

extension View {
    /// Pasang dock aksi host melayang di bawah layar.
    func hostDock(_ host: Host, current: HostQuickActions.Item, terminalDir: String? = nil, visible: Bool = true) -> some View {
        overlay(alignment: .bottom) {
            if visible {
                HostQuickActions(host: host, current: current, terminalDir: terminalDir).padding(.bottom, 10)
            }
        }
    }
}
