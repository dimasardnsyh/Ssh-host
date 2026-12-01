import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var language = AppLanguage.choice
    @State private var languageNote = false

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

                Section {
                    Picker(selection: $language) {
                        ForEach(AppLanguage.allCases) { Text($0.title).tag($0) }
                    } label: {
                        row("globe", "#5B9CF5", "Bahasa / Language")
                    }
                    .pickerStyle(.menu)
                    .onChange(of: language) { _, new in
                        AppLanguage.choice = new
                        withAnimation(.djie) { languageNote = new.language != AppLanguage.resolved }
                    }
                } footer: {
                    if languageNote { Text(L("Bahasa diterapkan setelah Djie Shell dibuka ulang")) }
                }

                Section(L("Keamanan")) {
                    Button { model.lock() } label: { row("lock.fill", "#F0616D", L("Kunci vault")) }
                        .foregroundStyle(.primary)
                }

                Section {
                    Link(destination: URL(string: "https://masadjie.github.io/djie-shell/")!) { row("safari.fill", "#3FD0B4", L("Website")) }
                    Link(destination: URL(string: "https://github.com/masadjie/djie-shell")!) {
                        row("chevron.left.forwardslash.chevron.right", "#9D7CF2", "GitHub")
                    }
                } header: { Text(L("Tentang")) } footer: {
                    Text(L("Versi iOS awal: Hosts, terminal SSH, Keychain, Snippets, dan impor host. Sync Google Drive, Tim, SFTP, dan fitur lain menyusul."))
                }
                .foregroundStyle(.primary)
            }
            .scrollContentBackground(.hidden)
            .djiePage()
            .navigationTitle(L("Pengaturan"))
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
