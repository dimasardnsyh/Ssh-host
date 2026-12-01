import SwiftUI

enum Links {
    static let website = URL(string: "https://masadjie.github.io/djie-shell/")!
    static let github = URL(string: "https://github.com/masadjie/djie-shell")!
    static let issues = URL(string: "https://github.com/masadjie/djie-shell/issues")!
    static let releases = URL(string: "https://github.com/masadjie/djie-shell/releases")!
    static let privacy = URL(string: "https://masadjie.github.io/djie-shell/privacy.html")!
    static let terms = URL(string: "https://masadjie.github.io/djie-shell/terms.html")!
    static let donateWhatsApp = "6281269494591"
    static let donateNumberDisplay = "0812-6949-4591"
}

// MARK: - Tentang

struct AboutView: View {
    @Environment(\.openURL) private var openURL
    @State private var appear = false

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return L("Versi {} ({})", v, b)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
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
                    HStack(spacing: 6) {
                        badge(version.uppercased(), Theme.accent)
                        badge(L("CORE {}", coreVersion()), Theme.accent2)
                        badge("MIT", Theme.accent3)
                    }
                    .staggerIn(2, base: 0.1)
                }
                .padding(.top, 12)

                Text(L("SSH client native untuk iPhone & iPad — gratis, tanpa iklan, tanpa server. Host, SSH key, dan snippet dienkripsi di perangkatmu dan tersinkron lewat Google Drive milikmu sendiri."))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .staggerIn(3, base: 0.1)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    link(L("Website"), "globe", Links.website)
                    link(L("GitHub"), "chevron.left.forwardslash.chevron.right", Links.github)
                    link(L("Catatan rilis"), "sparkles", Links.releases)
                    link(L("Laporkan bug"), "ladybug", Links.issues)
                }
                .staggerIn(4, base: 0.1)

                VStack(spacing: 0) {
                    row(L("Dibuat oleh"), "Adjie Kurniawan")
                    row(L("Antarmuka"), "SwiftUI (native iOS)")
                    row(L("Inti"), "djie-core · Rust")
                    row(L("Enkripsi"), "Argon2id + XChaCha20-Poly1305")
                    row(L("Terminal"), "SwiftTerm · russh")
                    row(L("Sync"), L("Google Drive (appDataFolder), zero-knowledge"), last: true)
                }
                .glassCard(padding: 4, radius: 18)
                .staggerIn(5, base: 0.1)

                HStack(spacing: 16) {
                    Link(L("Kebijakan Privasi"), destination: Links.privacy)
                    Link(L("Syarat Layanan"), destination: Links.terms)
                }
                .font(.footnote)
                .foregroundStyle(.secondary)

                Text(L("© 2026 Adjie Kurniawan · Lisensi MIT"))
                    .font(.caption).foregroundStyle(.tertiary)
                    .padding(.bottom, 24)
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .djiePage()
        .navigationTitle(L("Tentang"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { withAnimation(.spring(response: 0.6, dampingFraction: 0.65)) { appear = true } }
    }

    private func badge(_ t: String, _ c: Color) -> some View {
        Text(t).font(.system(size: 10, weight: .bold, design: .monospaced))
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(c.opacity(0.15), in: Capsule())
            .foregroundStyle(c)
    }

    private func link(_ title: String, _ icon: String, _ url: URL) -> some View {
        Button { openURL(url) } label: { Label(title, systemImage: icon) }
            .buttonStyle(SecondaryButtonStyle())
    }

    private func row(_ label: String, _ value: String, last: Bool = false) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                Text(label).foregroundStyle(.secondary)
                Spacer()
                Text(value).multilineTextAlignment(.trailing)
            }
            .font(.footnote)
            .padding(.horizontal, 14).padding(.vertical, 11)
            if !last { Divider().padding(.horizontal, 14) }
        }
    }
}

// MARK: - Donasi

struct DonateView: View {
    @Environment(\.openURL) private var openURL
    @State private var tilt = false
    @State private var copied = false

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(L("DONASI")).font(.system(size: 11, weight: .semibold, design: .monospaced)).tracking(2)
                        .foregroundStyle(Theme.accent)
                    Text(L("Traktir kopi\npembuatnya."))
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                    (Text(L("Djie Shell dibuat oleh ")) + Text("Adjie Kurniawan").bold()
                        + Text(L(" dan dibagikan gratis. Donasi membantu fitur berikutnya lahir lebih cepat.")))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .staggerIn(0, base: 0.05)

                VStack(spacing: 8) {
                    Image("QRIS")
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(874.0 / 1240.0, contentMode: .fit)
                        .frame(maxWidth: 280)
                        .padding(12)
                        .background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .shadow(color: Theme.accent.opacity(0.25), radius: 30, y: 12)
                        .rotation3DEffect(.degrees(tilt ? 3 : -3), axis: (x: 0, y: 1, z: 0))
                        .animation(.easeInOut(duration: 3).repeatForever(), value: tilt)
                    HStack {
                        Text(L("Ruang Kiitaa"))
                        Spacer()
                        Text(L("NMID ID1026525837765"))
                    }
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: 304)
                }
                .staggerIn(1, base: 0.1)

                VStack(alignment: .leading, spacing: 10) {
                    step(1, L("Simpan atau screenshot kode QRIS, lalu buka aplikasi bank atau e-wallet berlogo QRIS: GoPay, OVO, DANA, ShopeePay, atau m-banking."))
                    step(2, L("Scan kode QRIS dan isi nominal seikhlasnya."))
                    step(3, L("Kirim bukti transfer ke nomor di bawah."))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .staggerIn(2, base: 0.1)

                VStack(alignment: .leading, spacing: 12) {
                    Text(L("KONFIRMASI DONASI")).font(.system(size: 10, weight: .semibold, design: .monospaced)).tracking(1.5)
                        .foregroundStyle(.secondary)
                    Text(Links.donateNumberDisplay).font(.system(size: 28, weight: .heavy, design: .rounded))
                        .textSelection(.enabled)
                    HStack(spacing: 8) {
                        Button { openURL(URL(string: "https://wa.me/\(Links.donateWhatsApp)")!) } label: {
                            Label(L("Chat WhatsApp"), systemImage: "message.fill")
                        }
                        .buttonStyle(PrimaryButtonStyle(height: 48))
                        Button {
                            UIPasteboard.general.string = Links.donateNumberDisplay.replacingOccurrences(of: "-", with: "")
                            withAnimation(.djieSnappy) { copied = true }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { withAnimation(.djie) { copied = false } }
                        } label: {
                            Label(copied ? L("Tersalin!") : L("Salin nomor"), systemImage: copied ? "checkmark" : "doc.on.doc")
                                .contentTransition(.symbolEffect(.replace))
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCard(padding: 16, radius: 20)
                .staggerIn(3, base: 0.1)
            }
            .padding(.horizontal, 20).padding(.bottom, 30)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .djiePage()
        .navigationTitle(L("Donasi"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { tilt = true }
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(n).").font(.system(size: 12, design: .monospaced)).foregroundStyle(Theme.accent)
            Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}
