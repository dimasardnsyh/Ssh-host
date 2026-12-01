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
                HostQuickActions(host: panel.host, current: .docker).padding(.horizontal, -14)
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
                    ForEach(panel.containers, id: \.id) { c in container(c) }
                case .compose:
                    if panel.projects.isEmpty { Text(L("Tidak ada proyek Compose")).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(30) }
                    ForEach(panel.projects, id: \.name) { p in project(p) }
                case .images:
                    ForEach(panel.images, id: \.id) { i in image(i) }
                }
            }
            .padding(.horizontal, 14).padding(.bottom, 30)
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

    private func container(_ c: DockerContainer) -> some View {
        let running = c.state == "running"
        let s = panel.stats[c.id] ?? panel.stats.first { c.id.hasPrefix($0.key) || $0.key.hasPrefix(c.id) }?.value
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: "shippingbox.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(running ? Theme.online : .secondary)
                    .frame(width: 40, height: 40)
                    .background((running ? Theme.online : Color.gray).opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(c.name).font(.system(.subheadline, design: .rounded).weight(.semibold)).lineLimit(1)
                    Text(c.image).font(.caption2.monospaced()).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                if panel.busy.contains(c.id) { ProgressView().controlSize(.small) } else {
                    Menu { actions(c) } label: { Image(systemName: "ellipsis.circle").font(.system(size: 20)).foregroundStyle(.secondary) }
                }
            }
            HStack(spacing: 8) {
                Text(c.status).font(.caption2).foregroundStyle(running ? Theme.online : .secondary).lineLimit(1)
                if !c.project.isEmpty {
                    Text(c.project).font(.caption2.weight(.semibold)).padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Theme.accent2.opacity(0.15), in: Capsule()).foregroundStyle(Theme.accent2)
                }
                Spacer()
                if running, let s {
                    Text("CPU \(String(format: "%.1f", s.cpuPercent))%").font(.caption2.monospacedDigit().weight(.semibold))
                    Text("RAM \(String(format: "%.1f", s.memPercent))%").font(.caption2.monospacedDigit().weight(.semibold)).foregroundStyle(Theme.accent3)
                }
            }
            if !c.ports.isEmpty {
                Text(c.ports).font(.caption2.monospaced()).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .padding(12)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.cardStroke))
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
