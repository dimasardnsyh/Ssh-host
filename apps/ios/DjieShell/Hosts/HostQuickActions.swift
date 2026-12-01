import SwiftUI

/// Deretan tombol berlabel untuk pindah ke fitur lain dari host yang sama (Terminal, SFTP, Info Server, Docker).
/// Ditampilkan langsung di layar supaya tidak tersembunyi di menu ⋯.
struct HostQuickActions: View {
    enum Item { case terminal, sftp, server, docker }

    @Environment(AppModel.self) private var model
    let host: Host
    /// Fitur yang sedang dibuka (tidak ditampilkan).
    let current: Item
    /// Folder awal terminal (dari SFTP).
    var terminalDir: String?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if current != .terminal {
                    button(L("Terminal"), "apple.terminal.fill", "#3FD0B4", prominent: true) { model.connect(host, cd: terminalDir) }
                }
                if current != .sftp { button("SFTP", "folder.fill", "#5B9CF5") { model.openSftp(host) } }
                if current != .server { button(L("Info Server"), "gauge.with.dots.needle.67percent", "#3FD0B4") { model.openServer(host) } }
                if current != .docker { button("Docker", "shippingbox.fill", "#9D7CF2") { model.openDocker(host) } }
            }
            .padding(.horizontal, 14)
        }
    }

    private func button(_ title: String, _ icon: String, _ color: String, prominent: Bool = false, action: @escaping () -> Void) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            Label(title, systemImage: icon)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .padding(.horizontal, 12).padding(.vertical, 8)
                .foregroundStyle(prominent ? AnyShapeStyle(Color.black.opacity(0.85)) : AnyShapeStyle(Color(hex: color)))
                .background {
                    if prominent { Capsule().fill(Theme.brandGradient) } else { Capsule().fill(Color(hex: color).opacity(0.14)) }
                }
                .overlay(Capsule().strokeBorder(prominent ? AnyShapeStyle(.clear) : AnyShapeStyle(Color(hex: color).opacity(0.3))))
        }
        .buttonStyle(PressableStyle())
    }
}
