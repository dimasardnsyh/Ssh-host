import Charts
import SwiftUI

/// Info server & Kelola Server untuk satu host.
struct ServerScreen: View {
    @Environment(AppModel.self) private var model
    let panel: ServerPanel

    enum Page: String, CaseIterable, Identifiable {
        case overview, processes, services, cron, logs
        var id: String { rawValue }
        var title: String {
            switch self {
            case .overview: L("Ringkasan")
            case .processes: L("Proses")
            case .services: L("Service")
            case .cron: "Cron"
            case .logs: L("Log")
            }
        }
        var icon: String {
            switch self {
            case .overview: "gauge.with.dots.needle.67percent"
            case .processes: "cpu"
            case .services: "gearshape.2"
            case .cron: "clock.arrow.circlepath"
            case .logs: "doc.plaintext"
            }
        }
    }

    @State private var page: Page = .overview

    var body: some View {
        VStack(spacing: 0) {
            switch panel.status {
            case .connecting:
                VStack(spacing: 14) {
                    ProgressView().controlSize(.large)
                    Text(L("Menghubungkan ke {}…", panel.host.address)).font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let msg):
                EmptyState(symbol: "exclamationmark.triangle.fill", title: L("Gagal terhubung"), text: msg) {
                    Button { Task { await panel.connect() } } label: { Label(L("Coba lagi"), systemImage: "arrow.clockwise") }
                        .buttonStyle(PrimaryButtonStyle())
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .connected:
                pager
                Group {
                    switch page {
                    case .overview: OverviewPage(panel: panel)
                    case .processes: ProcessesPage(panel: panel)
                    case .services: ServicesPage(panel: panel)
                    case .cron: CronPage(panel: panel)
                    case .logs: LogsPage(panel: panel)
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
        .djiePage()
        .navigationTitle(panel.host.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { model.connect(panel.host) } label: { Label(L("Buka terminal"), systemImage: "apple.terminal") }
                    Button { model.openSftp(panel.host) } label: { Label(L("Buka SFTP"), systemImage: "folder") }
                    Button { model.openDocker(panel.host) } label: { Label("Docker", systemImage: "shippingbox") }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .task { if panel.status == .connecting { await panel.connect() } else { panel.startPolling() } }
        .onDisappear { panel.stopPolling() }
    }

    private var pager: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Page.allCases) { p in
                    Button { withAnimation(.djieSnappy) { page = p } } label: {
                        Label(p.title, systemImage: p.icon)
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .foregroundStyle(page == p ? Color.black.opacity(0.85) : Color.primary)
                            .background {
                                if page == p { Capsule().fill(Theme.brandGradient) } else { Capsule().fill(Theme.ink.opacity(0.07)) }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
        }
    }
}

// MARK: - Ringkasan

private struct OverviewPage: View {
    let panel: ServerPanel

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                if let i = panel.info { header(i) }
                gauges
                chartCard(L("CPU & RAM"), legend: [("CPU", Theme.accent), ("RAM", Theme.accent3)]) {
                    Chart(panel.points) { p in
                        LineMark(x: .value("t", p.time), y: .value("%", p.cpu), series: .value("s", "CPU"))
                            .foregroundStyle(Theme.accent).interpolationMethod(.catmullRom)
                        AreaMark(x: .value("t", p.time), y: .value("%", p.cpu), series: .value("s", "CPU"))
                            .foregroundStyle(LinearGradient(colors: [Theme.accent.opacity(0.3), .clear], startPoint: .top, endPoint: .bottom))
                            .interpolationMethod(.catmullRom)
                        LineMark(x: .value("t", p.time), y: .value("%", p.mem), series: .value("s", "RAM"))
                            .foregroundStyle(Theme.accent3).interpolationMethod(.catmullRom)
                    }
                    .chartYScale(domain: 0...100)
                    .chartYAxis { AxisMarks(values: [0, 50, 100]) { v in AxisGridLine(); AxisValueLabel { Text("\(v.as(Int.self) ?? 0)%") } } }
                    .chartXAxis(.hidden)
                }
                chartCard(L("Jaringan"), legend: [("↓ " + Fmt.rate(panel.points.last?.rxPerSec ?? 0), Theme.accent2),
                                                   ("↑ " + Fmt.rate(panel.points.last?.txPerSec ?? 0), Color(hex: "#F2A65A"))]) {
                    Chart(panel.points) { p in
                        LineMark(x: .value("t", p.time), y: .value("B/s", p.rxPerSec), series: .value("s", "rx"))
                            .foregroundStyle(Theme.accent2).interpolationMethod(.catmullRom)
                        LineMark(x: .value("t", p.time), y: .value("B/s", p.txPerSec), series: .value("s", "tx"))
                            .foregroundStyle(Color(hex: "#F2A65A")).interpolationMethod(.catmullRom)
                    }
                    .chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) { v in AxisGridLine(); AxisValueLabel { Text(Fmt.rate(v.as(Double.self) ?? 0)) } } }
                    .chartXAxis(.hidden)
                }
                if let i = panel.info, !i.disks.isEmpty { disks(i) }
                if let i = panel.info { specs(i) }
            }
            .padding(.horizontal, 14).padding(.bottom, 30)
        }
    }

    private func header(_ i: ServerInfo) -> some View {
        HStack(spacing: 14) {
            HostBadge(color: panel.host.color, title: panel.host.title, size: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text(i.hostname).font(.system(.headline, design: .rounded)).lineLimit(1)
                Text(i.os).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                if let up = panel.last?.uptimeSecs ?? i.uptimeSecs {
                    Label(L("Aktif {}", Fmt.uptime(up)), systemImage: "clock").font(.caption2).foregroundStyle(Theme.online)
                }
            }
            Spacer()
        }
        .glassCard(padding: 14, radius: 18)
    }

    private var gauges: some View {
        let s = panel.last
        let mem = s.map { $0.memTotalBytes > 0 ? Double($0.memUsedBytes) / Double($0.memTotalBytes) : 0 } ?? 0
        let disk = s.map { $0.diskTotalBytes > 0 ? Double($0.diskUsedBytes) / Double($0.diskTotalBytes) : 0 } ?? 0
        return HStack(spacing: 10) {
            Ring(title: "CPU", value: Double(s?.cpuPercent ?? 0) / 100, detail: L("load {}", String(format: "%.2f", s?.load1 ?? 0)), color: Theme.accent)
            Ring(title: "RAM", value: mem, detail: s.map { Fmt.bytes($0.memUsedBytes) } ?? "–", color: Theme.accent3)
            Ring(title: L("Disk"), value: disk, detail: s.map { Fmt.bytes($0.diskUsedBytes) } ?? "–", color: Color(hex: "#F2A65A"))
        }
    }

    private func chartCard<C: View>(_ title: String, legend: [(String, Color)], @ViewBuilder chart: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).font(.system(.subheadline, design: .rounded).weight(.semibold))
                Spacer()
                ForEach(legend, id: \.0) { l in
                    HStack(spacing: 4) {
                        Circle().fill(l.1).frame(width: 6, height: 6)
                        Text(l.0).font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
            }
            if panel.points.count < 2 {
                ProgressView().frame(maxWidth: .infinity, minHeight: 120)
            } else {
                chart().frame(height: 130)
            }
        }
        .glassCard(padding: 14, radius: 18)
    }

