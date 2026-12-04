import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var language = AppLanguage.choice
    @State private var languageNote = false
    @State private var signingIn = false
    @State private var confirmErase = false
    @State private var autocompleteOn = true
    @State private var autoLock = AutoLock.current
    @AppStorage(AppearanceMode.storageKey) private var appearance = AppearanceMode.system.rawValue
    /// Build debug: `-DjieDemoAbout` langsung membuka halaman Tentang.
    @State private var showAbout = ProcessInfo.processInfo.arguments.contains("-DjieDemoAbout")

    private var appVersion: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?" }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
            List {
                Section {
                    ProfileCard(signingIn: $signingIn, signIn: connect)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())

                MenuSections()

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
                } header: { Text(L("Preferensi")) } footer: {
                    if languageNote { Text(L("Bahasa diterapkan setelah Djie Shell dibuka ulang")) }
                }


                Section {
                    Picker(selection: Binding(get: { ThemeState.shared.style }, set: { s in withAnimation(.djie) { ThemeState.shared.style = s } })) {
                        ForEach(ThemeStyle.allCases) { s in
                            VStack(alignment: .leading) {
                                Text(s.title)
                                Text(s.subtitle).font(.caption).foregroundStyle(.secondary)
                            }
                            .tag(s)
                        }
                    } label: { row("paintpalette.fill", "#9D7CF2", L("Gaya tema")) }
                    .pickerStyle(.navigationLink)
                    Picker(selection: $appearance) {
                        ForEach(AppearanceMode.allCases) { Text($0.title).tag($0.rawValue) }
                    } label: { row("circle.lefthalf.filled", "#5B9CF5", L("Mode")) }
                    .pickerStyle(.menu)
                } header: { Text(L("Tampilan")) }

                Section(L("Keamanan")) {
                    Picker(selection: $autoLock) {
                        ForEach(AutoLock.allCases) { Text($0.title).tag($0) }
                    } label: { row("lock.rotation", "#3FD0B4", L("Kunci otomatis")) }
                    .pickerStyle(.navigationLink)
                    .onChange(of: autoLock) { _, v in UserDefaults.standard.set(v.rawValue, forKey: AutoLock.storageKey) }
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

            }
            .scrollContentBackground(.hidden)
            #if DEBUG
            // -DjieDemoScroll <id> : gulir ke kategori menu (cek tampilan tanpa sentuhan)
            .task {
                let a = ProcessInfo.processInfo.arguments
                if let i = a.firstIndex(of: "-DjieDemoScroll"), a.indices.contains(i + 1) {
                    try? await Task.sleep(for: .seconds(1))
                    proxy.scrollTo(a[i + 1], anchor: .top)
                }
            }
            #endif
            }
            .djiePage()
            .navigationTitle(L("Pengaturan"))
            .task { await model.refreshProfile() }
            .navigationDestination(isPresented: $showAbout) { AboutView() }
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
            MenuIcon(icon: icon, color: color)
            Text(title)
        }
    }

}
