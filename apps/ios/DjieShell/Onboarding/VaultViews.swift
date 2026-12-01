import SwiftUI

/// Logo + judul di layar pembuka.
private struct Brand: View {
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "chevron.right.2")
                .font(.system(size: 40, weight: .bold))
                .foregroundStyle(Theme.brandGradient)
                .frame(width: 88, height: 88)
                .background(Color(uiColor: Theme.terminalBg), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .shadow(color: Theme.accent.opacity(0.35), radius: 24)
            Text("Djie Shell").font(.largeTitle.bold())
        }
    }
}

/// Pertama kali: buat master password untuk vault terenkripsi.
struct WelcomeView: View {
    @Environment(AppModel.self) private var model
    @State private var password = ""
    @State private var confirm = ""
    @State private var working = false
    @State private var error: String?

    private var valid: Bool { password.count >= 8 && password == confirm }

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                Brand().padding(.top, 60)
                Text(L("SSH client untuk iPhone & iPad. Semua host, password, dan key disimpan terenkripsi di perangkat ini."))
                    .multilineTextAlignment(.center).foregroundStyle(.secondary)
                VStack(spacing: 12) {
                    SecureField(L("Master password (min. 8 karakter)"), text: $password)
                        .textContentType(.newPassword)
                    SecureField(L("Ulangi master password"), text: $confirm)
                        .textContentType(.newPassword)
                        .onSubmit(create)
                }
                .textFieldStyle(.roundedBorder)
                if !confirm.isEmpty && password != confirm {
                    Text(L("Password tidak sama")).font(.footnote).foregroundStyle(.red)
                }
                if let error { Text(error).font(.footnote).foregroundStyle(.red) }
                Button(working ? L("Membuat vault…") : L("Buat vault"), action: create)
                    .buttonStyle(PrimaryButtonStyle()).disabled(!valid || working)
                Text(L("Master password tidak bisa dipulihkan. Simpan baik-baik."))
                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .padding(24)
            .frame(maxWidth: 460)
            .frame(maxWidth: .infinity)
        }
    }

    private func create() {
        guard valid, !working else { return }
        working = true
        Task {
            do { try await model.createVault(password: password) } catch { self.error = Lmsg(error.localizedDescription) }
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
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 22) {
            Spacer()
            Brand()
            Text(L("Vault terkunci")).foregroundStyle(.secondary)
            SecureField(L("Master password"), text: $password)
                .textContentType(.password)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit(unlock)
            if let error { Text(error).font(.footnote).foregroundStyle(.red) }
            Button(working ? L("Membuka…") : L("Buka vault"), action: unlock)
                .buttonStyle(PrimaryButtonStyle()).disabled(password.isEmpty || working)
            if BiometricUnlock.isAvailable {
                Button { biometric() } label: { Label(L("Buka dengan Face ID"), systemImage: "faceid") }
                    .padding(.top, 4)
            }
            Spacer()
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: 460)
        .task {
            if BiometricUnlock.isAvailable { biometric() } else { focused = true }
        }
    }

    private func unlock() {
        guard !password.isEmpty, !working else { return }
        working = true
        Task {
            do { try await model.unlock(password: password) } catch {
                withAnimation(.djie) { self.error = Lmsg(error.localizedDescription) }
            }
            working = false
        }
    }

    private func biometric() {
        Task {
            do { try await model.unlockWithBiometrics() } catch { focused = true }
        }
    }
}
