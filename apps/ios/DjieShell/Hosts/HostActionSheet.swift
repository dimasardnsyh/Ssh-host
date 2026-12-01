import SwiftUI

/// Muncul saat kartu host diketuk: semua yang bisa dilakukan ke host itu, dengan tombol yang jelas.
struct HostActionSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let host: Host
    let onEdit: () -> Void
    let onDuplicate: () -> Void
    @State private var confirmDelete = false

    private var connected: Bool { model.sessions.contains { $0.host.id == host.id && $0.status == .connected } }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                HostBadge(color: host.color, title: host.title, size: 52)
                VStack(alignment: .leading, spacing: 3) {
                    Text(host.title).font(.system(.title3, design: .rounded).bold()).lineLimit(1)
                    Text(host.address).font(.footnote.monospaced()).foregroundStyle(.secondary).lineLimit(1)
                    HStack(spacing: 6) {
                        if connected {
                            pill(L("terhubung"), Theme.online)
                        }
                        if let g = host.group, !g.isEmpty { pill(g, Theme.accent2) }
                        if let j = model.host(id: host.jumpHostId) { pill(L("lewat {}", j.title), Theme.accent3) }
                    }
                }
                Spacer(minLength: 0)
            }

            Button { go { model.connect(host) } } label: {
                Label(L("Buka Terminal"), systemImage: "apple.terminal.fill")
            }
            .buttonStyle(PrimaryButtonStyle())

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                tile("folder.fill", "#5B9CF5", "SFTP", L("Kelola file")) { go { model.openSftp(host) } }
                tile("gauge.with.dots.needle.67percent", "#3FD0B4", L("Info Server"), L("CPU, RAM, service, log")) { go { model.openServer(host) } }
                tile("shippingbox.fill", "#9D7CF2", "Docker", L("Container & Compose")) { go { model.openDocker(host) } }
                tile("pencil", "#F2A65A", L("Edit host"), L("Alamat, login, tema")) { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: onEdit) }
            }

            HStack(spacing: 10) {
                small("doc.on.doc", L("Duplikat")) { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: onDuplicate) }
                small("doc.on.clipboard", L("Salin alamat")) {
                    UIPasteboard.general.string = host.hostname
                    model.flash(L("Alamat disalin"))
                    dismiss()
                }
                small("trash", L("Hapus"), destructive: true) { confirmDelete = true }
            }
        }
        .padding(20)
        .presentationDetents([.height(460), .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(.regularMaterial)
        .presentationCornerRadius(28)
        .confirmationDialog(L("Hapus host {}?", host.title), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(L("Hapus"), role: .destructive) {
                withAnimation(.djie) { model.delete(host) }
                dismiss()
            }
        }
    }

    /// Tutup lembar ini dulu, lalu buka halaman tujuan.
    private func go(_ action: @escaping () -> Void) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        dismiss()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: action)
    }

    private func pill(_ text: String, _ color: Color) -> some View {
        Text(text).font(.caption2.weight(.semibold)).lineLimit(1)
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(color.opacity(0.15), in: Capsule())
            .foregroundStyle(color)
    }

    private func tile(_ icon: String, _ color: String, _ title: String, _ detail: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color(hex: color))
                    .frame(width: 38, height: 38)
                    .background(Color(hex: color).opacity(0.15), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                Text(title).font(.system(.subheadline, design: .rounded).weight(.semibold)).foregroundStyle(.primary)
                Text(detail).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.cardStroke))
        }
        .buttonStyle(PressableStyle())
    }

    private func small(_ icon: String, _ title: String, destructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 15, weight: .semibold))
                Text(title).font(.caption2.weight(.medium)).lineLimit(1)
            }
            .foregroundStyle(destructive ? AnyShapeStyle(Color.red) : AnyShapeStyle(.primary))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(Theme.ink.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(PressableStyle())
    }
}
