import Foundation
import Observation
import SwiftUI

/// Satu titik grafik (sudah dihitung jadi persen / kecepatan).
struct ServerPoint: Identifiable {
    let id = UUID()
    let time: Date
    let cpu: Double
    let mem: Double
    let rxPerSec: Double
    let txPerSec: Double
}

/// Panel server untuk satu host: info + sampel live (ServerMonitor) dan Kelola Server (ServerAdmin).
@MainActor
@Observable
final class ServerPanel: Identifiable {
    enum Status: Equatable { case connecting, connected, failed(String) }

    let id = UUID()
    let host: Host
    private let target: SshTarget
    private let jump: SshTarget?

    var status: Status = .connecting
    var info: ServerInfo?
    var last: ServerSample?
    var points: [ServerPoint] = []

    // Kelola Server
    var system: AdminSystem?
    var adminError: String?
    var processes: [ServerProcess] = []
    var services: [ServiceUnit] = []
    var cron: [CronLine] = []
    var logSources: [LogSource] = []
    var logText = ""
    var logCursor = ""
    var logViaSudo = false
    var loading = false

    @ObservationIgnored private var monitor: ServerMonitor?
    @ObservationIgnored private var admin: ServerAdmin?
    @ObservationIgnored private var poll: Task<Void, Never>?
    @ObservationIgnored private var prev: (ServerSample, Date)?

    init(host: Host, target: SshTarget, jump: SshTarget?) {
        self.host = host
        self.target = target
        self.jump = jump
    }

    // MARK: Info & grafik

    func connect() async {
        status = .connecting
        do {
            let m = try await ServerMonitor.connectVia(jump: jump, target: target)
            monitor = m
            info = try await m.info()
            withAnimation(.djie) { status = .connected }
            startPolling()
        } catch {
            withAnimation(.djie) { status = .failed(error.djieMessage) }
        }
    }

    /// Ambil sampel tiap 2 detik selama layar terbuka.
    func startPolling() {
        poll?.cancel()
        poll = Task { [weak self] in
            while !Task.isCancelled {
                await self?.sampleOnce()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    func stopPolling() {
        poll?.cancel()
        poll = nil
    }

    private func sampleOnce() async {
        guard let m = monitor, let s = try? await m.sample() else { return }
        let now = Date()
        var rx = 0.0, tx = 0.0
        if let (p, t) = prev {
            let dt = max(0.5, now.timeIntervalSince(t))
            rx = Double(s.netRxBytes &- p.netRxBytes) / dt
            tx = Double(s.netTxBytes &- p.netTxBytes) / dt
            if s.netRxBytes < p.netRxBytes { rx = 0 }
            if s.netTxBytes < p.netTxBytes { tx = 0 }
        }
        prev = (s, now)
        let mem = s.memTotalBytes > 0 ? Double(s.memUsedBytes) / Double(s.memTotalBytes) * 100 : 0
        withAnimation(.easeOut(duration: 0.3)) {
            last = s
            points.append(ServerPoint(time: now, cpu: Double(s.cpuPercent), mem: mem, rxPerSec: rx, txPerSec: tx))
            if points.count > 60 { points.removeFirst(points.count - 60) }
        }
    }

    func close() async {
        stopPolling()
        await monitor?.close()
        await admin?.close()
        monitor = nil
        admin = nil
    }

    // MARK: Kelola Server

    private func adminClient() async throws -> ServerAdmin {
        if let admin { return admin }
        let a = try await ServerAdmin.connectVia(jump: jump, target: target)
        admin = a
        system = try? await a.system()
        return a
    }

    private func run(_ work: (ServerAdmin) async throws -> Void) async {
        loading = true
        defer { loading = false }
        do {
            let a = try await adminClient()
            try await work(a)
            adminError = nil
        } catch {
            withAnimation(.djie) { adminError = error.djieMessage }
        }
    }

    func loadProcesses() async {
        await run { a in
            let list = try await a.processes()
            withAnimation(.djie) { processes = list.sorted { $0.cpuPercent > $1.cpuPercent } }
        }
    }

    func kill(_ p: ServerProcess, force: Bool) async {
        await run { a in try await a.kill(pid: p.pid, force: force) }
        await loadProcesses()
    }

    func loadServices() async {
        await run { a in
            let list = try await a.services()
            withAnimation(.djie) { services = list }
        }
    }

    func serviceAction(_ s: ServiceUnit, _ action: String) async {
        await run { a in try await a.serviceAction(name: s.name, action: action) }
        await loadServices()
    }

    func serviceStatus(_ s: ServiceUnit) async -> String {
        var out = ""
        await run { a in out = try await a.serviceStatus(name: s.name) }
        return out
    }

    func loadCron() async {
        await run { a in
            let list = try await a.cronList()
            withAnimation(.djie) { cron = list }
        }
    }

    func saveCron(_ lines: [CronLine]) async {
        await run { a in try await a.cronSave(lines: lines) }
        await loadCron()
    }

    func loadLogSources() async {
        await run { a in
            let list = try await a.logSources()
            withAnimation(.djie) { logSources = list }
        }
    }

    func readLog(_ source: LogSource, lines: UInt32 = 300) async {
        await run { a in
            let c = try await a.readLog(source: source.id, lines: lines, cursor: "", unit: "", priority: "")
            logText = c.text
            logCursor = c.cursor
            logViaSudo = c.viaSudo
        }
    }

    /// Ambil baris baru sejak pembacaan terakhir (mode ikuti).
    func followLog(_ source: LogSource) async {
        guard let a = admin, !logCursor.isEmpty,
              let c = try? await a.readLog(source: source.id, lines: 300, cursor: logCursor, unit: "", priority: "") else { return }
        if !c.text.isEmpty {
            logText += (logText.hasSuffix("\n") || logText.isEmpty ? "" : "\n") + c.text
            if logText.count > 400_000 { logText = String(logText.suffix(300_000)) }
        }
        logCursor = c.cursor
    }
}

enum Fmt {
    static func bytes(_ b: UInt64) -> String { ByteCountFormatter.string(fromByteCount: Int64(b), countStyle: .memory) }
    static func rate(_ bps: Double) -> String {
        bps < 1 ? "0 B/s" : ByteCountFormatter.string(fromByteCount: Int64(bps), countStyle: .binary) + "/s"
    }

    static func uptime(_ secs: UInt64) -> String {
        let d = secs / 86400, h = (secs % 86400) / 3600, m = (secs % 3600) / 60
        if d > 0 { return L("{} hari {} jam", d, h) }
        if h > 0 { return L("{} jam {} mnt", h, m) }
        return L("{} mnt", m)
    }
}
