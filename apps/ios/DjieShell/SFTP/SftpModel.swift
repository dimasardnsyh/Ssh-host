import Foundation
import Observation
import SwiftUI

/// Satu file / folder di server.
struct FileItem: Identifiable, Hashable {
    var id: String { path }
    let name: String
    let path: String
    let isDir: Bool
    let isSymlink: Bool
    let size: UInt64
    let modified: Date?
    let permissions: UInt32

    var ext: String { (name as NSString).pathExtension.lowercased() }

    /// Ikon SF Symbols menurut jenis file.
    var symbol: String {
        if isDir { return "folder.fill" }
        switch ext {
        case "jpg", "jpeg", "png", "gif", "webp", "heic", "svg", "bmp": return "photo.fill"
        case "mp4", "mov", "mkv", "avi", "webm": return "film.fill"
        case "mp3", "wav", "flac", "m4a", "ogg": return "music.note"
        case "zip", "gz", "tgz", "tar", "bz2", "xz", "7z", "rar": return "doc.zipper"
        case "pdf": return "doc.richtext.fill"
        case "sql", "db", "sqlite": return "cylinder.split.1x2.fill"
        case "sh", "bash", "zsh", "py", "js", "ts", "php", "rb", "go", "rs", "java", "c", "h", "cpp", "swift", "kt": return "chevron.left.forwardslash.chevron.right"
        case "json", "yml", "yaml", "toml", "ini", "conf", "cfg", "env", "xml": return "gearshape.fill"
        case "log", "txt", "md": return "doc.text.fill"
        case "key", "pem", "pub", "crt": return "key.fill"
        default: return name.hasPrefix(".") ? "gearshape.fill" : "doc.fill"
        }
    }

    var tint: String {
        if isDir { return "#5B9CF5" }
        switch symbol {
        case "photo.fill", "film.fill", "music.note": return "#E879C6"
        case "doc.zipper": return "#F2A65A"
        case "doc.richtext.fill": return "#F0616D"
        case "cylinder.split.1x2.fill": return "#9D7CF2"
        case "chevron.left.forwardslash.chevron.right", "gearshape.fill": return "#3FD0B4"
        case "key.fill": return "#EAB308"
        default: return "#94A3B8"
        }
    }

    /// Bisa dibuka di editor teks bawaan.
    var isText: Bool {
        guard !isDir else { return false }
        let text: Set<String> = ["", "txt", "md", "log", "conf", "cfg", "ini", "env", "json", "yml", "yaml", "toml", "xml", "sh", "bash",
                                 "zsh", "py", "js", "ts", "php", "rb", "go", "rs", "java", "c", "h", "cpp", "swift", "kt", "sql",
                                 "html", "css", "csv", "service", "htaccess", "properties", "lua", "pl"]
        return text.contains(ext) || name.hasPrefix(".")
    }
}

/// Satu transfer (upload / download).
@MainActor
@Observable
final class Transfer: Identifiable {
    enum Kind { case upload, download }
    enum State: Equatable { case running, done, failed(String), cancelled }

    let id = UUID()
    let kind: Kind
    let name: String
    var done: UInt64 = 0
    var total: UInt64 = 0
    var currentFile = ""
    var state: State = .running
    /// Lokasi file hasil download (untuk dibagikan / dibuka).
    var localURL: URL?

    var fraction: Double { total == 0 ? (state == .done ? 1 : 0) : min(1, Double(done) / Double(total)) }

    init(kind: Kind, name: String) {
        self.kind = kind
        self.name = name
    }
}

/// Progress dari core (thread Rust) ke UI, dengan throttle ±15 fps.
final class ProgressBridge: TransferProgress, @unchecked Sendable {
    private weak var transfer: Transfer?
    private let lock = NSLock()
    private var cancelled = false
    private var lastPush = Date.distantPast

    init(_ t: Transfer) { transfer = t }

    func cancel() { lock.lock(); cancelled = true; lock.unlock() }

    func onProgress(done: UInt64, total: UInt64, currentFile: String) {
        let now = Date()
        lock.lock()
        let push = now.timeIntervalSince(lastPush) > 0.066 || done == total
        if push { lastPush = now }
        lock.unlock()
        guard push else { return }
        Task { @MainActor [weak transfer] in
            transfer?.done = done
            transfer?.total = total
            transfer?.currentFile = currentFile
        }
    }

    func isCancelled() -> Bool { lock.lock(); defer { lock.unlock() }; return cancelled }
}

/// Satu koneksi SFTP ke host.
@MainActor
@Observable
final class SftpSession: Identifiable {
    enum Status: Equatable { case connecting, connected, failed(String) }

    let id = UUID()
    let host: Host
    private let target: SshTarget
    private let jump: SshTarget?
    var status: Status = .connecting
    var path = ""
    var home = ""
    var items: [FileItem] = []
    var loading = false
    var showHidden = false { didSet { Task { await refresh() } } }
    var transfers: [Transfer] = []
    var error: String?

    @ObservationIgnored private var client: SftpClient?
    @ObservationIgnored private var bridges: [UUID: ProgressBridge] = [:]

    init(host: Host, target: SshTarget, jump: SshTarget? = nil) {
        self.host = host
        self.target = target
        self.jump = jump
    }

