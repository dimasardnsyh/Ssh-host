import Charts
import Observation
import SwiftUI

/// Satu server di Dashboard: koneksi ServerMonitor yang mengambil sampel tiap 5 detik
/// dan menyambung ulang sendiri saat server tidak bisa dihubungi.
@MainActor
@Observable
final class ServerTile: Identifiable {
    enum State: Equatable { case connecting, online, offline(String) }

    var host: Host
    var id: String { host.id }
    var state: State = .connecting
    var info: ServerInfo?
    var sample: ServerSample?
    /// Riwayat CPU untuk grafik kecil.
    var cpu: [Double] = []

    @ObservationIgnored private var task: Task<Void, Never>?

    init(host: Host) { self.host = host }

    var memFraction: Double { sample.map { $0.memTotalBytes > 0 ? Double($0.memUsedBytes) / Double($0.memTotalBytes) : 0 } ?? 0 }
    var diskFraction: Double { sample.map { $0.diskTotalBytes > 0 ? Double($0.diskUsedBytes) / Double($0.diskTotalBytes) : 0 } ?? 0 }
    var cpuFraction: Double { Double(sample?.cpuPercent ?? 0) / 100 }
    /// Ada metrik di atas 90% (perlu perhatian).
    var hot: Bool { state == .online && max(cpuFraction, memFraction, diskFraction) >= 0.9 }

    func start(target: SshTarget, jump: SshTarget?) {
        guard task == nil else { return }
        if case .offline = state { state = .connecting }
        task = Task { [weak self] in
            while !Task.isCancelled {
                var monitor: ServerMonitor?
                do {
                    let m = try await ServerMonitor.connectVia(jump: jump, target: target)
                    monitor = m
                    guard let self, !Task.isCancelled else { await m.close(); return }
                    if self.info == nil { self.info = try? await m.info() }
                    while !Task.isCancelled {
                        let s = try await m.sample()
                        withAnimation(.easeOut(duration: 0.3)) {
                            self.sample = s
                            self.state = .online
                            self.cpu.append(Double(s.cpuPercent))
                            if self.cpu.count > 30 { self.cpu.removeFirst() }
                        }
                        try await Task.sleep(for: .seconds(5))
                    }
                    await m.close()
                } catch is CancellationError {
                    await monitor?.close()
                    return
                } catch {
                    await monitor?.close()
                    guard let self, !Task.isCancelled else { return }
                    withAnimation(.djie) { self.state = .offline(error.djieMessage) }
                    try? await Task.sleep(for: .seconds(20))
                }
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }
}

@MainActor
@Observable
final class DashboardModel {
    var tiles: [String: ServerTile] = [:]
    var running = false

    func start(_ app: AppModel) {
        running = true
        let ids = Set(app.hosts.map(\.id))
        for (id, t) in tiles where !ids.contains(id) { t.stop(); tiles[id] = nil }
        for h in app.hosts {
            let t = tiles[h.id] ?? ServerTile(host: h)
            t.host = h
            tiles[h.id] = t
            t.start(target: app.sshTarget(for: h), jump: app.jumpTarget(for: h))
        }
    }

    func stop() {
        running = false
        tiles.values.forEach { $0.stop() }
    }

    var online: Int { tiles.values.filter { $0.state == .online }.count }
    var offline: Int { tiles.values.filter { if case .offline = $0.state { true } else { false } }.count }
    var hot: Int { tiles.values.filter(\.hot).count }
}

/// Ringkasan & kartu live semua server (mode Dashboard di halaman Hosts).
struct DashboardGrid: View {
    @Environment(AppModel.self) private var model
    let hosts: [Host]

    var body: some View {
        let d = model.dashboard
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                summary("\(d.online)", L("online"), Theme.online)
                summary("\(d.offline)", L("offline"), .red)
                summary("\(d.hot)", L("perlu perhatian"), .orange)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 165), spacing: 10)], spacing: 10) {
                ForEach(hosts) { h in
                    if let t = d.tiles[h.id] {
                        TileCard(tile: t).onTapGesture { model.openServer(h) }
                    }
                }
            }
        }
    }

    private func summary(_ v: String, _ t: String, _ c: Color) -> some View {
        VStack(spacing: 2) {
            Text(v).font(.system(.title3, design: .rounded).bold().monospacedDigit()).foregroundStyle(c).contentTransition(.numericText())
            Text(t).font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .glassCard(padding: 10, radius: 16)
    }
}

private struct TileCard: View {
    let tile: ServerTile

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                HostBadge(color: tile.host.color, title: tile.host.title, size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(tile.host.title).font(.system(.footnote, design: .rounded).weight(.bold)).lineLimit(1)
                    Text(stateText).font(.system(size: 10, weight: .medium)).foregroundStyle(stateColor).lineLimit(1)
                }
                Spacer(minLength: 0)
                Circle().fill(stateColor).frame(width: 8, height: 8)
                    .shadow(color: stateColor.opacity(0.8), radius: tile.state == .online ? 4 : 0)
            }
            switch tile.state {
            case .online:
                if tile.cpu.count > 1 {
                    Chart(Array(tile.cpu.enumerated()), id: \.offset) { i, v in
                        AreaMark(x: .value("i", i), y: .value("cpu", v))
                            .foregroundStyle(LinearGradient(colors: [Color(hex: tile.host.color).opacity(0.4), .clear], startPoint: .top, endPoint: .bottom))
                            .interpolationMethod(.catmullRom)
                        LineMark(x: .value("i", i), y: .value("cpu", v))
                            .foregroundStyle(Color(hex: tile.host.color)).interpolationMethod(.catmullRom)
                    }
                    .chartYScale(domain: 0...100).chartXAxis(.hidden).chartYAxis(.hidden)
                    .frame(height: 34)
                }
                bar("CPU", tile.cpuFraction)
                bar("RAM", tile.memFraction)
                bar(L("Disk"), tile.diskFraction)
            case .connecting:
                ProgressView().frame(maxWidth: .infinity, minHeight: 80)
            case .offline(let msg):
                Text(msg).font(.caption2).foregroundStyle(.secondary).lineLimit(4).frame(maxWidth: .infinity, minHeight: 80, alignment: .topLeading)
            }
        }
        .padding(12)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(tile.hot ? AnyShapeStyle(Color.orange.opacity(0.7)) : AnyShapeStyle(Theme.cardStroke), lineWidth: tile.hot ? 1.5 : 1))
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var stateText: String {
        switch tile.state {
        case .online: tile.sample.map { L("Aktif {}", Fmt.uptime($0.uptimeSecs)) } ?? L("online")
        case .connecting: L("menghubungkan")
        case .offline: L("offline")
        }
    }

    private var stateColor: Color {
        switch tile.state {
        case .online: Theme.online
        case .connecting: .orange
        case .offline: .red
        }
    }

    private func bar(_ title: String, _ v: Double) -> some View {
        HStack(spacing: 6) {
            Text(title).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary).frame(width: 28, alignment: .leading)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.ink.opacity(0.08))
                    Capsule().fill(v >= 0.9 ? Color.red : v >= 0.75 ? .orange : Theme.accent).frame(width: g.size.width * min(1, max(0, v)))
                }
            }
            .frame(height: 5)
            Text("\(Int((v * 100).rounded()))%").font(.system(size: 10, weight: .semibold).monospacedDigit()).frame(width: 32, alignment: .trailing)
        }
        .animation(.djie, value: v)
    }
}
