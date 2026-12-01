import AppKit
import SwiftUI

enum Links {
    static let website = URL(string: "https://masadjie.github.io/djie-shell/")!
    static let github = URL(string: "https://github.com/masadjie/djie-shell")!
    static let issues = URL(string: "https://github.com/masadjie/djie-shell/issues")!
    static let releases = URL(string: "https://github.com/masadjie/djie-shell/releases")!
    static let privacy = URL(string: "https://masadjie.github.io/djie-shell/privacy.html")!
    static let terms = URL(string: "https://masadjie.github.io/djie-shell/terms.html")!
    static let saweria = URL(string: "https://saweria.co/adjiedotapk")!
}

// MARK: - Tentang

struct AboutView: View {
    @State private var appear = false

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return L("Versi {} ({})", v, b)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                VStack(spacing: 14) {
                    DjieLogo(size: 96)
                        .scaleEffect(appear ? 1 : 0.7)
                        .rotationEffect(.degrees(appear ? 0 : -12))
                        .opacity(appear ? 1 : 0)
                    Text("Djie Shell").font(.system(size: 34, weight: .heavy, design: .rounded))
                        .staggerIn(1, base: 0.1)
                    TypewriterText(L("Semua servermu, satu terminal."), delay: 0.4)
                        .font(.system(size: 14, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(height: 20)
                    HStack(spacing: 8) {
                        Badge(text: version.uppercased())
                        Badge(text: L("CORE {}", coreVersion()), color: Theme.accent2)
                        Badge(text: "MIT", color: Theme.accent3)
                    }
                    .staggerIn(2, base: 0.1)
                }
                .padding(.top, 24)

                Text(L("SSH client native untuk macOS — gratis, tanpa iklan, tanpa server. Host, SSH key, dan snippet dienkripsi di perangkatmu dan tersinkron lewat Google Drive milikmu sendiri."))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: 520)
                    .staggerIn(3, base: 0.1)

                HStack(spacing: 10) {
                    LinkButton(title: L("Website"), icon: "globe", url: Links.website)
                    LinkButton(title: L("GitHub"), icon: "chevron.left.forwardslash.chevron.right", url: Links.github)
                    LinkButton(title: L("Catatan rilis"), icon: "sparkles", url: Links.releases)
                    LinkButton(title: L("Laporkan bug"), icon: "ladybug", url: Links.issues)
                }
                .staggerIn(4, base: 0.1)

                UpdateStatus()
                    .staggerIn(5, base: 0.1)

                VStack(alignment: .leading, spacing: 0) {
                    InfoRow(label: L("Dibuat oleh"), value: "Adjie Kurniawan")
                    InfoRow(label: L("Antarmuka"), value: "SwiftUI (native macOS)")
                    InfoRow(label: L("Inti"), value: "djie-core · Rust (vault, sync, keychain)")
                    InfoRow(label: L("Enkripsi"), value: "Argon2id + XChaCha20-Poly1305")
                    InfoRow(label: L("Terminal"), value: "SwiftTerm · OpenSSH")
                    InfoRow(label: L("Sync"), value: L("Google Drive (appDataFolder), zero-knowledge"), last: true)
                }
                .glassCard(padding: 4)
                .frame(maxWidth: 560)
                .staggerIn(5, base: 0.1)

                LanguagePicker()
                    .staggerIn(5, base: 0.1)

                ChangelogView()
                    .staggerIn(6, base: 0.1)

                HStack(spacing: 16) {
                    Link(L("Kebijakan Privasi"), destination: Links.privacy)
                    Link(L("Syarat Layanan"), destination: Links.terms)
                }
                .font(.callout)
                .foregroundStyle(.secondary)

                Text(L("© 2026 Adjie Kurniawan · Lisensi MIT"))
                    .font(.caption).foregroundStyle(.tertiary)
                    .padding(.bottom, 24)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 28)
        }
        .onAppear { withAnimation(.spring(response: 0.6, dampingFraction: 0.65)) { appear = true } }
    }
}

struct InfoRow: View {
    let label: String
    let value: String
    var last = false
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(label).foregroundStyle(.secondary)
                Spacer()
                Text(value).multilineTextAlignment(.trailing)
            }
            .font(.system(size: 13))
            .padding(.horizontal, 14).padding(.vertical, 11)
            if !last { Divider().padding(.horizontal, 14) }
        }
    }
}

