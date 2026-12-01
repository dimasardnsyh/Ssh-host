import CoreText
import Foundation
import Observation
import SwiftTerm
import UIKit

/// Satu tab terminal: koneksi `SshShell` (core Rust) + `TerminalView` (SwiftTerm).
///
/// View dibuat sekali per sesi agar riwayat layar tetap ada saat pindah layar.
@MainActor
@Observable
final class TerminalSession: Identifiable {
    enum Status: Equatable {
        case connecting
        case connected
        /// Shell selesai (`exit`), dengan kode keluar jika ada.
        case ended(UInt32?)
        /// Koneksi putus / gagal, dengan pesan.
        case failed(String)

        /// Putus bukan karena pengguna keluar → boleh disambung ulang otomatis.
        var isDropped: Bool { if case .failed = self { true } else { false } }
        var isLive: Bool { self == .connecting || self == .connected }
    }

    let id = UUID()
    let host: Host
    private let target: SshTarget
    private let jump: SshTarget?
    private let startup: String?
    var status: Status = .connecting
    var title: String
    /// Prompt sudo terdeteksi dan host punya password tersimpan → tawarkan isi otomatis.
    var sudoOffer = false
    var fontSize = TerminalFont.size

    @ObservationIgnored let view: TerminalView
    @ObservationIgnored private var shell: SshShell?
    @ObservationIgnored private var readTask: Task<Void, Never>?
    @ObservationIgnored private lazy var bridge = Bridge(session: self)
    /// Ekor keluaran (tanpa kode warna) untuk mendeteksi prompt sudo.
    @ObservationIgnored private var tail = ""
    /// Baris yang sedang diketik & perintah terakhir yang dikirim (untuk prompt "Password:" polos).
    @ObservationIgnored private var typing = ""
    @ObservationIgnored private var lastCommand = ""

    init(host: Host, target: SshTarget, jump: SshTarget? = nil, startup: String?) {
        self.host = host
        self.target = target
        self.jump = jump
        self.startup = startup
        self.title = host.title
        view = TerminalView(frame: CGRect(x: 0, y: 0, width: 400, height: 600), font: TerminalFont.make(size: TerminalFont.size))
        TerminalThemes.apply(host.terminalTheme, to: view)
        view.terminalDelegate = bridge
    }

    func connect() {
        readTask?.cancel()
        status = .connecting
        if shell != nil {
            view.feed(text: "\r\n\u{1b}[2m— " + L("menyambung ulang…") + "\u{1b}[0m\r\n")
        }
        let t = view.getTerminal()
        let cols = UInt32(max(t.cols, 20)), rows = UInt32(max(t.rows, 5))
        let env = host.env
        let target = target, jump = jump
        readTask = Task { [weak self] in
            do {
                let sh = try await SshShell.openVia(jump: jump, target: target, cols: cols, rows: rows, env: env)
                guard let self, !Task.isCancelled else { await sh.close(); return }
                self.shell = sh
                self.status = .connected
                if let cmd = self.startup?.trimmingCharacters(in: .whitespacesAndNewlines), !cmd.isEmpty {
                    try? await sh.write(data: Data((cmd + "\n").utf8))
                }
                while let chunk = await sh.read() {
                    let bytes = [UInt8](chunk)
                    self.view.feed(byteArray: ArraySlice(bytes))
                    self.watchOutput(bytes)
                }
                guard !Task.isCancelled else { return }
                if let code = sh.exitStatus() {
                    self.status = .ended(code)
                    self.view.feed(text: "\r\n\u{1b}[2m— " + L("sesi berakhir") + "\u{1b}[0m\r\n")
                } else {
                    self.status = .failed(L("Koneksi terputus"))
                }
            } catch {
                guard let self, !Task.isCancelled else { return }
                let msg = error.djieMessage
                self.status = .failed(msg)
                self.view.feed(text: "\r\n\u{1b}[31m" + msg + "\u{1b}[0m\r\n")
            }
        }
    }

    func disconnect() {
        readTask?.cancel()
        readTask = nil
        let sh = shell
        shell = nil
        Task { await sh?.close() }
    }

    var theme: TerminalThemes.Def { TerminalThemes.def(host.terminalTheme) }

    /// Ubah ukuran font (cubit), disimpan untuk semua sesi.
    func setFontSize(_ size: CGFloat) {
        let s = min(TerminalFont.range.upperBound, max(TerminalFont.range.lowerBound, size.rounded()))
        guard s != fontSize else { return }
        fontSize = s
        TerminalFont.size = s
        view.font = TerminalFont.make(size: s)
    }

