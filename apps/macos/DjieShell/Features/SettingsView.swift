import SwiftUI

/// Semua pengaturan app di satu tempat: tampilan, terminal, autocomplete, keamanan, pembaruan.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @AppStorage(AppearanceMode.storageKey) private var appearance: AppearanceMode = .dark
    @AppStorage(TerminalThemes.defaultThemeKey) private var termTheme = ""
    @AppStorage(TerminalThemes.fontSizeKey) private var fontSize: Double = 13
    @AppStorage(AutocompleteKeys.enabled) private var autocomplete = true
    @AppStorage(AutoLock.storageKey) private var autoLock = AutoLock.never.rawValue
    @State private var biometric = BiometricUnlock.hasStoredKey
    @State private var confirmClear = false
    @State private var checking = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageHeader(title: L("Pengaturan"), subtitle: L("Tampilan, terminal, dan keamanan Djie Shell")) { EmptyView() }
                    .staggerIn(0, base: 0.02)
                appearanceCard.staggerIn(1, base: 0.02)
                terminalCard.staggerIn(2, base: 0.02)
                HStack(alignment: .top, spacing: 18) {
                    securityCard
                    updatesCard
                }
                .staggerIn(3, base: 0.02)
            }
            .padding(28)
            .frame(maxWidth: 920)
            .frame(maxWidth: .infinity)
        }
        .confirmationDialog(L("Hapus semua riwayat perintah?"), isPresented: $confirmClear) {
            Button(L("Hapus"), role: .destructive) { CommandHistory.clear() }
        } message: {
            Text(L("Riwayat hanya tersimpan di Mac ini dan dipakai untuk saran autocomplete."))
        }
    }

    // MARK: Tampilan

    private var appearanceCard: some View {
        SettingsCard(title: L("Tampilan"), icon: "paintbrush.fill", tint: Color(hex: "#6366F1")) {
            SettingRow(L("Gaya tema"), L("Tenang ala app native, Elegan yang hangat, atau Aurora dengan gradien & cahaya")) {
                HStack(spacing: 10) {
                    ForEach(ThemeStyle.allCases) { t in
                        StyleChoice(style: t, active: ThemeState.shared.style == t) {
                            withAnimation(.djie) { ThemeState.shared.style = t }
                        }
                    }
                }
            }
            Divider()
            SettingRow(L("Mode"), L("Terang, gelap, atau ikuti macOS")) {
                Picker("", selection: $appearance) {
                    ForEach(AppearanceMode.allCases) { m in Label(m.title, systemImage: m.icon).tag(m) }
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            Divider()
            SettingRow(LanguageSwitch.title, L("Bahasa diterapkan setelah app dibuka ulang")) {
                Picker("", selection: LanguageSwitch.binding) {
                    ForEach(AppLanguage.allCases) { Text($0.title).tag($0) }
                }
                .labelsHidden().fixedSize()
            }
        }
    }

    // MARK: Terminal

    private var terminalCard: some View {
        SettingsCard(title: L("Terminal"), icon: "terminal.fill", tint: Color(hex: "#10B981")) {
            VStack(alignment: .leading, spacing: 8) {
                SettingLabel(L("Tema terminal bawaan"), L("Dipakai host bertema \"Otomatis\". Tema per host tetap bisa diatur di editor host."))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                    ThemeSwatch(name: L("Otomatis (ikut mode)"), def: autoDef, active: termTheme.isEmpty) { setTheme("") }
                    ForEach(TerminalThemes.all) { t in
                        ThemeSwatch(name: t.name, def: t, active: termTheme == t.id) { setTheme(t.id) }
                    }
                }
            }
            Divider()
            SettingRow(L("Ukuran font"), "JetBrains Mono · \(Int(fontSize)) pt") {
                Picker("", selection: Binding(get: { CGFloat(fontSize) }, set: { v in
                    fontSize = Double(v)
                    model.reapplyTerminalLook()
                })) {
                    ForEach(TerminalThemes.fontSizes, id: \.self) { Text("\(Int($0)) pt").tag($0) }
                }
                .labelsHidden().fixedSize()
            }
            Divider()
            SettingRow(L("Saran perintah saat mengetik"), L("Saran perintah dari riwayat, snippet, dan perintah umum")) {
                Toggle("", isOn: $autocomplete).labelsHidden().toggleStyle(.switch).tint(Theme.accent)
            }
            HStack {
                SettingLabel(L("Riwayat perintah"), L("{} perintah tersimpan di Mac ini", CommandHistory.count))
                Spacer()
                Button(L("Hapus riwayat")) { confirmClear = true }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(CommandHistory.count == 0)
            }
        }
    }

    private var autoDef: TerminalThemes.Def {
        let dark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return dark ? TerminalThemes.all[0] : TerminalThemes.all.first { $0.id == "paper" }!
    }

    private func setTheme(_ id: String) {
        withAnimation(.djieSnappy) { termTheme = id }
        model.reapplyTerminalLook()
    }

    // MARK: Keamanan

    private var securityCard: some View {
        SettingsCard(title: L("Keamanan"), icon: "lock.shield.fill", tint: Color(hex: "#F59E0B")) {
            SettingRow(L("Buka otomatis & Touch ID"), L("Kunci vault disimpan di Keychain Mac ini")) {
                Toggle("", isOn: Binding(get: { biometric }, set: { on in
                    if on { model.enableBiometric() } else { BiometricUnlock.forget() }
                    biometric = BiometricUnlock.hasStoredKey
                }))
                .labelsHidden().toggleStyle(.switch).tint(Theme.accent)
            }
            VStack(alignment: .leading, spacing: 6) {
                SettingLabel(L("Kunci otomatis"), biometric ? L("Tanpa ini, app langsung terbuka tanpa master password") : L("Aktifkan Touch ID agar app bisa terbuka otomatis"))
                Picker("", selection: Binding(get: { AutoLock.current }, set: { v in
                    UserDefaults.standard.set(v.rawValue, forKey: AutoLock.storageKey)
                    autoLock = v.rawValue
                    model.applyAutoLock()
                })) {
                    ForEach(AutoLock.allCases) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .disabled(!biometric)
            }
            Button { model.lock() } label: { Label(L("Kunci vault sekarang  ⇧⌘L"), systemImage: "lock.fill") }
                .buttonStyle(SecondaryButtonStyle(wide: true))
        }
        .onAppear { biometric = BiometricUnlock.hasStoredKey }
    }

    // MARK: Pembaruan

    private var updatesCard: some View {
        SettingsCard(title: L("Pembaruan"), icon: "arrow.down.circle.fill", tint: Color(hex: "#3B82F6")) {
            HStack {
                SettingLabel(L("Versi"), "Djie Shell \(AppVersion.current)")
                Spacer()
            }
            if let u = model.update {
                Text(L("Versi baru tersedia: {}", u.version)).font(.callout.weight(.medium)).foregroundStyle(Theme.accent)
            }
            Button {
                checking = true
                Task { await model.checkForUpdates(manual: true); checking = false }
            } label: {
                Label(checking ? L("Memeriksa…") : L("Periksa pembaruan"), systemImage: "arrow.clockwise")
            }
            .buttonStyle(SecondaryButtonStyle(wide: true))
            .disabled(checking)
            Button { model.section = .about } label: { Label(L("Riwayat versi"), systemImage: "list.bullet.rectangle") }
                .buttonStyle(SecondaryButtonStyle(wide: true))
        }
    }
}

// MARK: - Komponen

private struct SettingsCard<Content: View>: View {
    let title: String
    let icon: String
    let tint: Color
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(tint.gradient, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                Text(title).font(.system(size: 14, weight: .semibold))
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(padding: 16)
    }
}

private struct SettingLabel: View {
    let title: String
    let detail: String
    init(_ title: String, _ detail: String) { self.title = title; self.detail = detail }
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 13, weight: .medium))
            Text(detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct SettingRow<Control: View>: View {
    let title: String
    let detail: String
    @ViewBuilder var control: () -> Control
    init(_ title: String, _ detail: String, @ViewBuilder control: @escaping () -> Control) {
        self.title = title; self.detail = detail; self.control = control
    }
    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            SettingLabel(title, detail)
            Spacer(minLength: 12)
            control()
        }
    }
}

