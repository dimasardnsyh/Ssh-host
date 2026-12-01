import SwiftUI

struct HostsView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var editing: Host?
    @State private var importing = false
    /// Host yang kartunya diketuk → lembar aksi.
    @State private var actionHost: Host?
    @AppStorage("hosts.dashboard") private var dashboardMode = false

    private var filtered: [Host] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return model.hosts }
        return model.hosts.filter { h in
            ([h.label, h.hostname, h.username, h.group ?? ""] + h.tags).contains { $0.lowercased().contains(q) }
        }
    }

    /// Dikelompokkan per grup; host tanpa grup di bagian "Hosts".
    private var grouped: [(String, [Host])] {
        let dict = Dictionary(grouping: filtered) { $0.group?.isEmpty == false ? $0.group! : "" }
        return dict.keys.sorted { a, b in a.isEmpty ? false : (b.isEmpty ? true : a < b) }.map { ($0, dict[$0]!) }
    }

    private var online: Int { Set(model.sessions.filter { $0.status == .connected }.map(\.host.id)).count }

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: $model.routes) {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    PageHeader(title: "Hosts", subtitle: subtitle) {
                        HStack(spacing: 10) {
                            if !model.hosts.isEmpty {
                                CircleIconButton(symbol: dashboardMode ? "list.bullet" : "gauge.with.dots.needle.67percent") {
                                    withAnimation(.djie) { dashboardMode.toggle() }
                                }
                                .accessibilityLabel(dashboardMode ? L("Daftar host") : L("Dashboard"))
                            }
                            CircleIconButton(symbol: "square.and.arrow.down") { importing = true }
                                .accessibilityLabel(L("Impor host"))
                            CircleIconButton(symbol: "plus", prominent: true) { editing = .blank() }
                                .accessibilityLabel(L("Host Baru"))
                        }
                    }
                    if model.hosts.isEmpty {
                        EmptyState(symbol: "server.rack", title: L("Belum ada host"),
                                   text: L("Tambahkan server pertamamu, lalu connect dengan satu ketukan.")) {
                            Button { editing = .blank() } label: { Label(L("Tambah host"), systemImage: "plus") }
                                .buttonStyle(PrimaryButtonStyle())
                            Button { importing = true } label: { Label(L("Impor dari aplikasi lain"), systemImage: "square.and.arrow.down") }
                                .buttonStyle(SecondaryButtonStyle())
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 30)
                    } else {
                        SearchBar(text: $query)
                        if filtered.isEmpty {
                            Text(L("Tidak ada host yang cocok dengan “{}”", query))
                                .foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.top, 40)
                        }
                        if dashboardMode {
                            DashboardGrid(hosts: filtered)
                        } else {
                        ForEach(grouped, id: \.0) { group, hosts in
                            VStack(alignment: .leading, spacing: 10) {
                                SectionCaps(title: group.isEmpty ? "Hosts" : group, count: hosts.count)
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 12)], spacing: 10) {
                                    ForEach(hosts) { h in
                                        HostCard(host: h, connected: isConnected(h), onTap: { actionHost = h }, onOpen: { open(h) },
                                                 onSftp: { model.openSftp(h) }, onServer: { model.openServer(h) }, onDocker: { model.openDocker(h) }, onEdit: { editing = h },
                                                 onDuplicate: { duplicate(h) }, onDelete: { withAnimation(.djie) { model.delete(h) } })
                                    }
                                }
                            }
                        }
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 30)
                .animation(.djie, value: model.hosts.map(\.id))
            }
            .scrollDismissesKeyboard(.interactively)
            .djiePage()
            .onAppear { if dashboardMode { model.dashboard.start(model) } }
            .onDisappear { model.dashboard.stop() }
            .onChange(of: dashboardMode) { _, on in if on { model.dashboard.start(model) } else { model.dashboard.stop() } }
            .onChange(of: model.hosts.map(\.id)) { _, _ in if dashboardMode { model.dashboard.start(model) } }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .terminal(let id):
                    if let s = model.sessions.first(where: { $0.id == id }) { TerminalScreen(session: s) }
                case .sftp(let id):
                    if let s = model.sftpSessions.first(where: { $0.id == id }) { SftpScreen(session: s) }
                case .server(let id):
                    if let p = model.serverPanels.first(where: { $0.id == id }) { ServerScreen(panel: p) }
                case .docker(let id):
                    if let p = model.dockerPanels.first(where: { $0.id == id }) { DockerScreen(panel: p) }
                }
            }
            .sheet(item: $editing) { HostEditor(original: $0) }
            .sheet(item: $actionHost) { h in
                HostActionSheet(host: h, onEdit: { editing = h }, onDuplicate: { duplicate(h) })
            }
            .sheet(isPresented: $importing) { ImportHostsSheet() }
        }
    }

    private var subtitle: String {
        if dashboardMode && model.dashboard.running {
            return L("{} online · {} offline", model.dashboard.online, model.dashboard.offline)
        }
        let base = L("{} server", model.hosts.count)
        return online > 0 ? base + " · " + L("{} terhubung", online) : base
    }

    private func isConnected(_ h: Host) -> Bool {
        model.sessions.contains { $0.host.id == h.id && $0.status == .connected }
    }

    private func open(_ h: Host) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        model.connect(h)
    }

    private func duplicate(_ h: Host) {
        var copy = h
        copy.id = ""
        copy.label = L("{} (salinan)", h.title)
        editing = copy
    }
}

