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

/// Layar pertama: masuk dengan Google (vault tersinkron & bisa dipulihkan) atau pakai tanpa akun.
struct WelcomeView: View {
    @Environment(AppModel.self) private var model
    @State private var signingIn = false
    @State private var error: String?

    var body: some View {
        ZStack {
            AnimatedBackground()
            VStack(spacing: 0) {
                Spacer()
                DjieLogo(size: 104)
                    .staggerIn(0, base: 0.05)
                Text(L("Selamat datang di Djie Shell"))
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .multilineTextAlignment(.center)
                    .padding(.top, 26)
                    .staggerIn(1, base: 0.05)
                TypewriterText(L("Semua servermu, satu terminal."), delay: 0.5)
                    .font(.system(size: 15, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .frame(height: 22)
                    .padding(.top, 8)
                HStack(spacing: 8) {
                    FeaturePill(icon: "terminal.fill", text: "SSH")
                    FeaturePill(icon: "lock.fill", text: L("Terenkripsi"))
                    FeaturePill(icon: "arrow.triangle.2.circlepath", text: "Sync")
                }
                .padding(.top, 20)
                .staggerIn(2, base: 0.05)
                Spacer()

                VStack(spacing: 12) {
                    Button { Task { await signIn() } } label: {
                        HStack(spacing: 10) {
                            if signingIn { ProgressView().tint(.black) } else { GoogleMark().frame(width: 20, height: 20) }
                            Text(signingIn ? L("Menghubungkan…") : L("Masuk dengan Google"))
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(signingIn)
                    .staggerIn(3, base: 0.3)

                    Button {
                        model.pendingAccountEmail = nil
                        model.pendingRemoteBlob = nil
                        withAnimation(.djie) { model.phase = .createPassword }
                    } label: { Text(L("Pakai tanpa akun")) }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(signingIn)
                    .staggerIn(4, base: 0.3)

                    if let error {
                        Text(error).font(.footnote).foregroundStyle(.orange).multilineTextAlignment(.center)
                            .transition(.opacity)
                    }

                    Label(L("Sudah pakai Djie Shell di Mac atau Windows? Masuk dengan akun Google yang sama untuk memulihkan semua host."),
                          systemImage: "lock.shield")
                        .font(.caption).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.top, 8)
                        .staggerIn(5, base: 0.3)
                }
                .padding(.bottom, 12)
            }
            .padding(.horizontal, 22)
            .frame(maxWidth: 480)
        }
    }

    private func signIn() async {
        signingIn = true
        defer { signingIn = false }
        error = nil
        do {
            let hasVault = try await model.signInGoogle()
            withAnimation(.djie) { model.phase = hasVault ? .restore : .createPassword }
        } catch GoogleAuth.AuthError.cancelled {
        } catch {
            withAnimation(.djie) { self.error = error.djieMessage }
        }
    }
}

/// Vault ditemukan di Google Drive: buka dengan master password dari perangkat lain.
struct RestoreView: View {
    @Environment(AppModel.self) private var model
    @State private var password = ""
    @State private var working = false
    @State private var error: String?
    @State private var shake = 0

    var body: some View {
        ZStack {
            AnimatedBackground()
            ScrollView {
                VStack(spacing: 0) {
                    BackBar { model.phase = .welcome }
                    Image(systemName: "icloud.and.arrow.down.fill")
                        .font(.system(size: 40, weight: .semibold))
                        .foregroundStyle(Theme.brandGradient)
                        .frame(width: 92, height: 92)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Theme.cardStroke))
                        .symbolEffect(.bounce, value: working)
                        .padding(.top, 8)
                        .staggerIn(0, base: 0.05)
                    Text(L("Vault ditemukan"))
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .padding(.top, 20)
                        .staggerIn(1, base: 0.05)
                    if let email = model.pendingAccountEmail {
                        AccountChip(email: email).padding(.top, 12).staggerIn(2, base: 0.05)
                    }
                    Text(L("Masukkan master password yang kamu pakai di perangkat lain untuk memulihkan semua host, key, dan snippet."))
                        .font(.subheadline).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.top, 12)
                        .staggerIn(2, base: 0.05)

                    VStack(spacing: 14) {
                        DjieField(icon: "lock", error: error != nil) {
                            SecureField(L("Master password"), text: $password)
                                .textContentType(.password)
                                .onSubmit(restore)
                        }
                        if let error { Text(error).font(.footnote).foregroundStyle(.red) }
                        Button(action: restore) {
                            HStack(spacing: 8) {
                                if working { ProgressView().tint(.black) }
                                Text(working ? L("Memulihkan…") : L("Pulihkan vault"))
                                if !working { Image(systemName: "arrow.down.circle.fill") }
                            }
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(password.isEmpty || working)
                    }
                    .glassCard(padding: 20, radius: 24)
                    .modifier(Shake(trigger: shake))
                    .padding(.top, 24)
                    .staggerIn(3, base: 0.05)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 30)
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private func restore() {
        guard !password.isEmpty, !working else { return }
        working = true
        Task {
            do { try await model.restore(password: password) } catch {
                withAnimation(.djie) { self.error = error.djieMessage }
                withAnimation(.default) { shake += 1 }
            }
            working = false
        }
    }
}

/// Tombol kembali di atas layar onboarding.
struct BackBar: View {
    let action: () -> Void

    var body: some View {
        HStack {
            Button { withAnimation(.djie) { action() } } label: {
                Label(L("Kembali"), systemImage: "chevron.left").font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.top, 8)
    }
}

/// Akun Google yang sedang dipakai.
struct AccountChip: View {
    let email: String

    var body: some View {
        HStack(spacing: 8) {
            GoogleMark().frame(width: 16, height: 16)
            Text(email).font(.footnote.weight(.semibold)).lineLimit(1)
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.cardStroke))
    }
}

struct GoogleMark: View {
    var body: some View {
        ZStack {
            Circle().trim(from: 0.0, to: 0.25).stroke(Color(hex: "#EA4335"), lineWidth: 3.2)
            Circle().trim(from: 0.25, to: 0.5).stroke(Color(hex: "#FBBC05"), lineWidth: 3.2)
            Circle().trim(from: 0.5, to: 0.75).stroke(Color(hex: "#34A853"), lineWidth: 3.2)
            Circle().trim(from: 0.75, to: 0.97).stroke(Color(hex: "#4285F4"), lineWidth: 3.2)
        }
        .rotationEffect(.degrees(-45))
        .padding(2)
        .background(.white, in: Circle())
    }
}

/// Buat master password untuk vault baru (dengan atau tanpa akun Google).
struct CreatePasswordView: View {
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
                    BackBar { model.phase = .welcome }
                    DjieLogo(size: 72)
                        .staggerIn(0, base: 0.05)
                        .padding(.top, 8)
                    if let email = model.pendingAccountEmail {
                        AccountChip(email: email).padding(.top, 16).staggerIn(1, base: 0.05)
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        Label(L("Buat master password"), systemImage: "key.horizontal.fill")
                            .font(.system(.headline, design: .rounded))
                            .foregroundStyle(.primary)
                        Text(model.pendingAccountEmail == nil
                             ? L("Password ini mengunci semua host dan SSH key di perangkat ini.")
                             : L("Password ini mengunci vault-mu dan tidak pernah dikirim ke Google."))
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
                    .padding(.top, 22)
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
                self.error = error.djieMessage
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
                withAnimation(.djie) { self.error = error.djieMessage }
                withAnimation(.default) { shake += 1 }
            }
            working = false
        }
    }

    private func biometric() {
        Task { try? await model.unlockWithBiometrics() }
    }
}
