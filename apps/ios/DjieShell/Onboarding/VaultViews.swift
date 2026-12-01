import SwiftUI

/// Splash saat app dibuka: logo muncul dengan pegas, cahaya, lalu tagline diketik.
struct SplashView: View {
    @State private var show = false

    var body: some View {
        ZStack {
            AnimatedBackground()
            VStack(spacing: 22) {
                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: [Theme.accent.opacity(0.35), .clear], center: .center, startRadius: 0, endRadius: 140))
                        .frame(width: 280, height: 280)
                        .scaleEffect(show ? 1 : 0.4)
                        .opacity(show ? 1 : 0)
                    DjieLogo(size: 112)
                        .scaleEffect(show ? 1 : 0.6)
                        .opacity(show ? 1 : 0)
                }
                VStack(spacing: 8) {
                    Text("Djie Shell")
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                        .opacity(show ? 1 : 0)
                        .offset(y: show ? 0 : 10)
                    TypewriterText(L("Semua servermu, satu terminal."), delay: 0.45)
                        .font(.system(size: 15, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(height: 22)
                }
            }
            .offset(y: -30)
        }
        .onAppear { withAnimation(.spring(response: 0.7, dampingFraction: 0.7)) { show = true } }
    }
}

/// Fitur singkat di layar pertama.
private struct FeaturePill: View {
    let icon: String
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.brandGradient)
            Text(text).font(.system(size: 12, weight: .semibold, design: .rounded))
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.cardStroke))
    }
}

/// Pertama kali: buat master password untuk vault terenkripsi.
struct WelcomeView: View {
    @Environment(AppModel.self) private var model
    @State private var password = ""
    @State private var confirm = ""
    @State private var working = false
    @State private var error: String?
    @State private var shake = 0

    private var valid: Bool { password.count >= 8 && password == confirm }

    private var strength: Int {
        var s = 0
        if password.count >= 8 { s += 1 }
        if password.count >= 12 { s += 1 }
        if password.rangeOfCharacter(from: .decimalDigits) != nil { s += 1 }
        if password.rangeOfCharacter(from: .punctuationCharacters.union(.symbols)) != nil
            || password.rangeOfCharacter(from: .uppercaseLetters) != nil { s += 1 }
        return s
    }

    var body: some View {
        ZStack {
            AnimatedBackground()
            ScrollView {
                VStack(spacing: 0) {
                    DjieLogo(size: 92)
                        .staggerIn(0, base: 0.05)
                        .padding(.top, 44)
                    Text(L("Selamat datang di Djie Shell"))
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .padding(.top, 22)
                        .staggerIn(1, base: 0.05)
                    TypewriterText(L("Semua servermu, satu terminal."), delay: 0.5)
                        .font(.system(size: 15, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .frame(height: 22)
                        .padding(.top, 6)
                    HStack(spacing: 8) {
                        FeaturePill(icon: "terminal.fill", text: "SSH")
                        FeaturePill(icon: "lock.fill", text: L("Terenkripsi"))
                        FeaturePill(icon: "faceid", text: "Face ID")
                    }
                    .padding(.top, 18)
                    .staggerIn(2, base: 0.05)

                    VStack(alignment: .leading, spacing: 14) {
                        Label(L("Buat master password"), systemImage: "key.horizontal.fill")
                            .font(.system(.headline, design: .rounded))
                            .foregroundStyle(.primary)
                        Text(L("Password ini mengunci semua host dan SSH key di perangkat ini."))
                            .font(.subheadline).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        DjieField(icon: "lock") {
                            SecureField(L("Master password"), text: $password).textContentType(.newPassword)
                        }
                        StrengthBar(level: strength).padding(.horizontal, 4)
                        DjieField(icon: "lock.rotation", error: !confirm.isEmpty && confirm != password) {
                            SecureField(L("Ulangi master password"), text: $confirm)
                                .textContentType(.newPassword)
                                .onSubmit(create)
                        }
                        if let error {
                            Text(error).font(.footnote).foregroundStyle(.red)
                        }
                        Button(action: create) {
                            HStack(spacing: 8) {
                                if working { ProgressView().tint(.black) }
                                Text(working ? L("Membuat vault…") : L("Buat vault & mulai"))
                                if !working { Image(systemName: "arrow.right") }
                            }
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(!valid || working)
                        .padding(.top, 4)
                    }
                    .glassCard(padding: 20, radius: 24)
                    .modifier(Shake(trigger: shake))
                    .padding(.top, 28)
                    .staggerIn(3, base: 0.05)

                    Label(L("Tidak bisa dipulihkan jika lupa. Simpan di tempat aman."), systemImage: "exclamationmark.shield")
                        .font(.caption).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.top, 16)
                        .staggerIn(4, base: 0.05)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private func create() {
        guard valid, !working else { withAnimation(.default) { shake += 1 }; return }
        working = true
        Task {
            do { try await model.createVault(password: password) } catch {
                self.error = Lmsg(error.localizedDescription)
                withAnimation(.default) { shake += 1 }
            }
            working = false
        }
    }
}

/// Vault terkunci: master password atau Face ID.
struct LockedView: View {
    @Environment(AppModel.self) private var model
    @State private var password = ""
    @State private var working = false
    @State private var error: String?
    @State private var shake = 0

    var body: some View {
        ZStack {
            AnimatedBackground()
            VStack(spacing: 0) {
                Spacer()
                DjieLogo(size: 92).staggerIn(0, base: 0.05)
                Text(L("Selamat datang kembali"))
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .padding(.top, 22)
                    .staggerIn(1, base: 0.05)
                Text(L("Buka vault untuk melanjutkan"))
                    .font(.subheadline).foregroundStyle(.secondary)
                    .padding(.top, 4)
                    .staggerIn(2, base: 0.05)

                VStack(spacing: 14) {
                    DjieField(icon: "lock", error: error != nil) {
                        SecureField(L("Master password"), text: $password)
                            .textContentType(.password)
                            .onSubmit(unlock)
                    }
                    if let error {
                        Text(error).font(.footnote).foregroundStyle(.red).transition(.opacity)
                    }
                    Button(action: unlock) {
                        HStack(spacing: 8) {
                            if working { ProgressView().tint(.black) }
                            Text(working ? L("Membuka…") : L("Buka vault"))
                            if !working { Image(systemName: "lock.open.fill") }
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(password.isEmpty || working)
                }
                .glassCard(padding: 20, radius: 24)
                .modifier(Shake(trigger: shake))
                .padding(.top, 30)
                .staggerIn(3, base: 0.05)

                if BiometricUnlock.isAvailable {
                    Button { biometric() } label: {
                        VStack(spacing: 8) {
                            Image(systemName: "faceid")
                                .font(.system(size: 30, weight: .regular))
                                .foregroundStyle(Theme.brandGradient)
                                .frame(width: 64, height: 64)
                                .background(.ultraThinMaterial, in: Circle())
                                .overlay(Circle().strokeBorder(Theme.cardStroke))
                            Text(L("Buka dengan Face ID")).font(.footnote.weight(.medium)).foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 26)
                    .staggerIn(4, base: 0.05)
                }
                Spacer()
                Spacer()
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: 480)
        }
        .task { if BiometricUnlock.isAvailable { biometric() } }
    }

    private func unlock() {
        guard !password.isEmpty, !working else { return }
        working = true
        Task {
            do { try await model.unlock(password: password) } catch {
                withAnimation(.djie) { self.error = Lmsg(error.localizedDescription) }
                withAnimation(.default) { shake += 1 }
            }
            working = false
        }
    }

    private func biometric() {
        Task { try? await model.unlockWithBiometrics() }
    }
}
