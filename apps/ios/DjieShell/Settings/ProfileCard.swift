import SwiftUI
import UIKit

/// Kartu akun di atas Pengaturan: profil Google, status sync, isi vault, dan perangkat ini.
struct ProfileCard: View {
    @Environment(AppModel.self) private var model
    @Binding var signingIn: Bool
    let signIn: () -> Void
    @State private var confirmDisconnect = false
    @State private var glow = false

    var body: some View {
        if let email = model.accountEmail { signedIn(email) } else { signedOut }
    }

    // MARK: Sudah login

    private func signedIn(_ email: String) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                avatar(email)
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.profileName ?? email.components(separatedBy: "@").first ?? email)
                        .font(.system(.title3, design: .rounded).bold()).lineLimit(1)
                    Text(email).font(.footnote).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    HStack(spacing: 5) {
                        GoogleMark().frame(width: 12, height: 12)
                        Text(L("Google Drive · terenkripsi")).font(.caption2.weight(.semibold))
                    }
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Theme.ink.opacity(0.07), in: Capsule())
                }
                Spacer(minLength: 0)
            }

            syncPanel

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                stat("\(model.hosts.count)", "Hosts", "server.rack", "#3FD0B4")
                stat("\(groups)", L("Grup"), "folder.fill", "#5B9CF5")
                stat("\(model.keys.count)", L("Key"), "key.horizontal.fill", "#EAB308")
                stat("\(model.snippets.count)", "Snippets", "curlybraces", "#9D7CF2")
                stat("\(model.databases.count)", "Database", "cylinder.split.1x2.fill", "#F0616D")
                stat("\(model.forwards.count)", L("Tunnel"), "point.3.connected.trianglepath.dotted", "#F2A65A")
            }

            VStack(spacing: 0) {
                info("iphone", L("Perangkat ini"), "\(UIDevice.current.model) · iOS \(UIDevice.current.systemVersion)")
                Divider().padding(.leading, 36)
                info("faceid", "Face ID", BiometricUnlock.hasStoredKey ? L("Aktif") : L("Belum aktif"))
                Divider().padding(.leading, 36)
                info("apple.terminal", L("Sesi terbuka"), "\(model.sessions.count)")
            }
            .padding(.horizontal, 12)
            .background(Theme.ink.opacity(0.04), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            Button(role: .destructive) { confirmDisconnect = true } label: {
                Label(L("Putuskan akun Google"), systemImage: "person.crop.circle.badge.minus").font(.footnote.weight(.semibold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .confirmationDialog(L("Putuskan akun Google?"), isPresented: $confirmDisconnect, titleVisibility: .visible) {
                Button(L("Putuskan"), role: .destructive) { model.disconnectGoogle() }
            } message: {
                Text(L("Vault tetap di iPhone ini, tapi tidak lagi tersinkron. Salinan di Google Drive tidak dihapus."))
            }
        }
        .padding(18)
        .background {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 24, style: .continuous).fill(.ultraThinMaterial)
                RadialGradient(colors: [Theme.accent.opacity(Theme.calm ? 0 : (glow ? 0.28 : 0.16)), .clear], center: .topLeading, startRadius: 0, endRadius: 260)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                RadialGradient(colors: [Theme.accent3.opacity(Theme.calm ? 0 : 0.18), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 260)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Theme.brandGradient.opacity(0.6), lineWidth: 1))
        .onAppear { withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) { glow = true } }
    }

    /// "2 menit lalu" / "2 minutes ago" sesuai bahasa app (bukan bahasa iPhone).
    static func relative(_ d: Date) -> String {
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: AppLanguage.resolved == "en" ? "en_US" : "id_ID")
        f.unitsStyle = .full
        return Date().timeIntervalSince(d) < 10 ? L("baru saja") : f.localizedString(for: d, relativeTo: Date())
    }

    private var groups: Int { Set(model.hosts.compactMap { $0.group }.filter { !$0.isEmpty }).count }

    private func avatar(_ email: String) -> some View {
        let initials = (model.profileName ?? email).split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
        return ZStack {
            Circle().fill(Theme.brandGradient).frame(width: 72, height: 72)
            Group {
                if let url = model.profilePicture {
                    AsyncImage(url: url) { phase in
                        if let img = phase.image { img.resizable().scaledToFill() } else { fallback(initials) }
                    }
                } else {
                    fallback(initials)
                }
            }
            .frame(width: 64, height: 64)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(Theme.bg, lineWidth: 2))
        }
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: syncIcon).font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(syncColor, in: Circle())
                .overlay(Circle().strokeBorder(Theme.bg, lineWidth: 2))
        }
    }

    private func fallback(_ initials: String) -> some View {
        ZStack {
            Color(hex: "#151C2B")
            Text(initials.isEmpty ? "?" : initials).font(.system(size: 24, weight: .bold, design: .rounded)).foregroundStyle(Theme.brandGradient)
        }
    }

    private var syncPanel: some View {
        HStack(spacing: 10) {
            Image(systemName: syncIcon)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(syncColor)
                .symbolEffect(.rotate, isActive: model.sync == .syncing)
                .frame(width: 32, height: 32)
                .background(syncColor.opacity(0.15), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(syncTitle).font(.subheadline.weight(.semibold))
                syncDetail.font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 0)
            if model.sync == .needsLogin {
                Button(L("Masuk")) { signIn() }.font(.footnote.bold()).buttonStyle(.borderedProminent).tint(.orange)
            } else {
                Button { model.syncNow() } label: {
                    Image(systemName: "arrow.clockwise").font(.system(size: 14, weight: .bold))
                        .frame(width: 34, height: 34).background(Theme.ink.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(model.sync == .syncing)
                .accessibilityLabel(L("Sync sekarang"))
            }
        }
        .padding(12)
        .background(Theme.ink.opacity(0.04), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var syncIcon: String {
        switch model.sync {
        case .syncing: "arrow.triangle.2.circlepath"
        case .synced: "checkmark"
        case .needsLogin: "person.fill.questionmark"
        case .failed: "exclamationmark"
        default: "icloud"
        }
    }

    private var syncColor: Color {
        switch model.sync {
        case .synced: Theme.online
        case .syncing: Theme.accent2
        case .needsLogin, .failed: .orange
        default: .gray
        }
    }

    private var syncTitle: String {
        switch model.sync {
        case .syncing: L("Menyinkron…")
        case .synced: L("Tersinkron")
        case .needsLogin: L("Perlu login ulang")
        case .failed: L("Sync gagal")
        default: L("Siap sync")
        }
    }

    @ViewBuilder private var syncDetail: some View {
        switch model.sync {
        case .synced(let d): Text(L("Terakhir {}", Self.relative(d)))
        case .failed(let m): Text(m)
        case .needsLogin: Text(L("Sesi Google berakhir. Masuk lagi untuk melanjutkan sync."))
        default: Text(L("Perubahan dikirim otomatis ke Google Drive milikmu."))
        }
    }

    private func stat(_ value: String, _ label: String, _ icon: String, _ color: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color(hex: color))
            Text(value).font(.system(.title3, design: .rounded).bold().monospacedDigit()).contentTransition(.numericText())
            Text(label).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Theme.ink.opacity(0.04), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func info(_ icon: String, _ title: String, _ value: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 13)).foregroundStyle(Theme.accent).frame(width: 24)
            Text(title).font(.footnote)
            Spacer()
            Text(value).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
        }
        .padding(.vertical, 10)
    }

    // MARK: Belum login

    private var signedOut: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "person.crop.circle.badge.plus")
                    .font(.system(size: 28)).foregroundStyle(Theme.brandGradient)
                    .frame(width: 56, height: 56).background(Theme.ink.opacity(0.06), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(L("Mode lokal")).font(.system(.title3, design: .rounded).bold())
                    Text(L("Vault hanya ada di iPhone ini.")).font(.footnote).foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                benefit("arrow.triangle.2.circlepath", L("Sync otomatis dengan Djie Shell di Mac & Windows"))
                benefit("lock.shield.fill", L("Terenkripsi sebelum dikirim — Google tidak bisa membacanya"))
                benefit("iphone.and.arrow.forward", L("Pulihkan semua host saat ganti HP"))
            }
            Button(action: signIn) {
                HStack(spacing: 10) {
                    if signingIn { ProgressView().tint(.black) } else { GoogleMark().frame(width: 18, height: 18) }
                    Text(signingIn ? L("Menghubungkan…") : L("Masuk dengan Google"))
                }
            }
            .buttonStyle(PrimaryButtonStyle(height: 48))
            .disabled(signingIn)
        }
        .padding(18)
        .glassCard(padding: 0, radius: 24)
    }

    private func benefit(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.accent).frame(width: 20)
            Text(text).font(.footnote).foregroundStyle(.secondary)
        }
    }
}
