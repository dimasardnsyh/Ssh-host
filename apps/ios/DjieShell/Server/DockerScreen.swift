import Observation
import SwiftUI

/// Docker di satu server lewat SSH.
@MainActor
@Observable
final class DockerPanel: Identifiable {
    enum Status: Equatable { case connecting, connected, failed(String) }

    let id = UUID()
    let host: Host
    private let target: SshTarget
    private let jump: SshTarget?

    var status: Status = .connecting
    var info: DockerInfo?
    var containers: [DockerContainer] = []
    var stats: [String: DockerStat] = [:]
    var projects: [ComposeProject] = []
    var images: [DockerImage] = []
    var error: String?
    var busy: Set<String> = []

    @ObservationIgnored private var client: DockerClient?
    @ObservationIgnored private var poll: Task<Void, Never>?

    init(host: Host, target: SshTarget, jump: SshTarget?) {
        self.host = host
        self.target = target
        self.jump = jump
    }

    func connect() async {
        status = .connecting
        do {
            let c = try await DockerClient.connectVia(jump: jump, target: target)
            client = c
            info = try await c.info()
            withAnimation(.djie) { status = .connected }
            await refresh()
            startPolling()
        } catch {
            withAnimation(.djie) { status = .failed(error.djieMessage) }
        }
    }

    func refresh() async {
        guard let c = client else { return }
        do {
            let list = try await c.containers()
            let proj = (try? await c.composeProjects()) ?? []
            let imgs = (try? await c.images()) ?? []
            withAnimation(.djie) {
                containers = list.sorted { a, b in a.state == b.state ? a.name < b.name : a.state == "running" }
                projects = proj
                images = imgs
            }
            info = (try? await c.info()) ?? info
        } catch { fail(error) }
    }

    /// CPU/RAM container tiap 4 detik selama layar terbuka.
    func startPolling() {
        poll?.cancel()
        poll = Task { [weak self] in
            while !Task.isCancelled {
                if let c = self?.client, let s = try? await c.stats() {
                    withAnimation(.easeOut(duration: 0.3)) { self?.stats = Dictionary(s.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a }) }
                }
                try? await Task.sleep(for: .seconds(4))
            }
        }
    }

    func stopPolling() { poll?.cancel(); poll = nil }

    func action(_ c: DockerContainer, _ action: String) async {
        guard let client else { return }
        busy.insert(c.id)
        defer { busy.remove(c.id) }
        do { try await client.containerAction(id: c.id, action: action) } catch { fail(error) }
        await refresh()
    }

    func compose(_ p: ComposeProject, _ action: String) async {
        guard let client else { return }
        busy.insert(p.name)
        defer { busy.remove(p.name) }
        do { _ = try await client.composeAction(project: p.name, configFiles: p.configFiles, action: action) } catch { fail(error) }
        await refresh()
    }

    func removeImage(_ i: DockerImage) async {
        guard let client else { return }
        do { try await client.removeImage(id: i.id) } catch { fail(error) }
        await refresh()
    }

    func logs(_ c: DockerContainer) async -> String {
        guard let client else { return "" }
        do { return try await client.logs(id: c.id, tail: 500) } catch { return error.djieMessage }
    }

    func execCommand(_ c: DockerContainer) -> String? { try? client?.execCommand(id: c.id) }

    func close() async {
        stopPolling()
        await client?.close()
        client = nil
    }

    private func fail(_ e: Error) { withAnimation(.djie) { error = e.djieMessage } }
}

struct DockerScreen: View {
    @Environment(AppModel.self) private var model
    let panel: DockerPanel

    enum Page: String, CaseIterable, Identifiable {
        case containers, compose, images
        var id: String { rawValue }
        var title: String {
            switch self {
            case .containers: L("Container")
            case .compose: "Compose"
            case .images: L("Image")
            }
        }
    }

    @State private var page: Page = .containers
    @State private var logs: (String, String)?
    @State private var removing: DockerContainer?

