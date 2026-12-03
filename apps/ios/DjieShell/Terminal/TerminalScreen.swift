import SwiftTerm
import SwiftUI
import UIKit

/// Menampilkan `TerminalView` milik sesi. View-nya dipindah ke wadah baru setiap kali layar dibuka.
/// Cubit dua jari mengubah ukuran font.
struct TerminalHost: UIViewRepresentable {
    let session: TerminalSession
    var onZoom: (Bool) -> Void = { _ in }

    func makeCoordinator() -> Coordinator { Coordinator(session: session, onZoom: onZoom) }

    func makeUIView(context: Context) -> UIView {
        let box = UIView()
        box.backgroundColor = UIColor(SwiftUI.Color(hex: session.theme.bg))
        let pinch = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pinch(_:)))
        box.addGestureRecognizer(pinch)
        attach(to: box)
        return box
    }

    func updateUIView(_ box: UIView, context: Context) {
        if session.view.superview !== box { attach(to: box) }
    }

    private func attach(to box: UIView) {
        let v = session.view
        v.removeFromSuperview()
        v.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(v)
        NSLayoutConstraint.activate([
            v.leadingAnchor.constraint(equalTo: box.leadingAnchor, constant: 4),
            v.trailingAnchor.constraint(equalTo: box.trailingAnchor, constant: -4),
            v.topAnchor.constraint(equalTo: box.topAnchor),
            v.bottomAnchor.constraint(equalTo: box.keyboardLayoutGuide.topAnchor),
        ])
        DispatchQueue.main.async { _ = v.becomeFirstResponder() }
    }

    @MainActor final class Coordinator: NSObject {
        let session: TerminalSession
        let onZoom: (Bool) -> Void
        private var start: CGFloat = 13

        init(session: TerminalSession, onZoom: @escaping (Bool) -> Void) {
            self.session = session
            self.onZoom = onZoom
        }

        @objc func pinch(_ g: UIPinchGestureRecognizer) {
            switch g.state {
            case .began:
                start = session.fontSize
                onZoom(true)
            case .changed:
                session.setFontSize(start * g.scale)
            default:
                onZoom(false)
            }
        }
    }
}

