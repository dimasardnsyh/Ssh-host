import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var language = AppLanguage.choice
    @State private var languageNote = false
    @State private var signingIn = false
    @State private var confirmErase = false
    @State private var autocompleteOn = true

    private var appVersion: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?" }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 16) {
                        DjieLogo(size: 60)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Djie Shell").font(.system(.title3, design: .rounded).bold())
                            Text(L("Versi {} · core {}", appVersion, coreVersion())).font(.caption.monospaced()).foregroundStyle(.secondary)
                            HStack(spacing: 10) {
                                stat("\(model.hosts.count)", "Hosts")
                                stat("\(model.keys.count)", L("Key"))
                                stat("\(model.snippets.count)", L("Snippets"))
                            }
                            .padding(.top, 4)
                        }
                    }
                    .padding(.vertical, 6)
                }

                account

                Section {
                    HStack {
                        row("globe", "#5B9CF5", "Bahasa / Language")
                        Spacer()
                        Menu {
                            Picker("", selection: $language) {
                                ForEach(AppLanguage.allCases) { Text($0.title).tag($0) }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(language.title).lineLimit(1)
                                Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.semibold))
                            }
                            .font(.subheadline)
                            .foregroundStyle(Theme.accent)
                        }
                    }
                    .onChange(of: language) { _, new in
                        AppLanguage.choice = new
                        withAnimation(.djie) { languageNote = new.language != AppLanguage.resolved }
                    }
                } footer: {
                    if languageNote { Text(L("Bahasa diterapkan setelah Djie Shell dibuka ulang")) }
                }

                Section {
                    NavigationLink { SnippetsView(embedded: true) } label: {
                        HStack {
                            row("curlybraces", "#9D7CF2", L("Snippets"))
                            Spacer()
                            Text("\(model.snippets.count)").foregroundStyle(.secondary)
                        }
                    }
                    NavigationLink { KeychainView(embedded: true) } label: {
                        HStack {
                            row("key.horizontal.fill", "#EAB308", L("Keychain"))
                            Spacer()
                            Text("\(model.keys.count)").foregroundStyle(.secondary)
                        }
                    }
                } header: { Text(L("Data")) }

                Section(L("Keamanan")) {
                    NavigationLink { KnownHostsView() } label: { row("touchid", "#9D7CF2", "Known Hosts") }
                    Button { model.lock() } label: { row("lock.fill", "#F0616D", L("Kunci vault")) }
                        .foregroundStyle(.primary)
                    Button(role: .destructive) { confirmErase = true } label: {
                        row("trash.fill", "#E11D48", L("Keluar & hapus dari iPhone ini"))
                    }
                    .confirmationDialog(L("Hapus vault dari iPhone ini?"), isPresented: $confirmErase, titleVisibility: .visible) {
                        Button(L("Keluar & hapus"), role: .destructive) { model.signOutAndErase() }
                    } message: {
                        Text(model.accountEmail == nil
                             ? L("Semua host, key, dan snippet di iPhone ini dihapus dan tidak bisa dipulihkan.")
                             : L("Vault di iPhone ini dihapus. Salinan di Google Drive tetap ada dan bisa dipulihkan dengan login lagi."))
                    }
                }

                Section {
                    Toggle(isOn: Binding(get: { UserDefaults.standard.object(forKey: AutocompleteKeys.enabled) as? Bool ?? true },
                                         set: { UserDefaults.standard.set($0, forKey: AutocompleteKeys.enabled); autocompleteOn = $0 })) {
                        row("text.badge.plus", "#3FD0B4", L("Saran perintah"))
                    }
                    .tint(Theme.accent)
                    Button(role: .destructive) { CommandHistory.clear(); model.flash(L("Riwayat perintah dihapus")) } label: {
                        row("clock.arrow.circlepath", "#94A3B8", L("Hapus riwayat perintah"))
                    }
                } header: { Text(L("Terminal")) } footer: {
                    Text(L("Saran diambil dari riwayat perintah per host (hanya di iPhone ini), snippet, dan perintah umum."))
                }

                Section {
                    NavigationLink { DonateView() } label: { row("heart.fill", "#F0616D", L("Donasi")) }
                    NavigationLink { AboutView() } label: { row("info.circle.fill", "#5B9CF5", L("Tentang")) }
                    Link(destination: Links.issues) { row("ladybug.fill", "#F2A65A", L("Laporkan bug")) }
                } header: { Text(L("Komunitas")) } footer: {
                    Text(L("Versi iOS: Hosts, Dashboard, terminal SSH, SFTP, Tunnel, Info & Kelola Server, Docker, Keychain, Snippets, dan impor host."))
                }
                .foregroundStyle(.primary)
            }
            .scrollContentBackground(.hidden)
            .djiePage()
            .navigationTitle(L("Pengaturan"))
        }
    }

    @ViewBuilder private var account: some View {
        Section {
            if let email = model.accountEmail {
                HStack(spacing: 12) {
                    GoogleMark().frame(width: 30, height: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.profileName ?? email).font(.body.weight(.semibold)).lineLimit(1)
                        if model.profileName != nil { Text(email).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                    }
                }
                HStack {
                    row("arrow.triangle.2.circlepath", "#3FD0B4", L("Sync Google Drive"))
                    Spacer()
                    syncStatus
                }
                if model.sync == .needsLogin {
                    Button { connect() } label: { row("person.crop.circle.badge.exclamationmark", "#F2A65A", L("Masuk lagi dengan Google")) }
                        .foregroundStyle(.primary)
                } else {
                    Button { model.syncNow() } label: { row("arrow.clockwise", "#5B9CF5", L("Sync sekarang")) }
                        .foregroundStyle(.primary)
                        .disabled(model.sync == .syncing)
                }
                Button(role: .destructive) { model.disconnectGoogle() } label: {
                    row("person.crop.circle.badge.minus", "#94A3B8", L("Putuskan akun Google"))
                }
            } else {
                Button { connect() } label: {
                    HStack(spacing: 12) {
                        GoogleMark().frame(width: 30, height: 30)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(signingIn ? L("Menghubungkan…") : L("Masuk dengan Google")).font(.body.weight(.semibold))
                            Text(L("Sync vault ke Google Drive milikmu, terenkripsi.")).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .foregroundStyle(.primary)
                .disabled(signingIn)
            }
        } header: { Text(L("Akun")) }
    }

    @ViewBuilder private var syncStatus: some View {
        switch model.sync {
        case .syncing: ProgressView().controlSize(.small)
        case .synced(let d): Text(d, style: .relative).font(.caption).foregroundStyle(.secondary)
        case .failed(let msg): Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).accessibilityLabel(msg)
        case .needsLogin: Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange)
        default: EmptyView()
        }
    }

    private func connect() {
        signingIn = true
        Task {
            do { _ = try await model.signInGoogle() } catch GoogleAuth.AuthError.cancelled {
            } catch { model.flash(error.djieMessage) }
            signingIn = false
        }
    }

    private func row(_ icon: String, _ color: String, _ title: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(Color(hex: color).gradient, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(title)
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        HStack(spacing: 3) {
            Text(value).font(.caption.bold().monospacedDigit()).foregroundStyle(Theme.accent)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
    }
}