    var body: some View {
        VStack(spacing: 0) {
            switch panel.status {
            case .connecting:
                VStack(spacing: 14) {
                    ProgressView().controlSize(.large)
                    Text(L("Menghubungkan ke Docker di {}…", panel.host.title)).font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let msg):
                EmptyState(symbol: "shippingbox", title: L("Docker tidak bisa dibuka"), text: msg) {
                    Button { Task { await panel.connect() } } label: { Label(L("Coba lagi"), systemImage: "arrow.clockwise") }
                        .buttonStyle(PrimaryButtonStyle())
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .connected:
                content
            }
        }
        .djiePage()
        .hostDock(panel.host, current: .docker, visible: panel.status == .connected)
        .navigationTitle(L("Docker · {}", panel.host.title))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: Binding(get: { logs.map { LogSheet(title: $0.0, text: $0.1) } }, set: { if $0 == nil { logs = nil } })) { s in
            NavigationStack {
                ScrollViewReader { proxy in
                    ScrollView {
                        Text(s.text).font(.system(size: 11, design: .monospaced)).foregroundStyle(SwiftUI.Color(white: 0.85))
                            .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(12)
                        SwiftUI.Color.clear.frame(height: 1).id("end")
                    }
                    .background(SwiftUI.Color(uiColor: Theme.terminalBg))
                    .onAppear { proxy.scrollTo("end", anchor: .bottom) }
                }
                .navigationTitle(s.title).navigationBarTitleDisplayMode(.inline)
            }
        }
        .confirmationDialog(L("Hapus container {}?", removing?.name ?? ""), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible) {
            Button(L("Hapus"), role: .destructive) { if let c = removing { Task { await panel.action(c, "rm") } } }
        } message: { Text(L("Container dihentikan dan dihapus. Volume tidak ikut dihapus.")) }
        .task { if panel.status == .connecting { await panel.connect() } else { panel.startPolling() } }
        .onDisappear { panel.stopPolling() }
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let i = panel.info { summary(i) }
                Picker("", selection: $page) {
                    ForEach(Page.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                if let e = panel.error {
                    Label(e, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.orange)
                }
                switch page {
                case .containers:
                    if panel.containers.isEmpty { Text(L("Belum ada container")).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(30) }
                    else { DockerColumnHeader() }
                    ForEach(panel.containers, id: \.id) { c in container(c) }
                case .compose:
                    if panel.projects.isEmpty { Text(L("Tidak ada proyek Compose")).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(30) }
                    ForEach(panel.projects, id: \.name) { p in project(p) }
                case .images:
                    ForEach(panel.images, id: \.id) { i in image(i) }
                }
            }
            .padding(.horizontal, 14).padding(.bottom, 96)
        }
        .refreshable { await panel.refresh() }
    }

    private func summary(_ i: DockerInfo) -> some View {
        HStack(spacing: 10) {
            stat("\(i.running)/\(i.containers)", L("berjalan"), Theme.online)
            stat("\(i.images)", L("image"), Theme.accent2)
            stat("v\(i.version)", i.usesSudo ? "sudo" : "docker", Theme.accent3)
        }
    }