    private func disks(_ i: ServerInfo) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L("Storage")).font(.system(.subheadline, design: .rounded).weight(.semibold))
            ForEach(i.disks, id: \.mount) { d in
                let f = d.totalBytes > 0 ? Double(d.usedBytes) / Double(d.totalBytes) : 0
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(d.mount).font(.caption.monospaced()).lineLimit(1)
                        Spacer()
                        Text("\(Fmt.bytes(d.usedBytes)) / \(Fmt.bytes(d.totalBytes))").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    ProgressView(value: f).tint(f > 0.9 ? .red : f > 0.75 ? .orange : Theme.accent)
                }
            }
        }
        .glassCard(padding: 14, radius: 18)
    }

    private func specs(_ i: ServerInfo) -> some View {
        VStack(spacing: 8) {
            spec("cpu", "CPU", "\(i.cpuModel) · \(i.cpuCores) core")
            spec("memorychip", "RAM", Fmt.bytes(i.memTotalBytes) + (i.swapTotalBytes > 0 ? " · swap " + Fmt.bytes(i.swapTotalBytes) : ""))
            spec("terminal", "Kernel", "\(i.kernel) (\(i.arch))")
            spec("chart.line.uptrend.xyaxis", "Load", i.load)
        }
        .glassCard(padding: 14, radius: 18)
    }

    private func spec(_ icon: String, _ title: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon).font(.caption).foregroundStyle(Theme.accent).frame(width: 18)
            Text(title).font(.caption.weight(.semibold)).frame(width: 52, alignment: .leading)
            Text(value).font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Cincin persentase.
