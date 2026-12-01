import SwiftUI

/// Riwayat semua versi (dari CHANGELOG.md yang ikut di core), terbaru dulu.
struct ChangelogView: View {
    private var releases: [ChangelogRelease] { changelog(english: L10n.shared.english) }
    private let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    @State private var open: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(L("Riwayat versi")).font(.system(size: 18, weight: .bold, design: .rounded))
                Text(L("{} rilis", releases.count)).font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button(open.count == releases.count ? L("Tutup semua") : L("Buka semua")) {
                    withAnimation(.djie) { open = open.count == releases.count ? [] : Set(releases.map(\.version)) }
                }
                .buttonStyle(.plain).font(.callout).foregroundStyle(Theme.accent)
            }
            ForEach(releases, id: \.version) { r in
                ReleaseCard(release: r, isCurrent: r.version == current, open: open.contains(r.version)) {
                    withAnimation(.djie) { if !open.insert(r.version).inserted { open.remove(r.version) } }
                }
            }
        }
        .frame(maxWidth: 640)
        .onAppear {
            if open.isEmpty, let first = releases.first { open = [first.version] }
            #if DEBUG
            // DJIE_DEMO_RENDER_CHANGELOG=file.png : simpan tampilan (semua terbuka) ke gambar untuk dicek
            if let path = ProcessInfo.processInfo.environment["DJIE_DEMO_RENDER_CHANGELOG"] {
                var all = ChangelogView()
                all._open = State(initialValue: Set(releases.map(\.version)))
                let r = ImageRenderer(content: all.padding(24).frame(width: 700).background(Color(hex: "#11151C")).environment(\.colorScheme, .dark))
                r.scale = 1.5
                if let img = r.nsImage, let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
                   let png = rep.representation(using: .png, properties: [:]) { try? png.write(to: URL(fileURLWithPath: path)) }
            }
            #endif
        }
    }
}

private struct ReleaseCard: View {
    let release: ChangelogRelease
    let isCurrent: Bool
    let open: Bool
    let toggle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: toggle) {
                HStack(spacing: 10) {
                    Text("v\(release.version)").font(.system(size: 15, weight: .bold, design: .rounded))
                    if isCurrent { Badge(text: L("VERSI INI"), color: Theme.accent2) }
                    Text(Self.date(release.date)).font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    if !open { Text(L("{} perubahan", release.sections.reduce(0) { $0 + $1.items.count })).font(.caption).foregroundStyle(.tertiary) }
                    Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
                        .rotationEffect(.degrees(open ? 90 : 0))
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if open {
                VStack(alignment: .leading, spacing: 14) {
                    if let s = release.summary { Text(Self.md(s)).foregroundStyle(.secondary) }
                    ForEach(release.sections, id: \.title) { sec in
                        VStack(alignment: .leading, spacing: 8) {
                            Badge(text: sec.title.uppercased(), color: Self.color(sec.title))
                            ForEach(Array(sec.items.enumerated()), id: \.offset) { _, item in
                                VStack(alignment: .leading, spacing: 5) {
                                    bullet(item.text, dot: 5)
                                    ForEach(Array(item.children.enumerated()), id: \.offset) { _, c in
                                        bullet(c, dot: 4).padding(.leading, 16).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
                .font(.system(size: 13))
                .textSelection(.enabled)
                .padding(.horizontal, 16).padding(.bottom, 16)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .glassCard(padding: 0)
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(isCurrent ? Theme.accent.opacity(0.35) : .clear))
    }

    private func bullet(_ text: String, dot: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle().fill(Color.secondary.opacity(0.6)).frame(width: dot, height: dot).alignmentGuide(.firstTextBaseline) { $0[.bottom] + 1 }
            Text(Self.md(text)).fixedSize(horizontal: false, vertical: true)
        }
    }

    static func md(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
    }

    static func color(_ title: String) -> Color {
        switch title.lowercased() {
        case "baru", "new": Theme.accent
        case "diperbaiki", "fixed": Color(hex: "#F2A65A")
        default: Theme.accent3
        }
    }

    /// "2026-12-01" → "1 Des 2026" / "1 Dec 2026"
    static func date(_ iso: String) -> String {
        let p = DateFormatter()
        p.dateFormat = "yyyy-MM-dd"
        p.locale = Locale(identifier: "en_US_POSIX")
        guard let d = p.date(from: iso) else { return iso }
        let f = DateFormatter()
        f.locale = Locale(identifier: L10n.shared.english ? "en_US" : "id_ID")
        f.dateFormat = "d MMM yyyy"
        return f.string(from: d)
    }
}
