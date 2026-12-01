import SwiftTerm
import SwiftUI
import UIKit

/// Menampilkan `TerminalView` milik sesi. View-nya dipindah ke wadah baru setiap kali layar dibuka.
struct TerminalHost: UIViewRepresentable {
    let session: TerminalSession

    func makeUIView(context: Context) -> UIView {
        let box = UIView()
        box.backgroundColor = Theme.terminalBg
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
}

struct TerminalScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let session: TerminalSession

    var body: some View {
        TerminalHost(session: session)
            .ignoresSafeArea(.container, edges: .bottom)
            .background(Color(uiColor: Theme.terminalBg))
            .overlay(alignment: .top) { banner }
            .navigationTitle(session.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color(uiColor: Theme.terminalBg), for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    HStack(spacing: 6) {
                        Circle().fill(dotColor).frame(width: 7, height: 7)
                        Text(session.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                    }
                    .foregroundStyle(.white)
                }
                ToolbarItem(placement: .topBarTrailing) { menu }
            }
            .onAppear { model.activeSession = session }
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
                Text(statusText).font(.footnote).lineLimit(2)
                Button(L("Sambung ulang")) { session.connect() }
                    .font(.footnote.bold()).buttonStyle(.borderedProminent).tint(Theme.accent)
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
            Button { UIPasteboard.general.string.map { session.send($0) } } label: {
                Label(L("Tempel"), systemImage: "doc.on.clipboard")
            }
            Button { session.connect() } label: { Label(L("Sambung ulang"), systemImage: "arrow.clockwise") }
            Button(role: .destructive) {
                model.close(session)
                dismiss()
            } label: { Label(L("Tutup sesi"), systemImage: "xmark.circle") }
        } label: {
            Image(systemName: "ellipsis.circle").foregroundStyle(.white)
        }
    }
}

/// Daftar sesi terminal yang terbuka.
struct SessionsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            Group {
                if model.sessions.isEmpty {
                    ContentUnavailableView(L("Belum ada sesi"), systemImage: "terminal",
                                           description: Text(L("Pilih host di tab Hosts untuk membuka terminal.")))
                } else {
                    List {
                        ForEach(model.sessions) { s in
                            NavigationLink { TerminalScreen(session: s) } label: { SessionRow(session: s) }
                        }
                        .onDelete { idx in idx.map { model.sessions[$0] }.forEach(model.close) }
                    }
                }
            }
            .navigationTitle(L("Terminal"))
        }
    }
}

struct SessionRow: View {
    let session: TerminalSession

    var body: some View {
        HStack(spacing: 12) {
            HostBadge(color: session.host.color, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(session.title).font(.body.weight(.medium)).lineLimit(1)
                Text(session.host.address).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Text(state).font(.caption).foregroundStyle(.secondary)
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
