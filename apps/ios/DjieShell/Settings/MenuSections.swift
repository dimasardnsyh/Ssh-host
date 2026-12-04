import SwiftUI

/// Semua fitur dalam kategori yang sama dengan macOS & Windows:
/// Utama · Server · File & Data · Akses & Jaringan · Alat · Komunitas.
/// Tab bar tetap berisi fitur utama; daftar ini membuat semuanya mudah ditemukan.
struct MenuSections: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group { sections }.tint(.primary)
    }

    @ViewBuilder private var sections: some View {
        Section(L("Utama")) {
            Button { openHosts(dashboard: true) } label: { MenuRow(icon: "gauge.with.dots.needle.67percent", color: "#3FD0B4", title: "Dashboard", arrow: true) }
                .id("menu-utama")
            Button { openHosts(dashboard: false) } label: {
                MenuRow(icon: "server.rack", color: "#5B9CF5", title: "Hosts", value: "\(model.hosts.count)", arrow: true)
            }
        }
        Section("Server") {
            NavigationLink { HostPicker(feature: .server) } label: { MenuRow(icon: "slider.horizontal.3", color: "#3FD0B4", title: L("Kelola Server")) }
            NavigationLink { HostPicker(feature: .docker) } label: { MenuRow(icon: "shippingbox.fill", color: "#9D7CF2", title: "Docker") }
        }
        Section(L("File & Data")) {
            NavigationLink { HostPicker(feature: .sftp) } label: { MenuRow(icon: "folder.fill", color: "#5B9CF5", title: "SFTP") }
            Button { model.selectedTab = 3 } label: {
                MenuRow(icon: "cylinder.split.1x2.fill", color: "#F0616D", title: "Database", value: "\(model.databases.count)", arrow: true)
            }
        }
        Section(L("Akses & Jaringan")) {
            NavigationLink { KeychainView(embedded: true) } label: {
                MenuRow(icon: "key.horizontal.fill", color: "#EAB308", title: L("Keychain"), value: "\(model.keys.count)")
            }
            NavigationLink { KnownHostsView() } label: { MenuRow(icon: "touchid", color: "#9D7CF2", title: "Known Hosts") }
            Button { model.selectedTab = 2 } label: {
                MenuRow(icon: "point.3.connected.trianglepath.dotted", color: "#F2A65A", title: "Port Forwarding", value: "\(model.forwards.count)", arrow: true)
            }
        }
        Section(L("Alat")) {
            NavigationLink { SnippetsView(embedded: true) } label: {
                MenuRow(icon: "curlybraces", color: "#9D7CF2", title: L("Snippets"), value: "\(model.snippets.count)")
            }
            .id("menu-alat")
        }
        Section(L("Komunitas")) {
            NavigationLink { DonateView() } label: { MenuRow(icon: "heart.fill", color: "#F0616D", title: L("Donasi")) }
            NavigationLink { AboutView() } label: { MenuRow(icon: "info.circle.fill", color: "#5B9CF5", title: L("Tentang")) }
            Link(destination: Links.issues) { MenuRow(icon: "ladybug.fill", color: "#F2A65A", title: L("Laporkan bug"), value: nil) }
        }
    }

    private func openHosts(dashboard: Bool) {
        UserDefaults.standard.set(dashboard, forKey: "hosts.dashboard")
        model.routes = []
        model.selectedTab = 0
    }
}

/// Satu baris menu: ikon berwarna, judul, angka opsional.
struct MenuRow: View {
    let icon: String
    let color: String
    let title: String
    var value: String?
    /// Panah seperti NavigationLink (untuk baris tombol yang pindah halaman/tab).
    var arrow = false

    var body: some View {
        HStack(spacing: 12) {
            MenuIcon(icon: icon, color: color)
            Text(title).foregroundStyle(.primary)
            Spacer()
            if let value { Text(value).foregroundStyle(.secondary) }
            if arrow { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary) }
        }
        .contentShape(Rectangle())
    }
}

/// Pilih host untuk fitur yang bekerja per server (Kelola Server, Docker, SFTP).
struct HostPicker: View {
    enum Feature { case server, docker, sftp }

    @Environment(AppModel.self) private var model
    let feature: Feature

    private var title: String {
        switch feature {
        case .server: L("Kelola Server")
        case .docker: "Docker"
        case .sftp: "SFTP"
        }
    }

    private var grouped: [(String, [Host])] {
        let dict = Dictionary(grouping: model.hosts) { $0.group?.isEmpty == false ? $0.group! : "" }
        return dict.keys.sorted { a, b in a.isEmpty ? false : (b.isEmpty ? true : a < b) }.map { ($0, dict[$0]!) }
    }

    var body: some View {
        List {
            if model.hosts.isEmpty {
                Text(L("Belum ada host")).foregroundStyle(.secondary)
            }
            ForEach(grouped, id: \.0) { group, hosts in
                Section(group.isEmpty ? "Hosts" : group) {
                    ForEach(hosts) { h in
                        Button { open(h) } label: {
                            HStack(spacing: 12) {
                                HostBadge(color: h.color, title: h.title, size: 34)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(h.title).font(.body.weight(.medium)).foregroundStyle(.primary).lineLimit(1)
                                    Text(h.address).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
                            }
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .djiePage()
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Pindah ke tab Hosts lalu buka fiturnya untuk host ini.
    private func open(_ h: Host) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        model.routes = []
        model.selectedTab = 0
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            switch feature {
            case .server: model.openServer(h)
            case .docker: model.openDocker(h)
            case .sftp: model.openSftp(h)
            }
        }
    }
}

/// Ikon baris menu. Tenang: ikon garis satu warna; Aurora: kotak berwarna dengan ikon putih.
struct MenuIcon: View {
    let icon: String
    let color: String

    var body: some View {
        if Theme.calm {
            Image(systemName: icon.replacingOccurrences(of: ".fill", with: ""))
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(.secondary)
                .frame(width: 30, height: 30)
        } else {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(Color(hex: color).gradient, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }
}