struct LinkButton: View {
    let title: String
    let icon: String
    let url: URL
    var body: some View {
        Button { NSWorkspace.shared.open(url) } label: { Label(title, systemImage: icon) }
            .buttonStyle(SecondaryButtonStyle())
    }
}

// MARK: - Donasi

struct DonateView: View {
    @State private var tilt = false
    @State private var copied = false

    var body: some View {
        ScrollView {
            HStack(alignment: .center, spacing: 44) {
                VStack(spacing: 10) {
                    Image("SaweriaQR")
                        .resizable()
                        .interpolation(.none)
                        .aspectRatio(1, contentMode: .fit)
                        .frame(width: 250)
                        .padding(22)
                        .background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .shadow(color: Theme.accent.opacity(0.25), radius: 30, y: 12)
                        .rotation3DEffect(.degrees(tilt ? 2 : -2), axis: (x: 0, y: 1, z: 0))
                        .animation(.easeInOut(duration: 3).repeatForever(), value: tilt)
                        .onTapGesture { NSWorkspace.shared.open(Links.saweria) }
                        .help(L("Buka halaman Saweria"))
                    HStack {
                        Text("Saweria")
                        Spacer()
                        Text("saweria.co/adjiedotapk")
                    }
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(width: 294)
                }
                .staggerIn(0, base: 0.05)

                VStack(alignment: .leading, spacing: 16) {
                    Text(L("DONASI")).font(.system(size: 11, weight: .semibold, design: .monospaced)).tracking(2)
                        .foregroundStyle(Theme.accent)
                    Text(L("Traktir kopi\npembuatnya."))
                        .font(.system(size: 40, weight: .heavy, design: .rounded))
                        .lineSpacing(-4)
                    (Text(L("Djie Shell dibuat oleh ")) + Text("Adjie Kurniawan").bold()
                        + Text(L(" dan dibagikan gratis. Donasi membantu fitur berikutnya lahir lebih cepat.")))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(alignment: .leading, spacing: 10) {
                        Step(n: 1, text: L("Buka halaman Saweria Djie Shell, atau scan QR code dari HP."))
                        Step(n: 2, text: L("Isi nominal seikhlasnya dan pesan (boleh pakai nama samaran)."))
                        Step(n: 3, text: L("Bayar lewat QRIS, GoPay, OVO, DANA, atau LinkAja — selesai, tanpa perlu kirim bukti transfer."))
                    }

                    HStack(spacing: 8) {
                        Button { NSWorkspace.shared.open(Links.saweria) } label: {
                            Label(L("Dukung lewat Saweria"), systemImage: "heart.fill")
                        }
                        .buttonStyle(PrimaryButtonStyle(size: .large))
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(Links.saweria.absoluteString, forType: .string)
                            withAnimation(.djieSnappy) { copied = true }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { withAnimation(.djie) { copied = false } }
                        } label: {
                            Label(copied ? L("Tersalin!") : L("Salin link"), systemImage: copied ? "checkmark" : "link")
                                .contentTransition(.symbolEffect(.replace))
                        }
                        .buttonStyle(SecondaryButtonStyle(size: .large))
                    }
                }
                .frame(maxWidth: 440, alignment: .leading)
                .staggerIn(1, base: 0.1)
            }
            .padding(40)
            .frame(maxWidth: .infinity)
        }
        .onAppear { tilt = true }
    }
}

private struct Step: View {
    let n: Int
    let text: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(n).").font(.system(size: 12, design: .monospaced)).foregroundStyle(Theme.accent)
            Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Status versi di halaman Tentang + tombol cek pembaruan.
struct UpdateStatus: View {
    @Environment(AppModel.self) private var model
    @State private var checking = false

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: model.update == nil ? "checkmark.seal.fill" : "arrow.down.circle.fill")
                .foregroundStyle(model.update == nil ? Theme.accent : .orange)
                .contentTransition(.symbolEffect(.replace))
            Text(model.update.map { L("Versi {} tersedia", $0.version) } ?? L("Kamu memakai versi terbaru ({})", AppVersion.current))
                .font(.callout)
            Button {
                Task {
                    checking = true
                    await model.checkForUpdates(manual: true)
                    checking = false
                }
            } label: {
                if checking { ProgressView().controlSize(.small) } else { Text(L("Periksa")) }
            }
            .buttonStyle(SecondaryButtonStyle())
            if let u = model.update {
                Button(L("Download")) { NSWorkspace.shared.open(u.download ?? u.page) }
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .glassCard(padding: 0)
    }
}
