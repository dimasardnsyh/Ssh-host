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

    /// Warna yang berganti mengikuti mode terang / gelap.
    static func adaptive(light: UIColor, dark: UIColor) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }
}

private func ui(_ hex: String, _ a: CGFloat = 1) -> UIColor { UIColor(Color(hex: hex)).withAlphaComponent(a) }

/// Gaya tampilan app: Tenang (polos, seperti app native — default) atau Aurora (gradien & cahaya, tema lama).
enum ThemeStyle: String, CaseIterable, Identifiable {
    case calm, aurora
    var id: String { rawValue }
    var title: String { self == .calm ? L("Tenang") : L("Aurora") }
    var subtitle: String { self == .calm ? L("Polos, rapi, seperti app native") : L("Gradien & cahaya, tema lama") }
    static let storageKey = "themeStyle"
}

/// Gaya aktif yang diamati SwiftUI: tampilan yang membaca `Theme.*` ikut digambar ulang saat gaya diganti.
@Observable final class ThemeState {
    static let shared = ThemeState()
    var style: ThemeStyle = ThemeStyle(rawValue: UserDefaults.standard.string(forKey: ThemeStyle.storageKey) ?? "") ?? .calm {
        didSet { UserDefaults.standard.set(style.rawValue, forKey: ThemeStyle.storageKey) }
    }
}

/// Mode terang / gelap app.
enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    static let storageKey = "appearance"
    var title: String {
        switch self {
        case .system: L("Ikuti sistem")
        case .light: L("Terang")
        case .dark: L("Gelap")
        }
    }
    var scheme: ColorScheme? { self == .light ? .light : self == .dark ? .dark : nil }
}

enum Theme {
    static var calm: Bool { ThemeState.shared.style == .calm }

    static let accent = Color(hex: "#3FD0B4")
    static let accent2 = Color(hex: "#5B9CF5")
    static let accent3 = Color(hex: "#9D7CF2")
    static let online = Color(hex: "#4ADE80")

    /// Hitam di mode terang, putih di mode gelap — dipakai dengan opacity untuk garis & lapisan.
    static let ink = Color.adaptive(light: .black, dark: .white)

    private static let auroraBg = Color.adaptive(light: ui("#F4F6F9"), dark: ui("#07090E"))
    private static let calmBg = Color.adaptive(light: ui("#F5F5F7"), dark: ui("#161618"))
    private static let auroraPanel = Color.adaptive(light: ui("#FBFCFD"), dark: ui("#0F131A"))
    private static let calmPanel = Color.adaptive(light: .white, dark: ui("#1C1C1F"))
    private static let auroraCard = Color.adaptive(light: .white, dark: UIColor.white.withAlphaComponent(0.05))
    private static let calmCard = Color.adaptive(light: .white, dark: ui("#1E1F22"))

    static var bg: Color { calm ? calmBg : auroraBg }
    static var panel: Color { calm ? calmPanel : auroraPanel }
    static var card: Color { calm ? calmCard : auroraCard }
    static let cardStroke = Color.adaptive(light: UIColor.black.withAlphaComponent(0.07), dark: UIColor.white.withAlphaComponent(0.09))
    static let field = Color.adaptive(light: UIColor.black.withAlphaComponent(0.045), dark: UIColor.white.withAlphaComponent(0.06))

    static let hostColors = ["#3FD0B4", "#5B9CF5", "#9D7CF2", "#F2A65A", "#F0616D", "#8BD450", "#E879C6", "#94A3B8"]
    private static let auroraGradient = LinearGradient(colors: [accent, accent2, accent3], startPoint: .topLeading, endPoint: .bottomTrailing)
    private static let calmGradient = LinearGradient(colors: [accent, accent], startPoint: .top, endPoint: .bottom)
    /// Gradien merek (Aurora) atau satu warna aksen rata (Tenang).
    static var brandGradient: LinearGradient { calm ? calmGradient : auroraGradient }
    /// Latar terminal (sama dengan tema bawaan macOS).
    static let terminalBg = UIColor(red: 0x0B / 255, green: 0x0E / 255, blue: 0x13 / 255, alpha: 1)
}

extension Animation {
    static let djie = Animation.spring(response: 0.42, dampingFraction: 0.86)
    static let djieSnappy = Animation.spring(response: 0.26, dampingFraction: 0.8)
}

// MARK: - Kartu & latar

struct GlassCard: ViewModifier {
    var padding: CGFloat = 16
    var radius: CGFloat = 20
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(Theme.calm ? AnyShapeStyle(Theme.card) : AnyShapeStyle(.ultraThinMaterial), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .background(Theme.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.cardStroke))
    }
}

extension View {
    func glassCard(padding: CGFloat = 16, radius: CGFloat = 20) -> some View { modifier(GlassCard(padding: padding, radius: radius)) }

    /// Latar halaman: warna dasar (+ cahaya merek samar di atas pada gaya Aurora).
    func djiePage() -> some View {
        background {
            ZStack(alignment: .top) {
                Theme.bg
                if !Theme.calm {
                    RadialGradient(colors: [Theme.accent.opacity(0.16), Theme.accent2.opacity(0.06), .clear],
                                   center: UnitPoint(x: 0.15, y: 0), startRadius: 0, endRadius: 420)
                        .frame(height: 420)
                }
            }
            .ignoresSafeArea()
        }
    }
}

