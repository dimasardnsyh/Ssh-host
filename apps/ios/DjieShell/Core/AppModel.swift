import Foundation
import Observation
import SwiftUI

enum Config {
    /// Folder data app: `Library/Application Support/Djie Shell`.
    static let appSupport: URL = {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Djie Shell", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    static var vaultPath: String { appSupport.appendingPathComponent("vault.djie").path }

    /// Core menyimpan `~/.ssh/known_hosts` di bawah `$HOME`; di iOS root container tidak bisa ditulis,
    /// jadi `HOME` diarahkan ke folder data app sebelum core dipakai.
    static func prepareEnvironment() {
        setenv("HOME", appSupport.path, 1)
    }
}

enum Phase { case welcome, locked, main }

@MainActor
@Observable
final class AppModel {
    var phase: Phase
    var hosts: [Host] = []
    var keys: [SshKey] = []
    var snippets: [Snippet] = []
    var sessions: [TerminalSession] = []
    /// Sesi yang sedang dibuka di layar terminal.
    var activeSession: TerminalSession?
    var toast: String?

    private var vault: Vault?

    init() {
        Config.prepareEnvironment()
        phase = vaultExists(path: Config.vaultPath) ? .locked : .welcome
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-DjieDemo") { loadDemo() }
        #endif
    }

    #if DEBUG
    /// Vault sementara berisi contoh data (build debug, argumen `-DjieDemo`). Vault asli tidak disentuh.
    var demoTab: Int = {
        let a = ProcessInfo.processInfo.arguments
        return a.firstIndex(of: "-DjieDemoTab").flatMap { a.indices.contains($0 + 1) ? Int(a[$0 + 1]) : nil } ?? 0
    }()

    private func loadDemo() {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("djie-demo-\(UUID()).djie").path
        guard let v = try? Vault.create(path: path, password: "demo-password") else { return }
        let samples: [(String, String, String?, [String], String, String)] = [
            ("prod-api", "10.0.1.10", "Production", ["api", "prod"], "#3FD0B4", "ubuntu"),
            ("prod-db", "10.0.1.20", "Production", ["postgres"], "#F0616D", "postgres"),
            ("staging", "staging.djie.id", "Staging", ["web"], "#5B9CF5", "deploy"),
            ("homelab", "192.168.1.5", nil, ["pi"], "#9D7CF2", "pi"),
            ("proxmox", "192.168.1.2", nil, [], "#F2A65A", "root"),
        ]
        let key = try? v.generateKey(label: "iPhone")
        for (label, hostname, group, tags, color, user) in samples {
            var h = Host.blank()
            h.label = label; h.hostname = hostname; h.group = group; h.tags = tags; h.color = color; h.username = user
            if label.hasPrefix("prod"), let key { h.auth = .key; h.keyId = key.id }
            _ = try? v.upsertHost(host: h)
        }
        _ = try? v.generateKey(label: "MacBook")
        _ = try? v.upsertSnippet(snippet: Snippet(id: "", label: "Cek disk", command: "df -h", updatedAt: 0, deleted: false))
        _ = try? v.upsertSnippet(snippet: Snippet(id: "", label: "Update sistem", command: "sudo apt update && sudo apt upgrade -y", updatedAt: 0, deleted: false))
        _ = try? v.upsertSnippet(snippet: Snippet(id: "", label: "Log nginx", command: "tail -f /var/log/nginx/error.log", updatedAt: 0, deleted: false))
        vault = v
        reload()
        phase = .main
    }
    #endif

    // MARK: Vault

    func createVault(password: String) async throws {
        let path = Config.vaultPath
        let v = try await Task.detached { try Vault.create(path: path, password: password) }.value
        open(v)
        BiometricUnlock.store(key: v.exportKey())
    }

    func unlock(password: String) async throws {
        let path = Config.vaultPath
        let v = try await Task.detached { try Vault.unlock(path: path, password: password) }.value
        open(v)
        BiometricUnlock.store(key: v.exportKey())
    }

    func unlockWithBiometrics() async throws {
        let key = try await BiometricUnlock.retrieve()
        let path = Config.vaultPath
        let v = try await Task.detached { try Vault.unlockWithKey(path: path, key: key) }.value
        open(v)
    }