    /// Folder unduhan: Documents/Downloads/<host> (terlihat di app Files → Di iPhone → Djie Shell).
    var downloadsDir: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let safe = host.title.replacingOccurrences(of: "/", with: "-")
        let dir = docs.appendingPathComponent("Downloads", isDirectory: true).appendingPathComponent(safe, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func connect() async {
        status = .connecting
        do {
            let c = try await SftpClient.connectVia(jump: jump, target: target)
            client = c
            home = (try? await c.home()) ?? "/"
            withAnimation(.djie) { status = .connected }
            await open(home)
        } catch {
            withAnimation(.djie) { status = .failed(error.djieMessage) }
        }
    }

    func close() async {
        bridges.values.forEach { $0.cancel() }
        if let c = client { await c.close() }
        client = nil
    }

    // MARK: Jelajah

    func open(_ path: String) async {
        guard let client else { return }
        loading = true
        defer { loading = false }
        do {
            let entries = try await client.list(path: path)
            let list = entries
                .filter { showHidden || !$0.name.hasPrefix(".") }
                .map { FileItem(name: $0.name, path: $0.path, isDir: $0.isDir, isSymlink: $0.isSymlink, size: $0.size,
                                modified: $0.modified > 0 ? Date(timeIntervalSince1970: TimeInterval($0.modified)) : nil,
                                permissions: $0.permissions) }
                .sorted { a, b in a.isDir != b.isDir ? a.isDir : a.name.localizedStandardCompare(b.name) == .orderedAscending }
            withAnimation(.djieSnappy) {
                self.path = path
                items = list
            }
        } catch {
            fail(error)
        }
    }

    func refresh() async { await open(path) }

    func up() async {
        guard path != "/" else { return }
        let parent = (path as NSString).deletingLastPathComponent
        await open(parent.isEmpty ? "/" : parent)
    }

    /// Bagian path untuk breadcrumb: [("/", "/"), ("var", "/var"), ...].
    var crumbs: [(name: String, path: String)] {
        var out: [(String, String)] = [("/", "/")]
        var acc = ""
        for part in path.split(separator: "/") {
            acc += "/" + part
            out.append((String(part), acc))
        }
        return out
    }

    // MARK: Ubah

    func mkdir(_ name: String) async {
        guard let client, !name.isEmpty else { return }
        do { try await client.mkdir(path: join(path, name)); await refresh() } catch { fail(error) }
    }

    func rename(_ item: FileItem, to name: String) async {
        guard let client, !name.isEmpty, name != item.name else { return }
        do { try await client.rename(from: item.path, to: join(path, name)); await refresh() } catch { fail(error) }
    }

    func chmod(_ item: FileItem, mode: UInt32) async {
        guard let client else { return }
        do { try await client.chmod(path: item.path, mode: mode); await refresh() } catch { fail(error) }
    }

    func delete(_ item: FileItem) async {
        guard let client else { return }
        do { try await client.remove(path: item.path) } catch { fail(error) }
        await refresh()
    }

    // MARK: File teks

    func readText(_ item: FileItem) async throws -> String {
        guard let client else { throw CoreError.NotFound }
        let data = try await client.readFile(path: item.path, maxBytes: 2_000_000)
        guard let s = String(data: data, encoding: .utf8) else {
            throw NSError(domain: "Djie", code: 1, userInfo: [NSLocalizedDescriptionKey: L("File ini bukan teks UTF-8")])
        }
        return s
    }

    func writeText(_ item: FileItem, _ text: String) async throws {
        guard let client else { throw CoreError.NotFound }
        try await client.writeFile(path: item.path, data: Data(text.utf8))
    }

    // MARK: Transfer

    /// Upload file lokal (sudah disalin ke folder sementara app) ke folder server saat ini.
    func upload(_ urls: [URL], cleanup: Bool) {
        guard let client else { return }
        let dir = path
        for url in urls {
            let t = Transfer(kind: .upload, name: url.lastPathComponent)
            start(t) { bridge in
                try await client.upload(local: url.path, remoteDir: dir, progress: bridge)
            } onDone: { [weak self] in
                if cleanup { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
                if self?.path == dir { await self?.refresh() }
            }
        }
    }

    /// Download ke folder unduhan app; `then` dipanggil dengan lokasi file setelah selesai.
    func download(_ item: FileItem, then: ((URL) -> Void)? = nil) {
        guard let client else { return }
        let dir = downloadsDir
        let before = Set((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [])
        let t = Transfer(kind: .download, name: item.name)
        start(t) { bridge in
            try await client.download(remote: item.path, localDir: dir.path, progress: bridge)
        } onDone: {
            // Core memberi nama unik jika sudah ada ("file (1).txt"): cari file yang baru muncul
            let after = Set((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [])
            let name = after.subtracting(before).first ?? item.name
            let url = dir.appendingPathComponent(name)
            t.localURL = url
            then?(url)
        }
    }

    /// Download ke folder sementara untuk pratinjau.
    func fetchForPreview(_ item: FileItem) async throws -> URL {
        guard let client else { throw CoreError.NotFound }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("preview-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(item.name)
        try await client.downloadFileTo(remote: item.path, localPath: url.path)
        return url
    }

    func cancel(_ t: Transfer) { bridges[t.id]?.cancel() }

    func clearFinished() {
        withAnimation(.djie) { transfers.removeAll { $0.state != .running } }
    }

    private func start(_ t: Transfer, _ work: @escaping (ProgressBridge) async throws -> Void, onDone: @escaping () async -> Void) {
        let bridge = ProgressBridge(t)
        bridges[t.id] = bridge
        withAnimation(.djie) { transfers.insert(t, at: 0) }
        Task {
            do {
                try await work(bridge)
                t.state = .done
                await onDone()
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            } catch CoreError.Cancelled {
                t.state = .cancelled
            } catch {
                t.state = .failed(error.djieMessage)
            }
            bridges[t.id] = nil
        }
    }

    private func fail(_ e: Error) {
        withAnimation(.djie) { error = e.djieMessage }
    }

    private func join(_ dir: String, _ name: String) -> String {
        dir.hasSuffix("/") ? dir + name : dir + "/" + name
    }
}