private struct Ring: View {
    let title: String
    let value: Double
    let detail: String
    let color: Color

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle().stroke(Theme.ink.opacity(0.08), lineWidth: 8)
                Circle().trim(from: 0, to: min(1, max(0, value)))
                    .stroke(AngularGradient(colors: [color.opacity(0.6), color], center: .center), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.djie, value: value)
                Text("\(Int((value * 100).rounded()))%").font(.system(size: 16, weight: .bold, design: .rounded)).contentTransition(.numericText())
            }
            .frame(width: 66, height: 66)
            Text(title).font(.caption.weight(.semibold))
            Text(detail).font(.caption2.monospacedDigit()).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .glassCard(padding: 12, radius: 18)
    }
}

// MARK: - Proses

private struct ProcessesPage: View {
    let panel: ServerPanel
    @State private var query = ""
    @State private var killing: ServerProcess?

    private var filtered: [ServerProcess] {
        let q = query.lowercased()
        return q.isEmpty ? panel.processes : panel.processes.filter { $0.command.lowercased().contains(q) || $0.user.lowercased().contains(q) || String($0.pid) == q }
    }

    var body: some View {
        AdminList(panel: panel, refresh: { await panel.loadProcesses() }) {
            SearchBar(text: $query)
            ForEach(filtered.prefix(200), id: \.pid) { p in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(p.command).font(.caption.monospaced()).lineLimit(2)
                        HStack(spacing: 8) {
                            Text("PID \(p.pid)")
                            Text(p.user)
                            Text(p.elapsed)
                        }
                        .font(.caption2).foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(String(format: "%.1f%%", p.cpuPercent)).font(.caption.monospacedDigit().weight(.semibold))
                            .foregroundStyle(p.cpuPercent > 50 ? .orange : Theme.accent)
                        Text(Fmt.bytes(p.rssBytes)).font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
                .padding(12)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .contextMenu {
                    Button(role: .destructive) { killing = p } label: { Label(L("Hentikan proses"), systemImage: "xmark.octagon") }
                }
            }
        }
        .confirmationDialog(L("Hentikan PID {}?", killing?.pid ?? 0), isPresented: Binding(get: { killing != nil }, set: { if !$0 { killing = nil } }),
                            titleVisibility: .visible) {
            Button(L("Hentikan (SIGTERM)"), role: .destructive) { if let p = killing { Task { await panel.kill(p, force: false) } } }
            Button(L("Paksa (SIGKILL)"), role: .destructive) { if let p = killing { Task { await panel.kill(p, force: true) } } }
        } message: { Text(killing?.command ?? "") }
        .task { if panel.processes.isEmpty { await panel.loadProcesses() } }
    }
}

// MARK: - Service

private struct ServicesPage: View {
    let panel: ServerPanel
    @State private var query = ""
    @State private var onlyActive = true
    @State private var status: (String, String)?

    private var filtered: [ServiceUnit] {
        panel.services.filter { s in
            (!onlyActive || s.active == "active" || s.active == "failed")
                && (query.isEmpty || s.name.lowercased().contains(query.lowercased()) || s.description.lowercased().contains(query.lowercased()))
        }
    }

    var body: some View {
        AdminList(panel: panel, refresh: { await panel.loadServices() }) {
            SearchBar(text: $query)
            Toggle(L("Hanya yang aktif / gagal"), isOn: $onlyActive).font(.footnote).tint(Theme.accent)
            ForEach(filtered, id: \.name) { s in
                HStack(spacing: 12) {
                    Circle().fill(color(s)).frame(width: 9, height: 9)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.name).font(.system(.subheadline, design: .rounded).weight(.semibold)).lineLimit(1)
                        Text(s.description).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Text(s.sub).font(.caption2.weight(.semibold)).foregroundStyle(color(s))
                    Menu { actions(s) } label: {
                        Image(systemName: "ellipsis.circle").font(.system(size: 18)).foregroundStyle(.secondary)
                    }
                }
                .padding(12)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .contextMenu { actions(s) }
            }
        }
        .sheet(item: Binding(get: { status.map { StatusText(title: $0.0, text: $0.1) } }, set: { if $0 == nil { status = nil } })) { s in
            NavigationStack {
                ScrollView {
                    Text(s.text).font(.system(size: 12, design: .monospaced)).textSelection(.enabled).padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .navigationTitle(s.title).navigationBarTitleDisplayMode(.inline)
            }
            .presentationDetents([.medium, .large])
        }
        .task { if panel.services.isEmpty { await panel.loadServices() } }
    }