    private func stat(_ v: String, _ t: String, _ c: Color) -> some View {
        VStack(spacing: 2) {
            Text(v).font(.system(.headline, design: .rounded).monospacedDigit()).foregroundStyle(c).lineLimit(1).minimumScaleFactor(0.7)
            Text(t).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .glassCard(padding: 12, radius: 16)
    }

    /// Baris container: nama & image, lalu status · port · CPU · memori dalam kolom berlebar tetap (sejajar antar baris).
    private func container(_ c: DockerContainer) -> some View {
        let running = c.state == "running"
        let s = panel.stats[c.id] ?? panel.stats.first { c.id.hasPrefix($0.key) || $0.key.hasPrefix(c.id) }?.value
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(c.name).font(.system(.subheadline, design: .rounded).weight(.semibold)).lineLimit(1)
                        if !c.project.isEmpty {
                            Text(c.project).font(.system(size: 10, weight: .semibold)).lineLimit(1)
                                .padding(.horizontal, 6).padding(.vertical, 1)
                                .background(Theme.accent2.opacity(0.14), in: Capsule()).foregroundStyle(Theme.accent2)
                        }
                    }
                    Text(c.image).font(.caption2.monospaced()).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
                Spacer(minLength: 4)
                if panel.busy.contains(c.id) { ProgressView().controlSize(.small) } else {
                    Menu { actions(c) } label: {
                        Image(systemName: "ellipsis").font(.system(size: 15, weight: .bold)).foregroundStyle(.secondary)
                            .frame(width: 30, height: 26).contentShape(Rectangle())
                    }
                }
            }
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Circle().fill(stateColor(c.state)).frame(width: 7, height: 7)
                    Text(shortStatus(c)).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: firstPort(c.ports).map { ":" + String($0) } ?? "–")
                    .frame(width: DockerCol.port, alignment: .leading)
                Text(verbatim: running && s != nil ? String(format: "%.1f%%", s!.cpuPercent) : "–")
                    .frame(width: DockerCol.cpu, alignment: .trailing)
                Text(verbatim: running ? s.map { memShort($0.memUsage) } ?? "–" : "–")
                    .frame(width: DockerCol.mem, alignment: .trailing)
            }
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.cardStroke))
        .opacity(running ? 1 : 0.75)
        .contextMenu { actions(c) }
    }

    @ViewBuilder private func actions(_ c: DockerContainer) -> some View {
        Button { Task { logs = (c.name, await panel.logs(c)) } } label: { Label(L("Log"), systemImage: "doc.plaintext") }
        if c.state == "running", let cmd = panel.execCommand(c) {
            Button { model.connect(panel.host, run: cmd) } label: { Label(L("Shell di container"), systemImage: "apple.terminal") }
        }
        Divider()
        if c.state == "running" {
            Button { Task { await panel.action(c, "restart") } } label: { Label(L("Restart"), systemImage: "arrow.clockwise") }
            Button { Task { await panel.action(c, "pause") } } label: { Label(L("Pause"), systemImage: "pause.fill") }
            Button { Task { await panel.action(c, "stop") } } label: { Label(L("Stop"), systemImage: "stop.fill") }
        } else if c.state == "paused" {
            Button { Task { await panel.action(c, "unpause") } } label: { Label(L("Lanjutkan"), systemImage: "play.fill") }
        } else {
            Button { Task { await panel.action(c, "start") } } label: { Label(L("Start"), systemImage: "play.fill") }
        }
        Divider()
        Button(role: .destructive) { removing = c } label: { Label(L("Hapus container"), systemImage: "trash") }
    }

    private func project(_ p: ComposeProject) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "square.stack.3d.up.fill").font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.accent2)
                .frame(width: 40, height: 40).background(Theme.accent2.opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(p.name).font(.system(.subheadline, design: .rounded).weight(.semibold))
                Text(p.status).font(.caption2).foregroundStyle(p.status.contains("running") ? Theme.online : .secondary)
            }
            Spacer()
            if panel.busy.contains(p.name) { ProgressView().controlSize(.small) } else {
                Menu {
                    Button { Task { await panel.compose(p, "up") } } label: { Label(L("Up"), systemImage: "play.fill") }
                    Button { Task { await panel.compose(p, "restart") } } label: { Label(L("Restart"), systemImage: "arrow.clockwise") }
                    Button { Task { await panel.compose(p, "pull") } } label: { Label(L("Pull image"), systemImage: "arrow.down.circle") }
                    Button { Task { await panel.compose(p, "stop") } } label: { Label(L("Stop"), systemImage: "stop.fill") }
                    Button(role: .destructive) { Task { await panel.compose(p, "down") } } label: { Label(L("Down"), systemImage: "xmark.circle") }
                } label: { Image(systemName: "ellipsis.circle").font(.system(size: 20)).foregroundStyle(.secondary) }
            }
        }
        .padding(12)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.cardStroke))
    }

    private func image(_ i: DockerImage) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(i.repository):\(i.tag)").font(.caption.monospaced().weight(.semibold)).lineLimit(1)
                Text("\(i.size) · \(i.created)").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
        }
        .padding(12)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contextMenu {
            Button(role: .destructive) { Task { await panel.removeImage(i) } } label: { Label(L("Hapus image"), systemImage: "trash") }
        }
    }
}

