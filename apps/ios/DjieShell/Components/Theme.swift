import SwiftUI
import UIKit

extension Color {
    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        let v = UInt64(s, radix: 16) ?? 0x3FD0B4
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }

    /// `#RRGGBB` (untuk disimpan di vault).
    var hexString: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X", Int(round(r * 255)), Int(round(g * 255)), Int(round(b * 255)))
    }
}

enum Theme {
    static let accent = Color(hex: "#3FD0B4")
    static let accent2 = Color(hex: "#5B9CF5")
    static let accent3 = Color(hex: "#9D7CF2")
    static let hostColors = ["#3FD0B4", "#5B9CF5", "#9D7CF2", "#F2A65A", "#F0616D", "#8BD450", "#E879C6", "#94A3B8"]
    static let brandGradient = LinearGradient(colors: [accent, accent2, accent3], startPoint: .topLeading, endPoint: .bottomTrailing)
    /// Latar terminal (sama dengan tema bawaan macOS).
    static let terminalBg = UIColor(red: 0x0B / 255, green: 0x0E / 255, blue: 0x13 / 255, alpha: 1)
}

extension Animation {
    static let djie = Animation.spring(response: 0.42, dampingFraction: 0.86)
}

/// Kotak ikon host berwarna.
struct HostBadge: View {
    let color: String
    var size: CGFloat = 36

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(Color(hex: color).gradient)
            .frame(width: size, height: size)
            .overlay(Image(systemName: "server.rack").font(.system(size: size * 0.42, weight: .semibold)).foregroundStyle(.white))
    }
}

/// Tombol utama penuh lebar dengan gradasi merek.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.black.opacity(0.85))
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Theme.brandGradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(enabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.djie, value: configuration.isPressed)
    }
}