    @ViewBuilder private func actions(_ s: ServiceUnit) -> some View {
        Button { Task { status = (s.name, await panel.serviceStatus(s)) } } label: { Label(L("Status"), systemImage: "info.circle") }
        Divider()
        if s.active == "active" {
            Button { Task { await panel.serviceAction(s, "restart") } } label: { Label(L("Restart"), systemImage: "arrow.clockwise") }
            Button { Task { await panel.serviceAction(s, "reload") } } label: { Label(L("Reload"), systemImage: "arrow.triangle.2.circlepath") }
            Button(role: .destructive) { Task { await panel.serviceAction(s, "stop") } } label: { Label(L("Stop"), systemImage: "stop.fill") }
        } else {
            Button { Task { await panel.serviceAction(s, "start") } } label: { Label(L("Start"), systemImage: "play.fill") }
        }
        Divider()
        if s.enabled == "enabled" {
            Button { Task { await panel.serviceAction(s, "disable") } } label: { Label(L("Jangan jalan saat boot"), systemImage: "power") }
        } else if s.enabled == "disabled" {
            Button { Task { await panel.serviceAction(s, "enable") } } label: { Label(L("Jalan saat boot"), systemImage: "power") }
        }
    }

    private func color(_ s: ServiceUnit) -> Color {
        switch s.active {
        case "active": Theme.online
        case "failed": .red
        case "activating", "deactivating": .orange
        default: .gray
        }
    }
}

private struct StatusText: Identifiable {
    let title: String
    let text: String
    var id: String { title }
}

// MARK: - Cron

private struct CronPage: View {
    let panel: ServerPanel
    @State private var editing: EditJob?

    struct EditJob: Identifiable {
        let id = UUID()
        var index: Int?
        var schedule: String
        var command: String
    }