    func lock() {
        sessions.forEach { $0.disconnect() }
        sessions = []
        activeSession = nil
        vault = nil
        hosts = []; keys = []; snippets = []
        withAnimation(.djie) { phase = .locked }
    }

    private func open(_ v: Vault) {
        vault = v
        reload()
        withAnimation(.djie) { phase = .main }
    }

    private func reload() {
        guard let vault else { return }
        hosts = vault.hosts()
        keys = vault.keys()
        snippets = vault.snippets()
    }

    private func changed() {
        withAnimation(.djie) { reload() }
    }

    func flash(_ message: String) {
        withAnimation(.djie) { toast = message }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { [self] in
            if toast == message { withAnimation(.djie) { toast = nil } }
        }
    }

    // MARK: Hosts

    func save(_ host: Host) throws {
        guard let vault else { return }
        _ = try vault.upsertHost(host: host)
        changed()
    }

    func delete(_ host: Host) {
        try? vault?.deleteHost(id: host.id)
        changed()
    }

    func host(id: String?) -> Host? { id.flatMap { id in hosts.first { $0.id == id } } }
    func key(id: String?) -> SshKey? { id.flatMap { id in keys.first { $0.id == id } } }

    func sshTarget(for h: Host) -> SshTarget {
        let k = key(id: h.keyId)
        return SshTarget(hostname: h.hostname, port: h.port, username: h.username,
                         password: h.auth == .password ? h.password : nil,
                         privateKey: h.auth == .key ? k?.privateKey : nil,
                         passphrase: h.auth == .key ? k?.passphrase : nil,
                         useAgent: false, proxy: h.proxy)
    }

    // MARK: Terminal

    /// Buka sesi baru ke host dan tampilkan.
    func connect(_ host: Host) {
        let s = TerminalSession(host: host, target: sshTarget(for: host), startup: host.startupSnippet)
        sessions.append(s)
        activeSession = s
        s.connect()
    }

    func close(_ s: TerminalSession) {
        s.disconnect()
        sessions.removeAll { $0 === s }
        if activeSession === s { activeSession = nil }
    }

    /// Kembali dari latar belakang: iOS memutus koneksi, jadi sambung ulang sesi yang terputus.
    func resumeSessions() {
        for s in sessions where s.status.isDropped { s.connect() }
    }

    // MARK: Keychain

    func generateKey(label: String) throws -> SshKey? {
        guard let vault else { return nil }
        let k = try vault.generateKey(label: label)
        changed()
        return k
    }

    func importKey(label: String, privateKey: String, passphrase: String?) throws {
        guard let vault else { return }
        _ = try vault.importKey(label: label, privateKey: privateKey, passphrase: passphrase)
        changed()
    }

    func renameKey(_ key: SshKey, to label: String) {
        try? vault?.renameKey(id: key.id, label: label)
        changed()
    }

    func deleteKey(_ key: SshKey) {
        try? vault?.deleteKey(id: key.id)
        changed()
    }

    // MARK: Snippets

    func save(_ snippet: Snippet) {
        _ = try? vault?.upsertSnippet(snippet: snippet)
        changed()
    }

    func delete(_ snippet: Snippet) {
        try? vault?.deleteSnippet(id: snippet.id)
        changed()
    }

    // MARK: Impor host

    func importCheck(_ hosts: [ImportedHost]) -> [ImportedHost] {
        vault?.importCheck(hosts: hosts) ?? hosts
    }

    func importHosts(_ hosts: [ImportedHost]) throws -> ImportReport {
        guard let vault else { throw CoreError.NotFound }
        let report = try vault.importHosts(hosts: hosts)
        changed()
        return report
    }
}

extension Host: Identifiable {
    static func blank() -> Host {
        Host(id: "", hostname: "", label: "", group: nil, tags: [], color: Theme.hostColors[0],
             port: 22, username: "root", auth: .password, password: nil, keyId: nil,
             agentForwarding: false, startupSnippet: nil, jumpHostId: nil, proxy: nil, env: [],
             charset: "UTF-8", terminalTheme: nil, updatedAt: 0, deleted: false)
    }

    var title: String { label.isEmpty ? hostname : label }
    var address: String { port == 22 ? "\(username)@\(hostname)" : "\(username)@\(hostname):\(port)" }
}

extension SshKey: Identifiable {}
extension Snippet: Identifiable {}