/// Kolom isian dengan ikon di kiri.
struct DjieField<Field: View>: View {
    let icon: String
    var error = false
    @ViewBuilder let field: Field
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(focused ? AnyShapeStyle(Theme.brandGradient) : AnyShapeStyle(.secondary))
                .frame(width: 20)
            field.focused($focused).font(.body)
        }
        .padding(.horizontal, 14)
        .frame(height: 52)
        .background(Theme.field, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(error ? AnyShapeStyle(Color.red.opacity(0.7)) : focused ? AnyShapeStyle(Theme.brandGradient) : AnyShapeStyle(Theme.cardStroke),
                              lineWidth: focused || error ? 1.5 : 1)
        )
        .animation(.djieSnappy, value: focused)
    }
}

/// Kolom password dengan ikon di kiri dan tombol mata untuk menampilkan / menyembunyikan isinya.
struct PasswordField: View {
    let title: String
    @Binding var text: String
    var icon = "lock"
    var error = false
    var contentType: UITextContentType = .password
    var onSubmit: () -> Void = {}

    @State private var revealed = false
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(focused ? AnyShapeStyle(Theme.brandGradient) : AnyShapeStyle(.secondary))
                .frame(width: 20)
            ZStack {
                // Dua kolom ditumpuk agar fokus & keyboard tidak hilang saat beralih
                TextField(title, text: $text)
                    .opacity(revealed ? 1 : 0)
                    .allowsHitTesting(revealed)
                SecureField(title, text: $text)
                    .opacity(revealed ? 0 : 1)
                    .allowsHitTesting(!revealed)
            }
            .textContentType(contentType)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .focused($focused)
            .onSubmit(onSubmit)
            .font(.body)
            Button {
                revealed.toggle()
                UISelectionFeedbackGenerator().selectionChanged()
            } label: {
                Image(systemName: revealed ? "eye.slash.fill" : "eye.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(revealed ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.secondary))
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(revealed ? L("Sembunyikan password") : L("Tampilkan password"))
        }
        .padding(.leading, 14).padding(.trailing, 8)
        .frame(height: 52)
        .background(Theme.field, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(error ? AnyShapeStyle(Color.red.opacity(0.7)) : focused ? AnyShapeStyle(Theme.brandGradient) : AnyShapeStyle(Theme.cardStroke),
                              lineWidth: focused || error ? 1.5 : 1)
        )
        .animation(.djieSnappy, value: focused)
    }
}

/// Password di dalam Form (editor host, passphrase key): baris biasa + tombol mata.
struct FormPasswordField: View {
    let title: String
    @Binding var text: String
    @State private var revealed = false

    var body: some View {
        HStack {
            ZStack {
                TextField(title, text: $text).opacity(revealed ? 1 : 0).allowsHitTesting(revealed)
                SecureField(title, text: $text).opacity(revealed ? 0 : 1).allowsHitTesting(!revealed)
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            Button { revealed.toggle() } label: {
                Image(systemName: revealed ? "eye.slash.fill" : "eye.fill")
                    .foregroundStyle(revealed ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(.secondary))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(revealed ? L("Sembunyikan password") : L("Tampilkan password"))
        }
    }
}

// MARK: - Tombol

/// Tombol utama: gradien merek dengan glow; abu-abu netral saat nonaktif.
struct PrimaryButtonStyle: ButtonStyle {
    var height: CGFloat = 54

    func makeBody(configuration: Configuration) -> some View {
        Styled(configuration: configuration, height: height)
    }

    private struct Styled: View {
        let configuration: Configuration
        let height: CGFloat
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            configuration.label
                .font(.system(.headline, design: .rounded))
                .foregroundStyle(enabled ? Color.black.opacity(0.85) : Color.secondary)
                .frame(maxWidth: .infinity, minHeight: height)
                .background {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(enabled ? AnyShapeStyle(Theme.brandGradient) : AnyShapeStyle(Theme.field))
                }
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(enabled && !Theme.calm ? AnyShapeStyle(.white.opacity(0.25)) : AnyShapeStyle(enabled ? .clear : Theme.cardStroke)))
                .shadow(color: Theme.accent.opacity(enabled && !Theme.calm ? 0.35 : 0), radius: 16, y: 6)
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .animation(.djieSnappy, value: configuration.isPressed)
                .animation(.djie, value: enabled)
        }
    }
}

/// Tombol kedua: lapisan netral.
struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.subheadline, design: .rounded).weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(Theme.ink.opacity(configuration.isPressed ? 0.12 : 0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.cardStroke))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.djieSnappy, value: configuration.isPressed)
    }
}