    var body: some View {
        AdminList(panel: panel, refresh: { await panel.loadCron() }) {
            HStack {
                Text(L("Crontab user {}", panel.system?.user ?? "")).font(.footnote).foregroundStyle(.secondary)
                Spacer()
                Button { editing = EditJob(index: nil, schedule: "0 3 * * *", command: "") } label: { Label(L("Tambah"), systemImage: "plus") }
                    .font(.footnote.weight(.semibold))
            }
            let jobs = panel.cron.enumerated().filter { $0.element.job != nil }
            if jobs.isEmpty && !panel.loading {
                Text(L("Belum ada jadwal cron")).font(.subheadline).foregroundStyle(.secondary).padding(.vertical, 30)
            }
            ForEach(jobs, id: \.offset) { i, line in
                if let job = line.job {
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(Lmsg(cronDescribe(schedule: job.schedule))).font(.system(.subheadline, design: .rounded).weight(.semibold))
                            Text(job.schedule).font(.caption2.monospaced()).foregroundStyle(Theme.accent)
                            Text(job.command).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(3)
                        }
                        Spacer()
                        Toggle("", isOn: Binding(get: { job.enabled }, set: { on in toggle(i, on) })).labelsHidden().tint(Theme.accent)
                    }
                    .padding(12)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .opacity(job.enabled ? 1 : 0.6)
                    .contextMenu {
                        Button { editing = EditJob(index: i, schedule: job.schedule, command: job.command) } label: { Label(L("Edit"), systemImage: "pencil") }
                        Button(role: .destructive) { remove(i) } label: { Label(L("Hapus"), systemImage: "trash") }
                    }
                }
            }
        }
        .sheet(item: $editing) { e in CronEditor(job: e) { saved in save(saved) } }
        .task { if panel.cron.isEmpty { await panel.loadCron() } }
    }

    private func toggle(_ i: Int, _ on: Bool) {
        var lines = panel.cron
        guard var job = lines[i].job else { return }
        job.enabled = on
        lines[i] = CronLine(raw: "", job: job)
        Task { await panel.saveCron(lines) }
    }

    private func remove(_ i: Int) {
        var lines = panel.cron
        lines.remove(at: i)
        Task { await panel.saveCron(lines) }
    }

    private func save(_ e: EditJob) {
        var lines = panel.cron
        let line = CronLine(raw: "", job: CronJob(schedule: e.schedule.trimmingCharacters(in: .whitespaces), command: e.command, enabled: true))
        if let i = e.index { lines[i] = line } else { lines.append(line) }
        Task { await panel.saveCron(lines) }
    }

    private struct CronEditor: View {
        @Environment(\.dismiss) private var dismiss
        @State var job: EditJob
        let onSave: (EditJob) -> Void

        private let presets = [("@reboot", L("Saat boot")), ("*/5 * * * *", L("Tiap 5 menit")), ("0 * * * *", L("Tiap jam")),
                               ("0 3 * * *", L("Tiap hari 03:00")), ("0 2 * * 0", L("Tiap Minggu 02:00"))]

        var body: some View {
            NavigationStack {
                Form {
                    Section {
                        TextField("* * * * *", text: $job.schedule).font(.body.monospaced())
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                ForEach(presets, id: \.0) { p in Button(p.1) { job.schedule = p.0 }.buttonStyle(.bordered).controlSize(.small) }
                            }
                        }
                    } header: { Text(L("Jadwal")) } footer: {
                        let ok = cronValid(schedule: job.schedule)
                        Label(ok ? Lmsg(cronDescribe(schedule: job.schedule)) : L("Format: menit jam tanggal bulan hari — mis. 30 2 * * 1-5"),
                              systemImage: ok ? "clock" : "exclamationmark.triangle")
                            .foregroundStyle(ok ? Theme.accent : .orange)
                    }
                    Section(L("Perintah")) {
                        TextEditor(text: $job.command).font(.body.monospaced()).frame(minHeight: 100)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                    }
                }
                .navigationTitle(job.index == nil ? L("Jadwal baru") : L("Edit jadwal"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(L("Batal")) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(L("Simpan")) { onSave(job); dismiss() }.bold()
                            .disabled(!cronValid(schedule: job.schedule) || job.command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
        }
    }
}

// MARK: - Log

private struct LogsPage: View {
    let panel: ServerPanel
    @State private var source: LogSource?
    @State private var follow = false

    var body: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(panel.logSources, id: \.id) { s in
                        Button { source = s; Task { await panel.readLog(s) } } label: {
                            Text(s.title).font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(source?.id == s.id ? AnyShapeStyle(Theme.accent.opacity(0.25)) : AnyShapeStyle(Theme.ink.opacity(0.07)), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
            }
            if let e = panel.adminError {
                Label(e, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.orange).padding(.horizontal, 14)
            }
            ScrollViewReader { proxy in
                ScrollView {
                    Text(panel.logText.isEmpty ? (source == nil ? L("Pilih sumber log di atas.") : "") : panel.logText)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(SwiftUI.Color(white: 0.85))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                    Color.clear.frame(height: 1).id("end")
                }
                .background(SwiftUI.Color(uiColor: Theme.terminalBg), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .padding(.horizontal, 14)
                .onChange(of: panel.logText) { _, _ in proxy.scrollTo("end", anchor: .bottom) }
            }
            HStack {
                Toggle(L("Ikuti"), isOn: $follow).toggleStyle(.button).tint(Theme.accent).disabled(source == nil)
                if panel.logViaSudo { Label("sudo", systemImage: "lock.open").font(.caption2).foregroundStyle(.secondary) }
                Spacer()
                Button { if let s = source { Task { await panel.readLog(s) } } } label: { Image(systemName: "arrow.clockwise") }.disabled(source == nil)
            }
            .padding(.horizontal, 14).padding(.bottom, 8)
        }
        .task { if panel.logSources.isEmpty { await panel.loadLogSources() } }
        .task(id: follow) {
            while follow, let s = source, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                await panel.followLog(s)
            }
        }
    }
}

// MARK: - Kerangka daftar

private struct AdminList<Content: View>: View {
    let panel: ServerPanel
    let refresh: () async -> Void
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                if let s = panel.system, !s.isRoot && !s.sudo {
                    Label(L("Login sebagai {} tanpa sudo: sebagian aksi butuh root.", s.user), systemImage: "person.badge.key")
                        .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                }
                if let e = panel.adminError {
                    Label(e, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                content
            }
            .padding(.horizontal, 14).padding(.bottom, 30)
        }
        .refreshable { await refresh() }
        .overlay { if panel.loading { ProgressView().padding(20).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14)) } }
    }
}
