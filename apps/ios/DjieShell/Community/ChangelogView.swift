import SwiftUI

/// Riwayat semua versi (dari CHANGELOG.md yang ikut di core), terbaru dulu.
struct ChangelogView: View {
    private var releases: [ChangelogRelease] { changelog(english: L10n.shared.english) }
    /// Versi iOS memakai core yang sama dengan desktop → tandai rilis core yang terpasang.
    private let current = coreVersion()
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
            // DJIE_DEMO_RENDER_CHANGELOG=1 : simpan tampilan (rilis terbaru terbuka) ke tmp/changelog.png untuk dicek
            if ProcessInfo.processInfo.environment["DJIE_DEMO_RENDER_CHANGELOG"] == "1" {
                var view = ChangelogView()
                view._open = State(initialValue: Set(releases.prefix(1).map(\.version)))
                let r = ImageRenderer(content: view.padding(16).frame(width: 402).background(Color(hex: "#07090E")).environment(\.colorScheme, .dark))
                r.scale = 3
                if let png = r.uiImage?.pngData() {
                    try? png.write(to: FileManager.default.temporaryDirectory.appendingPathComponent("changelog.png"))
                }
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
                    if isCurrent { ChangelogBadge(text: L("VERSI INI"), color: Theme.accent2) }
                    Text(Self.date(release.date)).font(.footnote).foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    if !open { Text(L("{} perubahan", release.sections.reduce(0) { $0 + $1.items.count })).font(.caption).foregroundStyle(.tertiary).lineLimit(1) }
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
                            ChangelogBadge(text: sec.title.uppercased(), color: Self.color(sec.title))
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
                .font(.system(size: 14))
                .textSelection(.enabled)
                .padding(.horizontal, 16).padding(.bottom, 16)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .glassCard(padding: 0, radius: 18)
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(isCurrent ? Theme.accent.opacity(0.4) : .clear))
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

private struct ChangelogBadge: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text).font(.system(size: 10, weight: .bold, design: .rounded)).tracking(0.6)
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(color.opacity(0.16), in: Capsule())
            .foregroundStyle(color)
    }
}
