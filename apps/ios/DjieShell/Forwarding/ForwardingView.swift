import SwiftUI

/// Port forwarding: aturan tersimpan di vault (dibagi dengan Mac / Windows); di iOS yang bisa dijalankan
/// adalah forwarding lokal (-L), selama app terbuka.
struct ForwardingView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var editing: PortForward?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    PageHeader(title: L("Tunnel"), subtitle: subtitle) {
                        CircleIconButton(symbol: "plus", prominent: true) { editing = blank }
                            .disabled(model.hosts.isEmpty)
                    }
                    if model.forwards.isEmpty {
                        EmptyState(symbol: "point.3.connected.trianglepath.dotted", title: L("Belum ada tunnel"),
                                   text: L("Buka port server di iPhone, mis. panel admin di localhost:8080 atau database lewat SSH.")) {
                            Button { editing = blank } label: { Label(L("Tambah tunnel"), systemImage: "plus") }
                                .buttonStyle(PrimaryButtonStyle())
                                .disabled(model.hosts.isEmpty)
                        }
                        .frame(maxWidth: .infinity).padding(.top, 30)
                    } else {
                        VStack(spacing: 10) {
                            ForEach(model.forwards) { f in card(f) }
                        }
                        Label(L("Tunnel berjalan selama Djie Shell terbuka. iOS menghentikannya saat app lama di latar belakang; tunnel dijalankan ulang otomatis saat app dibuka lagi."),
                              systemImage: "info.circle")
                            .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 4)
                    }
                }
                .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 30)
                .animation(.djie, value: model.forwards.map(\.id))
            }
            .djiePage()
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $editing) { ForwardEditor(original: $0) }
        }
    }

    private var subtitle: String? {
        let running = model.tunnels.values.filter { $0.status == .running }.count
        return model.forwards.isEmpty ? nil : running > 0 ? L("{} berjalan", running) : L("{} aturan", model.forwards.count)
    }

    private var blank: PortForward {
        PortForward(id: "", label: "", hostId: model.hosts.first?.id ?? "", kind: .local, bindAddress: "127.0.0.1",
                    bindPort: 8080, destHost: "localhost", destPort: 80, updatedAt: 0, deleted: false)
    }

    private func card(_ f: PortForward) -> some View {
        let state = model.tunnels[f.id]
        let host = model.host(id: f.hostId)
        let running = state?.status == .running
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: icon(f.kind))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(running ? AnyShapeStyle(Color.black.opacity(0.85)) : AnyShapeStyle(Theme.accent))
                    .frame(width: 42, height: 42)
                    .background {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(running ? AnyShapeStyle(Theme.brandGradient) : AnyShapeStyle(Theme.accent.opacity(0.12)))
                    }
                VStack(alignment: .leading, spacing: 2) {
                    Text(f.label.isEmpty ? "\(f.destHost):\(f.destPort)" : f.label)
                        .font(.system(.body, design: .rounded).weight(.semibold)).lineLimit(1)
                    Text(L("lewat {}", host?.title ?? "?")).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                if f.kind == .local {
                    Toggle("", isOn: Binding(get: { state != nil }, set: { on in on ? model.startTunnel(f) : model.stopTunnel(f) }))
                        .labelsHidden().tint(Theme.accent)
                        .disabled(host == nil)
                } else {
                    Text(L("khusus desktop")).font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Theme.ink.opacity(0.08), in: Capsule()).foregroundStyle(.secondary)
                }
            }

            // Rute: iPhone → server → tujuan
            HStack(spacing: 8) {
                endpoint(f.kind == .remote ? "server" : "iPhone", "\(f.bindAddress == "127.0.0.1" ? "localhost" : f.bindAddress):\(state?.forward.map { String($0.port()) } ?? String(f.bindPort))")
                Image(systemName: "arrow.right").font(.caption2.weight(.bold)).foregroundStyle(.tertiary)
                endpoint(f.kind == .remote ? "iPhone" : (host?.title ?? "server"), "\(f.destHost):\(f.destPort)")
            }
            .font(.system(size: 12, design: .monospaced))

            if let state {
                switch state.status {
                case .starting:
                    HStack(spacing: 8) { ProgressView().controlSize(.small); Text(L("Membuka tunnel…")).font(.caption) }
                        .foregroundStyle(.secondary)
                case .failed(let msg):
                    Label(msg, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.orange)
                case .running:
                    if let t = state.forward {
                        TimelineView(.periodic(from: .now, by: 1)) { _ in
                            HStack(spacing: 12) {
                                Label(L("{} koneksi aktif", t.activeConnections()), systemImage: "dot.radiowaves.left.and.right")
                                Spacer()
                                Button { UIPasteboard.general.string = "localhost:\(t.port())"; model.flash(L("Alamat disalin")) } label: {
                                    Image(systemName: "doc.on.doc")
                                }
                                if isWeb(f) {
                                    Button { if let u = URL(string: "http://localhost:\(t.port())") { openURL(u) } } label: {
                                        Label(L("Buka"), systemImage: "safari")
                                    }
                                }
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.online)
                        }
                    }
                }
            }
        }
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(running ? AnyShapeStyle(Theme.brandGradient) : AnyShapeStyle(Theme.cardStroke), lineWidth: running ? 1.5 : 1))
        .contextMenu {
            Button { editing = f } label: { Label(L("Edit"), systemImage: "pencil") }
            Button(role: .destructive) { withAnimation(.djie) { model.delete(f) } } label: { Label(L("Hapus"), systemImage: "trash") }
        }
    }

    private func endpoint(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 10, weight: .semibold, design: .rounded)).foregroundStyle(.secondary).lineLimit(1)
            Text(value).lineLimit(1).truncationMode(.middle)
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.ink.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func icon(_ k: ForwardKind) -> String {
        switch k {
        case .local: "arrow.down.left.and.arrow.up.right"
        case .remote: "arrow.up.right.and.arrow.down.left"
        case .dynamic: "globe"
        }
    }

    private func isWeb(_ f: PortForward) -> Bool {
        [80, 443, 3000, 5000, 8000, 8080, 8081, 8443, 8888, 9000, 9090, 10000].contains(f.destPort)
    }
}

