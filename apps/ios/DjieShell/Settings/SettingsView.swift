import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var language = AppLanguage.choice
    @State private var languageNote = false

    private var version: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        return "\(v) · core \(coreVersion())"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Bahasa / Language", selection: $language) {
                        ForEach(AppLanguage.allCases) { Text($0.title).tag($0) }
                    }
                    .onChange(of: language) { _, new in
                        AppLanguage.choice = new
                        languageNote = new.language != AppLanguage.resolved
                    }
                } footer: {
                    if languageNote { Text(L("Bahasa diterapkan setelah Djie Shell dibuka ulang")) }
                }

                Section(L("Keamanan")) {
                    Button(role: .destructive) { model.lock() } label: {
                        Label(L("Kunci vault"), systemImage: "lock")
                    }
                }

                Section {
                    LabeledContent(L("Versi"), value: version)
                    Link(destination: URL(string: "https://masadjie.github.io/djie-shell/")!) {
                        Label(L("Website"), systemImage: "globe")
                    }
                    Link(destination: URL(string: "https://github.com/masadjie/djie-shell")!) {
                        Label("GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
                    }
                } header: { Text(L("Tentang")) } footer: {
                    Text(L("Versi iOS awal: Hosts, terminal SSH, Keychain, Snippets, dan impor host. Sync Google Drive, Tim, SFTP, dan fitur lain menyusul."))
                }
            }
            .navigationTitle(L("Pengaturan"))
        }
    }
}
