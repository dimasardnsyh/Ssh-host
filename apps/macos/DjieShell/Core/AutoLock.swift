import AppKit

/// Kapan vault dikunci lagi. Default: tidak pernah — app langsung terbuka (kunci di Keychain Mac).
enum AutoLock: String, CaseIterable, Identifiable {
    case never, idle15, sleep, launch
    var id: String { rawValue }
    static let storageKey = "vault.autoLock"
    static var current: AutoLock { AutoLock(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .never }

    var title: String {
        switch self {
        case .never: L("Tidak pernah (buka otomatis)")
        case .idle15: L("Setelah 15 menit tidak dipakai")
        case .sleep: L("Saat Mac tidur atau layar dikunci")
        case .launch: L("Setiap app dibuka")
        }
    }
}

/// Memantau tidur / layar terkunci / tidak dipakai, lalu memanggil `lock`.
@MainActor final class AutoLocker {
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var monitor: Any?
    private var timer: Timer?
    private var lastActive = Date()

    func start(_ lock: @escaping @MainActor () -> Void) {
        stop()
        switch AutoLock.current {
        case .sleep:
            let ws = NSWorkspace.shared.notificationCenter
            for n in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
                observers.append((ws, ws.addObserver(forName: n, object: nil, queue: .main) { _ in MainActor.assumeIsolated { lock() } }))
            }
            let dn = DistributedNotificationCenter.default()
            observers.append((dn, dn.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { _ in MainActor.assumeIsolated { lock() } }))
        case .idle15:
            lastActive = Date()
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown, .scrollWheel, .mouseMoved]) { [weak self] e in
                self?.lastActive = Date(); return e
            }
            timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, Date().timeIntervalSince(self.lastActive) > 15 * 60 else { return }
                    lock()
                }
            }
        case .never, .launch:
            break
        }
    }

    func stop() {
        for (c, o) in observers { c.removeObserver(o) }
        observers = []
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        timer?.invalidate(); timer = nil
    }
}