private struct ForwardEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let original: PortForward
    @State private var f: PortForward
    @State private var bindPort: String
    @State private var destPort: String
    @State private var error: String?

    init(original: PortForward) {
        self.original = original
        _f = State(initialValue: original)
        _bindPort = State(initialValue: String(original.bindPort))
        _destPort = State(initialValue: String(original.destPort))
    }

    /// Contoh cepat untuk layanan yang sering dibuka.
    private let presets: [(String, String, UInt16, UInt16)] = [
        ("Web", "localhost", 8080, 80), ("MySQL", "127.0.0.1", 3306, 3306), ("Postgres", "127.0.0.1", 5432, 5432),
        ("Redis", "127.0.0.1", 6379, 6379), ("Proxmox", "localhost", 8006, 8006),
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(L("Nama (mis. Panel admin)"), text: $f.label)
                    Picker(L("Lewat host"), selection: $f.hostId) {
                        ForEach(model.hosts) { h in Text(h.title).tag(h.id) }
                    }
                }
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(presets, id: \.0) { p in
                                Button(p.0) {
                                    if f.label.isEmpty { f.label = p.0 }
                                    f.destHost = p.1; bindPort = String(p.2); destPort = String(p.3)
                                }
                                .buttonStyle(.bordered).controlSize(.small)
                            }
                        }
                    }
                } header: { Text(L("Contoh")) }
                Section {
                    HStack {
                        Text("localhost:").foregroundStyle(.secondary)
                        TextField(L("Port"), text: $bindPort).keyboardType(.numberPad)
                    }
                    .font(.body.monospaced())
                } header: { Text(L("Port di iPhone")) } footer: { Text(L("Isi 0 untuk port acak.")) }
                Section {
                    TextField(L("Host tujuan (dari sisi server)"), text: $f.destHost)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().font(.body.monospaced())
                    TextField(L("Port tujuan"), text: $destPort).keyboardType(.numberPad).font(.body.monospaced())
                } header: { Text(L("Tujuan")) } footer: {
                    Text(L("Contoh: localhost:80 = web server di server itu sendiri; 10.0.0.5:3306 = database di jaringan privat server."))
                }
                if original.kind != .local {
                    Section { Text(L("Forwarding remote / dinamis hanya bisa dijalankan di Djie Shell desktop.")).font(.footnote).foregroundStyle(.secondary) }
                }
                if let error { Section { Text(error).foregroundStyle(.red).font(.footnote) } }
            }
            .navigationTitle(original.id.isEmpty ? L("Tunnel baru") : L("Edit tunnel"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Batal")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(L("Simpan")) { save() }.bold() }
            }
        }
    }

    private func save() {
        guard let b = UInt16(bindPort.trimmingCharacters(in: .whitespaces)),
              let d = UInt16(destPort.trimmingCharacters(in: .whitespaces)), d > 0 else {
            error = L("Port harus angka 1–65535"); return
        }
        guard !f.destHost.trimmingCharacters(in: .whitespaces).isEmpty, !f.hostId.isEmpty else {
            error = L("Isi host tujuan dan pilih host"); return
        }
        var out = f
        out.bindPort = b; out.destPort = d
        out.destHost = out.destHost.trimmingCharacters(in: .whitespaces)
        let wasRunning = model.tunnels[out.id] != nil
        if wasRunning { model.stopTunnel(out) }
        model.save(out)
        if wasRunning, let saved = model.forwards.first(where: { $0.id == out.id }) { model.startTunnel(saved) }
        dismiss()
    }
}

extension PortForward: Identifiable {}