/// Tombol ikon bulat kecil (toolbar halaman).
struct CircleIconButton: View {
    let symbol: String
    var prominent = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(prominent ? Color.black.opacity(0.85) : Color.primary)
                .frame(width: 40, height: 40)
                .background {
                    if prominent { Circle().fill(Theme.brandGradient) } else { Circle().fill(Theme.ink.opacity(0.08)) }
                }
                .shadow(color: prominent && !Theme.calm ? Theme.accent.opacity(0.35) : .clear, radius: 10, y: 3)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Komponen kecil

/// Kotak ikon host. Tenang: rona warna host 16% + huruf/ikon berwarna host, tanpa bayangan.
/// Aurora: squircle bergradien dengan huruf putih dan cahaya.
struct HostBadge: View {
    let color: String
    var title: String = ""
    var size: CGFloat = 44

    var body: some View {
        let c = Color(hex: color)
        let calm = Theme.calm
        RoundedRectangle(cornerRadius: size * (calm ? 0.26 : 0.3), style: .continuous)
            .fill(calm ? AnyShapeStyle(c.opacity(0.16)) : AnyShapeStyle(LinearGradient(colors: [c, c.opacity(0.65)], startPoint: .topLeading, endPoint: .bottomTrailing)))
            .frame(width: size, height: size)
            .overlay {
                if let ch = title.trimmingCharacters(in: .whitespaces).first {
                    Text(String(ch).uppercased()).font(.system(size: size * 0.42, weight: .bold, design: .rounded))
                        .foregroundStyle(calm ? c : .white)
                } else {
                    Image(systemName: "server.rack").font(.system(size: size * 0.4, weight: .semibold)).foregroundStyle(calm ? c : .white)
                }
            }
            .overlay(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).strokeBorder(.white.opacity(calm ? 0 : 0.18)))
            .shadow(color: c.opacity(calm ? 0 : 0.35), radius: 8, y: 3)
    }
}

/// Label kecil kapital untuk judul grup.
struct SectionCaps: View {
    let title: String
    var count: Int?

    var body: some View {
        HStack(spacing: 8) {
            Text(title.uppercased()).font(.system(size: 12, weight: .bold, design: .rounded)).tracking(1.2).foregroundStyle(.secondary)
            if let count {
                Text("\(count)").font(.system(size: 11, weight: .bold, design: .rounded))
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(Theme.ink.opacity(0.08), in: Capsule())
                    .foregroundStyle(.secondary)
            }
            Rectangle().fill(Theme.cardStroke).frame(height: 1)
        }
    }
}

/// Judul halaman besar dengan subjudul dan tombol di kanan.
struct PageHeader<Trailing: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 32, weight: .bold, design: .rounded))
                if let subtitle {
                    Text(subtitle).font(.subheadline).foregroundStyle(.secondary).contentTransition(.numericText())
                }
            }
            Spacer()
            trailing
        }
    }
}

/// Keadaan kosong dengan ikon bercahaya.
struct EmptyState<Actions: View>: View {
    let symbol: String
    let title: String
    let text: String
    @ViewBuilder var actions: Actions
    @State private var pulse = false

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                ForEach(0..<3) { i in
                    Circle().stroke(Theme.accent.opacity(0.3), lineWidth: 1)
                        .frame(width: 76, height: 76)
                        .scaleEffect(pulse ? 2 : 1)
                        .opacity(pulse ? 0 : 0.8)
                        .animation(.easeOut(duration: 2.6).repeatForever(autoreverses: false).delay(Double(i) * 0.85), value: pulse)
                }
                Image(systemName: symbol)
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(Theme.brandGradient)
                    .frame(width: 76, height: 76)
                    .background(Theme.card, in: Circle())
                    .overlay(Circle().strokeBorder(Theme.cardStroke))
            }
            .frame(height: 150)
            Text(title).font(.system(.title3, design: .rounded).bold())
            Text(text).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            VStack(spacing: 10) { actions }.padding(.top, 8)
        }
        .padding(.horizontal, 28)
        .frame(maxWidth: 420)
        .onAppear { pulse = true }
    }
}

/// Bergoyang saat `trigger` bertambah (password salah).
struct Shake: GeometryEffect {
    var animatableData: CGFloat
    init(trigger: Int) { animatableData = CGFloat(trigger) }

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 10 * sin(animatableData * .pi * 6), y: 0))
    }
}

struct StrengthBar: View {
    let level: Int
    private let labels = [L("Terlalu pendek"), L("Lemah"), L("Cukup"), L("Kuat"), L("Sangat kuat")]
    private var color: Color { [Color.red, .orange, .yellow, Theme.accent, Theme.accent][level] }

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(0..<4) { i in
                    Capsule().fill(i < level ? color : Theme.ink.opacity(0.1)).frame(height: 4)
                }
            }
            Text(labels[level]).font(.caption2.weight(.medium)).foregroundStyle(.secondary).frame(width: 84, alignment: .trailing)
        }
        .animation(.djie, value: level)
    }
}

/// NavigationStack sendiri jika halaman berdiri sebagai tab; tanpa stack jika dibuka dari halaman lain.
struct StackIfNeeded<Content: View>: View {
    let embedded: Bool
    @ViewBuilder var content: Content

    var body: some View {
        if embedded { content } else { NavigationStack { content } }
    }
}