/// Kolom cari dengan gaya kartu.
struct SearchBar: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField(L("Cari host, IP, tag…"), text: $text)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary) }
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(Theme.field, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.cardStroke))
    }
}

/// Kartu satu host: ketuk untuk connect, tahan untuk menu.
struct HostCard: View {
    let host: Host
    let connected: Bool
    let onTap: () -> Void
    let onOpen: () -> Void
    let onSftp: () -> Void
    let onServer: () -> Void
    let onDocker: () -> Void
    let onEdit: () -> Void
    let onDuplicate: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 14) {
                ZStack(alignment: .bottomTrailing) {
                    HostBadge(color: host.color, title: host.title)
                    if connected {
                        Circle().fill(Theme.online).frame(width: 12, height: 12)
                            .overlay(Circle().strokeBorder(Theme.bg, lineWidth: 2.5))
                            .offset(x: 3, y: 3)
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(host.title).font(.system(.body, design: .rounded).weight(.semibold)).foregroundStyle(.primary).lineLimit(1)
                    HStack(spacing: 6) {
                        Image(systemName: host.auth == .key ? "key.fill" : "lock.fill").font(.system(size: 9))
                        Text(host.address).font(.caption.monospaced()).lineLimit(1)
                        if host.jumpHostId != nil {
                            Image(systemName: "arrow.triangle.branch").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.accent2)
                        }
                    }
                    .foregroundStyle(.secondary)
                    if !host.tags.isEmpty {
                        HStack(spacing: 4) {
                            ForEach(host.tags.prefix(3), id: \.self) { t in
                                Text(t).font(.system(size: 10, weight: .semibold, design: .rounded))
                                    .padding(.horizontal, 6).padding(.vertical, 2)
                                    .background(Color(hex: host.color).opacity(0.16), in: Capsule())
                                    .foregroundStyle(Color(hex: host.color))
                            }
                        }
                    }
                }
                Spacer(minLength: 4)
                Button(action: onOpen) {
                    Image(systemName: "apple.terminal.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color(hex: host.color))
                        .frame(width: 38, height: 38)
                        .background(Color(hex: host.color).opacity(0.14), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("Buka Terminal"))
            }
            .padding(14)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(alignment: .leading) {
                // Garis warna host di tepi kiri
                RoundedRectangle(cornerRadius: 2).fill(Color(hex: host.color)).frame(width: 3, height: 28).offset(x: 0)
            }
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.cardStroke))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .onTapGesture(perform: onTap)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(named: L("Buka Terminal"), onOpen)
        .contextMenu {
            Button(action: onOpen) { Label(L("Connect"), systemImage: "bolt.fill") }
            Button(action: onSftp) { Label(L("Buka SFTP"), systemImage: "folder") }
            Button(action: onServer) { Label(L("Info & Kelola Server"), systemImage: "gauge.with.dots.needle.67percent") }
            Button(action: onDocker) { Label("Docker", systemImage: "shippingbox") }
            Divider()
            Button(action: onEdit) { Label(L("Edit"), systemImage: "pencil") }
            Button(action: onDuplicate) { Label(L("Duplikat"), systemImage: "doc.on.doc") }
            Button { UIPasteboard.general.string = host.hostname } label: { Label(L("Salin alamat"), systemImage: "doc.on.clipboard") }
            Button(role: .destructive, action: onDelete) { Label(L("Hapus"), systemImage: "trash") }
        }
    }
}

/// Mengecil sedikit saat ditekan.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.djieSnappy, value: configuration.isPressed)
    }
}