/// Pilihan gaya tema dengan pratinjau mini.
private struct StyleChoice: View {
    let style: ThemeStyle
    let active: Bool
    let pick: () -> Void
    @State private var hover = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(style == .calm ? AnyShapeStyle(Color(hex: "#1C1C1F"))
                          : style == .elegant ? AnyShapeStyle(Color(hex: "#131211"))
                                         : AnyShapeStyle(LinearGradient(colors: [Color(hex: "#0B0E13"), Color(hex: "#13233A"), Color(hex: "#1E1636")],
                                                                        startPoint: .topLeading, endPoint: .bottomTrailing)))
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 3).fill(.white.opacity(0.08)).frame(width: 22)
                    VStack(alignment: .leading, spacing: 4) {
                        Capsule().fill(style == .aurora ? AnyShapeStyle(LinearGradient(colors: [Theme.teal, Theme.accent2, Theme.accent3], startPoint: .leading, endPoint: .trailing))
                                                        : AnyShapeStyle(style == .elegant ? Color(hex: "#C8A46A") : Theme.teal)).frame(width: 34, height: 5)
                            .shadow(color: style == .aurora ? Theme.teal.opacity(0.8) : .clear, radius: 4)
                        Capsule().fill(.white.opacity(0.18)).frame(width: 50, height: 4)
                        Capsule().fill(.white.opacity(0.12)).frame(width: 40, height: 4)
                    }
                    .padding(.top, 2)
                }
                .padding(6)
            }
            .frame(width: 120, height: 62)
            Text(style.title).font(.system(size: 12, weight: .semibold))
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(hover ? Theme.ink.opacity(0.04) : .clear))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
            .strokeBorder(active ? Theme.accent : Theme.cardStroke, lineWidth: active ? 2 : 1))
        .contentShape(Rectangle())
        .onTapGesture(perform: pick)
        .onHover { hover = $0 }
        .help(style.subtitle)
    }
}

/// Kartu kecil tema terminal: warna latar, teks contoh, dan palet ANSI.
private struct ThemeSwatch: View {
    let name: String
    let def: TerminalThemes.Def
    let active: Bool
    let pick: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 0) {
                    Text("$ ").foregroundStyle(Color(hex: def.accent))
                    Text("ls -la").foregroundStyle(Color(hex: def.fg))
                }
                .font(.system(size: 11, design: .monospaced))
                HStack(spacing: 3) {
                    ForEach(1..<7, id: \.self) { i in
                        Circle().fill(Color(hex: def.ansi[i])).frame(width: 8, height: 8)
                    }
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(hex: def.bg), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            Text(name).font(.system(size: 11.5, weight: active ? .semibold : .regular)).lineLimit(1)
        }
        .padding(6)
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
            .strokeBorder(active ? Theme.accent : Theme.cardStroke, lineWidth: active ? 2 : 1))
        .contentShape(Rectangle())
        .onTapGesture(perform: pick)
    }
}