private struct LogSheet: Identifiable {
    let title: String
    let text: String
    var id: String { title }
}

/// Lebar kolom daftar container (sama di judul & setiap baris).
private enum DockerCol {
    static let port: CGFloat = 52
    static let cpu: CGFloat = 48
    static let mem: CGFloat = 70
}

private struct DockerColumnHeader: View {
    var body: some View {
        HStack(spacing: 8) {
            Text(L("Status")).frame(maxWidth: .infinity, alignment: .leading)
            Text(L("Port")).frame(width: DockerCol.port, alignment: .leading)
            Text("CPU").frame(width: DockerCol.cpu, alignment: .trailing)
            Text(L("Memori")).frame(width: DockerCol.mem, alignment: .trailing)
        }
        .font(.system(size: 10, weight: .semibold))
        .textCase(.uppercase)
        .tracking(0.6)
        .foregroundStyle(.tertiary)
        .padding(.horizontal, 12)
    }
}

private func stateColor(_ state: String) -> Color {
    switch state {
    case "running": Theme.online
    case "paused", "restarting": .orange
    case "dead": .red
    default: .gray
    }
}

/// "Up 3 days" → "Aktif 3 hari"; "Exited (0) 2 hours ago" → "Berhenti (0)" (sama dengan macOS).
private func shortStatus(_ c: DockerContainer) -> String {
    switch c.state {
    case "running":
        var t = c.status.replacingOccurrences(of: " (healthy)", with: "").replacingOccurrences(of: " (unhealthy)", with: " ⚠︎")
            .replacingOccurrences(of: "Less than a second", with: "<1 second")
        guard !L10n.shared.english else { return t }
        for (a, b) in [("About an hour", "±1 jam"), ("About a minute", "±1 menit"), ("<1 second", "<1 detik"),
                       ("an hour", "1 jam"), ("a minute", "1 menit"), (" seconds", " detik"), (" second", " detik"),
                       (" minutes", " menit"), (" hours", " jam"), (" days", " hari"), (" weeks", " minggu"), (" months", " bulan"),
                       (" years", " tahun"), ("Up ", "Aktif ")] {
            t = t.replacingOccurrences(of: a, with: b)
        }
        return t
    case "exited":
        if let r = c.status.range(of: #"\(\d+\)"#, options: .regularExpression) { return L("Berhenti {}", String(c.status[r])) }
        return L("Berhenti")
    case "paused": return L("Dijeda")
    case "restarting": return L("Memulai ulang")
    case "created": return L("Dibuat")
    default: return c.state
    }
}

/// "23.2MiB / 7.8GiB" → "23.2 MiB".
private func memShort(_ usage: String) -> String {
    let used = usage.components(separatedBy: " / ").first ?? usage
    return used.replacingOccurrences(of: #"([0-9.]+)([A-Za-z]+)"#, with: "$1 $2", options: .regularExpression)
}

/// Port host pertama dari string `docker ps` ("0.0.0.0:8000->8000/tcp, ...").
private func firstPort(_ ports: String) -> UInt16? {
    for p in ports.components(separatedBy: ", ") {
        guard let r = p.range(of: "->") else { continue }
        if let n = p[..<r.lowerBound].split(separator: ":").last.flatMap({ UInt16($0) }) { return n }
    }
    return nil
}