struct TerminalScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let session: TerminalSession
    @State private var zooming = false
    @State private var trustAsk = false

    var body: some View {
        TerminalHost(session: session, onZoom: { z in withAnimation(.djie) { zooming = z } })
            .ignoresSafeArea(.container, edges: .bottom)
            .background(SwiftUI.Color(hex: session.theme.bg))
            .overlay(alignment: .top) { banner }
            .overlay {
                if zooming {
                    Text("\(Int(session.fontSize)) pt")
                        .font(.system(.title2, design: .rounded).bold().monospacedDigit())
                        .padding(.horizontal, 18).padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .overlay(alignment: .bottom) { AutocompleteBar(session: session) }
            .navigationTitle(session.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(SwiftUI.Color(hex: session.theme.bg), for: .navigationBar)
            .toolbarColorScheme(session.theme.isLight ? .light : .dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    HStack(spacing: 6) {
                        Circle().fill(dotColor).frame(width: 7, height: 7)
                        Text(session.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                    }
                    .foregroundStyle(session.theme.isLight ? SwiftUI.Color.black : .white)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { model.openSftp(session.host) } label: { Image(systemName: "folder.fill") }
                        .accessibilityLabel("SFTP")
                    Button { model.openServer(session.host) } label: { Image(systemName: "gauge.with.dots.needle.67percent") }
                        .accessibilityLabel(L("Info Server"))
                    Button { model.openDocker(session.host) } label: { Image(systemName: "shippingbox.fill") }
                        .accessibilityLabel("Docker")
                    menu
                }
            }
            .onAppear { model.activeSession = session }
            .confirmationDialog(L("Percayai kunci server baru?"), isPresented: $trustAsk, titleVisibility: .visible) {
                Button(L("Hapus kunci lama & sambung ulang"), role: .destructive) { session.trustNewKey() }
            } message: {
                Text(L("Lakukan hanya jika kamu yakin server memang diganti atau dipasang ulang. Kunci yang berubah tanpa alasan bisa berarti ada serangan man-in-the-middle."))
            }
    }

    private var dotColor: SwiftUI.Color {
        switch session.status {
        case .connected: Color(hex: "#4ADE80")
        case .connecting: .orange
        case .ended: .gray
        case .failed: .red
        }
    }

    @ViewBuilder private var banner: some View {
        switch session.status {
        case .connecting:
            Label(L("Menghubungkan ke {}…", session.host.address), systemImage: "bolt.horizontal")
                .font(.footnote).padding(.horizontal, 12).padding(.vertical, 8)
                .background(.ultraThinMaterial, in: Capsule()).padding(.top, 8)
        case .ended, .failed:
            HStack(spacing: 10) {
                Text(statusText).font(.footnote).lineLimit(3)
                if session.keyChanged {
                    Button(L("Percayai kunci baru")) { trustAsk = true }
                        .font(.footnote.bold()).buttonStyle(.borderedProminent).tint(.orange)
                } else {
                    Button(L("Sambung ulang")) { session.connect() }
                        .font(.footnote.bold()).buttonStyle(.borderedProminent).tint(Theme.accent)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(.ultraThinMaterial, in: Capsule()).padding(.top, 8)
        case .connected:
            EmptyView()
        }
    }

    private var statusText: String {
        switch session.status {
        case .ended(let code): code.map { L("Sesi berakhir (kode {})", $0) } ?? L("Sesi berakhir")
        case .failed(let msg): msg
        default: ""
        }
    }

    private var menu: some View {
        Menu {
            if !model.snippets.isEmpty {
                Section(L("Snippets")) {
                    ForEach(model.snippets) { s in
                        Button(s.label) { session.send(s.command + "\n") }
                    }
                }
            }
            Section(L("Ukuran font")) {
                Button { session.setFontSize(session.fontSize + 1) } label: { Label(L("Perbesar"), systemImage: "plus.magnifyingglass") }
                Button { session.setFontSize(session.fontSize - 1) } label: { Label(L("Perkecil"), systemImage: "minus.magnifyingglass") }
            }
            Button { UIPasteboard.general.string.map { session.send($0) } } label: {
                Label(L("Tempel"), systemImage: "doc.on.clipboard")
            }
            Button { model.openSftp(session.host) } label: { Label(L("Buka SFTP"), systemImage: "folder") }
            Button { model.openServer(session.host) } label: { Label(L("Info & Kelola Server"), systemImage: "gauge.with.dots.needle.67percent") }
            Button { model.openDocker(session.host) } label: { Label("Docker", systemImage: "shippingbox") }
            Button { session.connect() } label: { Label(L("Sambung ulang"), systemImage: "arrow.clockwise") }
            Button(role: .destructive) {
                model.close(session)
                dismiss()
            } label: { Label(L("Tutup sesi"), systemImage: "xmark.circle") }
        } label: {
            Image(systemName: "ellipsis.circle").foregroundStyle(session.theme.isLight ? SwiftUI.Color.black : .white)
        }
    }
}

/// Daftar sesi terminal yang terbuka.
struct SessionsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    PageHeader(title: L("Terminal"), subtitle: model.sessions.isEmpty ? nil : L("{} sesi terbuka", model.sessions.count)) { EmptyView() }
                    if model.sessions.isEmpty {
                        EmptyState(symbol: "apple.terminal", title: L("Belum ada sesi"),
                                   text: L("Pilih host di tab Hosts untuk membuka terminal.")) { EmptyView() }
                            .frame(maxWidth: .infinity).padding(.top, 40)
                    } else {
                        VStack(spacing: 10) {
                            ForEach(model.sessions) { s in
                                NavigationLink { TerminalScreen(session: s) } label: { SessionRow(session: s) }
                                    .buttonStyle(PressableStyle())
                                    .contextMenu {
                                        Button { s.connect() } label: { Label(L("Sambung ulang"), systemImage: "arrow.clockwise") }
                                        Button(role: .destructive) { withAnimation(.djie) { model.close(s) } } label: {
                                            Label(L("Tutup sesi"), systemImage: "xmark.circle")
                                        }
                                    }
                            }
                        }
                    }
                }
                .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 30)
                .animation(.djie, value: model.sessions.map(\.id))
            }
            .djiePage()
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}

