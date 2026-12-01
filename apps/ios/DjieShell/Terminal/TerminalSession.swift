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

    @ObservationIgnored let view: TerminalView
    @ObservationIgnored private var shell: SshShell?
    @ObservationIgnored private var readTask: Task<Void, Never>?
    @ObservationIgnored private lazy var bridge = Bridge(session: self)

    init(host: Host, target: SshTarget, jump: SshTarget? = nil, startup: String?) {
        self.host = host
        self.target = target
        self.jump = jump
        self.startup = startup
        self.title = host.title
        view = TerminalView(frame: CGRect(x: 0, y: 0, width: 400, height: 600), font: TerminalFont.make(size: 13))
        view.nativeBackgroundColor = Theme.terminalBg
        view.nativeForegroundColor = UIColor(white: 0.9, alpha: 1)
        view.backgroundColor = Theme.terminalBg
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
                    self.view.feed(byteArray: ArraySlice([UInt8](chunk)))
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

    /// Kirim teks (mis. snippet) seolah diketik.
    func send(_ text: String) {
        send(bytes: Array(text.utf8))
    }

    fileprivate func send(bytes: [UInt8]) {
        guard let sh = shell, status == .connected else { return }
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

/// Font terminal: monospace sistem + ikon Nerd Font (prompt Oh My Posh / Starship) sebagai cadangan.
enum TerminalFont {
    private static let registered: Bool = {
        if let url = Bundle.main.url(forResource: "SymbolsNerdFontMono-Regular", withExtension: "ttf") {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
        return true
    }()

    static func make(size: CGFloat) -> UIFont {
        _ = registered
        let base = UIFont.monospacedSystemFont(ofSize: size, weight: .regular)
        let cascade = base.fontDescriptor.addingAttributes([
            .cascadeList: [UIFontDescriptor(name: "SymbolsNerdFontMono-Regular", size: size)],
        ])
        return UIFont(descriptor: cascade, size: size)
    }
}
