import Foundation

/// Kapan vault dikunci lagi. Default: tidak pernah — app langsung terbuka (kunci vault di Keychain iPhone ini).
enum AutoLock: String, CaseIterable, Identifiable {
    case never, idle15, background, launch
    var id: String { rawValue }
    static let storageKey = "vault.autoLock"
    static var current: AutoLock { AutoLock(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .never }

    var title: String {
        switch self {
        case .never: L("Tidak pernah (buka otomatis)")
        case .idle15: L("Setelah 15 menit tidak dipakai")
        case .background: L("Saat app ke latar belakang")
        case .launch: L("Setiap app dibuka")
        }
    }
}
