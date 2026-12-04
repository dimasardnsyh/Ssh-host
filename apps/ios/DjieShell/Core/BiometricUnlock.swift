import Foundation
import LocalAuthentication
import Security

/// Buka vault dengan Face ID / Touch ID.
///
/// Kunci vault disimpan di Keychain iOS (hanya perangkat ini) dan dibaca setelah verifikasi LocalAuthentication.
enum BiometricUnlock {
    private static let service = "com.djieshell.ios.vault"
    private static let account = "vault-key"

    static var isAvailable: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) && hasStoredKey
    }

    static var hasStoredKey: Bool {
        var q = baseQuery
        q[kSecReturnData as String] = false
        return SecItemCopyMatching(q as CFDictionary, nil) == errSecSuccess
    }

    static func store(key: Data) {
        SecItemDelete(baseQuery as CFDictionary)
        var q = baseQuery
        q[kSecValueData as String] = key
        q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }

    static func forget() { SecItemDelete(baseQuery as CFDictionary) }

    static func retrieve() async throws -> Data {
        let ctx = LAContext()
        ctx.localizedFallbackTitle = L("Pakai master password")
        try await ctx.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics,
                                     localizedReason: L("membuka vault Djie Shell"))
        var q = baseQuery
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else {
            throw NSError(domain: "Djie", code: 1, userInfo: [NSLocalizedDescriptionKey: L("Kunci Face ID tidak ditemukan")])
        }
        return data
    }

    /// Kunci vault tanpa Face ID (untuk buka otomatis saat app dibuka). Item Keychain hanya terbaca saat
    /// iPhone tidak terkunci dan tidak ikut backup / pindah perangkat (`WhenUnlockedThisDeviceOnly`).
    static func retrieveSilently() -> Data? {
        var q = baseQuery
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess else { return nil }
        return out as? Data
    }

    private static var baseQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }
}