struct SessionRow: View {
    let session: TerminalSession

    var body: some View {
        HStack(spacing: 14) {
            HostBadge(color: session.host.color, title: session.host.title, size: 42)
            VStack(alignment: .leading, spacing: 3) {
                Text(session.title).font(.system(.body, design: .rounded).weight(.semibold)).foregroundStyle(.primary).lineLimit(1)
                Text(session.host.address).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 7, height: 7)
                Text(state).font(.caption.weight(.semibold))
            }
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(color.opacity(0.14), in: Capsule())
            .foregroundStyle(color)
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
        }
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.cardStroke))
    }

    private var color: SwiftUI.Color {
        switch session.status {
        case .connecting: .orange
        case .connected: Theme.online
        case .ended: .gray
        case .failed: .red
        }
    }

    private var state: String {
        switch session.status {
        case .connecting: L("menghubungkan")
        case .connected: L("terhubung")
        case .ended: L("selesai")
        case .failed: L("terputus")
        }
    }
}

/// Saran perintah & tawaran password sudo di atas keyboard.
struct AutocompleteBar: View {
    let session: TerminalSession

    var body: some View {
        let ac = session.autocomplete
        Group {
            if ac.sudo != nil {
                HStack(spacing: 8) {
                    Button { ac.fillSudo() } label: {
                        Label(L("Isi password sudo dari {}", session.host.title), systemImage: "key.fill")
                            .font(.system(.subheadline, design: .rounded).weight(.semibold))
                            .padding(.horizontal, 16).padding(.vertical, 11)
                            .foregroundStyle(SwiftUI.Color.black.opacity(0.85))
                            .background(Theme.brandGradient, in: Capsule())
                            .shadow(color: Theme.accent.opacity(Theme.calm ? 0 : 0.4), radius: 12, y: 4)
                    }
                    Button { ac.dismissSudo() } label: {
                        Image(systemName: "xmark").font(.caption.bold()).frame(width: 34, height: 34)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .accessibilityLabel(L("Tutup"))
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if ac.visible {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Array(ac.items.enumerated()), id: \.element.id) { i, s in
                            Button { ac.accept(i) } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: icon(s.kind)).font(.system(size: 10, weight: .bold)).foregroundStyle(color(s.kind))
                                    Text(s.label ?? s.text).font(.system(size: 13, design: .monospaced)).lineLimit(1)
                                }
                                .padding(.horizontal, 11).padding(.vertical, 8)
                                .background(.regularMaterial, in: Capsule())
                                .overlay(Capsule().strokeBorder(i == 0 ? AnyShapeStyle(Theme.accent.opacity(0.6)) : AnyShapeStyle(Theme.cardStroke)))
                            }
                            .buttonStyle(.plain)
                        }
                        Button { ac.dismiss() } label: {
                            Image(systemName: "xmark").font(.caption2.bold()).frame(width: 30, height: 30)
                                .background(.regularMaterial, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L("Tutup"))
                    }
                    .padding(.horizontal, 10)
                }
                .padding(.bottom, 6)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.bottom, 6)
        .animation(.djie, value: ac.sudo != nil)
        .animation(.djie, value: ac.items.map(\.id))
    }

    private func icon(_ k: Autocomplete.Suggestion.Kind) -> String {
        switch k {
        case .history: "clock.arrow.circlepath"
        case .snippet: "curlybraces"
        case .command: "terminal"
        }
    }

    private func color(_ k: Autocomplete.Suggestion.Kind) -> SwiftUI.Color {
        switch k {
        case .history: Theme.accent2
        case .snippet: Theme.accent3
        case .command: Theme.accent
        }
    }
}