    /// Isi password sudo dari host tersimpan (tidak pernah otomatis; hanya saat pengguna mengetuk).
    func fillSudo() {
        guard sudoOffer, let pw = host.password, !pw.isEmpty, let sh = shell else { return }
        sudoOffer = false
        tail = ""
        Task { try? await sh.write(data: Data((pw + "\r").utf8)) }
    }

    private func watchOutput(_ bytes: [UInt8]) {
        let text = String(decoding: bytes, as: UTF8.self)
            .replacingOccurrences(of: #"\x1b\[[0-9;?]*[ -/]*[@-~]|\x1b\][^\x07]*\x07"#, with: "", options: .regularExpression)
        tail = String((tail + text).suffix(300))
        let line = tail.components(separatedBy: CharacterSet(charactersIn: "\r\n")).last ?? ""
        let canFill = host.auth == .password && !(host.password ?? "").isEmpty
        let user = SudoPrompt.user(in: line, lastCommand: lastCommand, hostUser: host.username)
        let offer = canFill && user == host.username
        if offer != sudoOffer { sudoOffer = offer }
    }

    /// Lacak baris yang diketik (perintah terakhir), tanpa menyimpan apa pun ke disk.
    fileprivate func track(_ bytes: [UInt8]) {
        if sudoOffer { sudoOffer = false }
        for b in bytes {
            switch b {
            case 13, 10: lastCommand = typing; typing = ""
            case 127, 8: if !typing.isEmpty { typing.removeLast() }
            case 3, 21: typing = ""
            case 32...126: typing.append(Character(UnicodeScalar(b)))
            default: break
            }
        }
    }

    /// Kirim teks (mis. snippet) seolah diketik.
    func send(_ text: String) {
        send(bytes: Array(text.utf8))
    }

    fileprivate func send(bytes: [UInt8]) {
        guard let sh = shell, status == .connected else { return }
        track(bytes)
        Task { try? await sh.write(data: Data(bytes)) }
    }

    fileprivate func resized(cols: Int, rows: Int) {
        guard let sh = shell else { return }
        Task { await sh.resize(cols: UInt32(cols), rows: UInt32(rows)) }
    }

    /// Delegate SwiftTerm (objek terpisah agar sesi tetap `@Observable` murni).
    private final class Bridge: NSObject, TerminalViewDelegate {
        weak var session: TerminalSession?
        init(session: TerminalSession) { self.session = session }

        func send(source: TerminalView, data: ArraySlice<UInt8>) {
            let bytes = Array(data)
            MainActor.assumeIsolated { session?.send(bytes: bytes) }
        }
        func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
            MainActor.assumeIsolated { session?.resized(cols: newCols, rows: newRows) }
        }
        func setTerminalTitle(source: TerminalView, title: String) {
            MainActor.assumeIsolated { if !title.isEmpty { session?.title = title } }
        }
        func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
        func scrolled(source: TerminalView, position: Double) {}
        func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {
            if let url = URL(string: link) { UIApplication.shared.open(url) }
        }
        func bell(source: TerminalView) {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        func clipboardCopy(source: TerminalView, content: Data) {
            if let s = String(data: content, encoding: .utf8) { UIPasteboard.general.string = s }
        }
        func iTermContent(source: TerminalView, content: ArraySlice<UInt8>) {}
        func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}
    }
}

/// Deteksi prompt password sudo (sama dengan versi macOS).
enum SudoPrompt {
    /// "[sudo] password for deploy:" / "[sudo] kata sandi untuk deploy:"
    private static let named = try! NSRegularExpression(
        pattern: #"^\[sudo\] (?:password|kata sandi|sandi) (?:for|untuk) (\S+?)\s*:\s*$"#, options: [.caseInsensitive])
    /// "Password:" polos — hanya dianggap sudo jika perintah terakhir diawali `sudo`.
    private static let plain = try! NSRegularExpression(pattern: #"^(?:\[sudo\] )?(?:password|kata sandi)\s*:\s*$"#, options: [.caseInsensitive])

    static func user(in line: String, lastCommand: String, hostUser: String?) -> String? {
        let text = line.trimmingCharacters(in: .whitespaces)
        let range = NSRange(text.startIndex..., in: text)
        if let m = named.firstMatch(in: text, range: range), let r = Range(m.range(at: 1), in: text) {
            return String(text[r])
        }
        let cmd = lastCommand.trimmingCharacters(in: .whitespaces)
        if plain.firstMatch(in: text, range: range) != nil, cmd == "sudo" || cmd.hasPrefix("sudo ") {
            return hostUser
        }
        return nil
    }
}
