import SwiftUI
import UniformTypeIdentifiers

struct KeychainView: View {
    @Environment(AppModel.self) private var model
    /// Dibuka dari Pengaturan (di dalam NavigationStack lain).
    var embedded = false
    @State private var generating = false
    @State private var importing = false
    @State private var renaming: SshKey?
    @State private var newLabel = ""

    var body: some View {
        StackIfNeeded(embedded: embedded) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    PageHeader(title: L("Keychain"), subtitle: model.keys.isEmpty ? nil : L("{} SSH key", model.keys.count)) {
                        Menu {
                            Button { generating = true } label: { Label(L("Buat key Ed25519"), systemImage: "plus") }
                            Button { importing = true } label: { Label(L("Impor private key"), systemImage: "square.and.arrow.down") }
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.black.opacity(0.85))
                                .frame(width: 40, height: 40).background(Circle().fill(Theme.brandGradient))
                                .shadow(color: Theme.accent.opacity(Theme.calm ? 0 : 0.35), radius: 10, y: 3)
                        }
                    }
                    if model.keys.isEmpty {
                        EmptyState(symbol: "key.horizontal.fill", title: L("Belum ada SSH key"),
                                   text: L("Buat key Ed25519 baru atau impor private key OpenSSH.")) {
                            Button { generating = true } label: { Label(L("Buat key"), systemImage: "sparkles") }
                                .buttonStyle(PrimaryButtonStyle())
                            Button { importing = true } label: { Label(L("Impor key"), systemImage: "square.and.arrow.down") }
                                .buttonStyle(SecondaryButtonStyle())
                        }
                        .frame(maxWidth: .infinity).padding(.top, 30)
                    } else {
                        VStack(spacing: 10) { ForEach(model.keys) { k in row(k) } }
                        Label(L("Private key tersimpan terenkripsi di vault. Pasang public key ke ~/.ssh/authorized_keys di server."),
                              systemImage: "lock.shield")
                            .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 4)
                    }
                }
                .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 30)
                .animation(.djie, value: model.keys.map(\.id))
            }
            .djiePage()
            .toolbar(embedded ? .visible : .hidden, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $generating) { GenerateKeySheet() }
            .sheet(isPresented: $importing) { ImportKeySheet() }
            .alert(L("Ganti nama key"), isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField(L("Label"), text: $newLabel)
                Button(L("Batal"), role: .cancel) { renaming = nil }
                Button(L("Simpan")) { if let k = renaming { model.renameKey(k, to: newLabel) }; renaming = nil }
            }
        }
    }

    private func row(_ k: SshKey) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "key.horizontal.fill")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.brandGradient)
                .frame(width: 44, height: 44)
                .background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(k.label).font(.system(.body, design: .rounded).weight(.semibold)).lineLimit(1)
                    Text(k.keyType.replacingOccurrences(of: "ssh-", with: "").uppercased())
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Theme.ink.opacity(0.08), in: Capsule())
                        .foregroundStyle(.secondary)
                }
                Text(k.fingerprint).font(.caption2.monospaced()).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 4)
            Button { UIPasteboard.general.string = k.publicKey; model.flash(L("Public key disalin")) } label: {
                Image(systemName: "doc.on.doc").font(.system(size: 14, weight: .semibold))
                    .frame(width: 34, height: 34).background(Theme.ink.opacity(0.07), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L("Salin public key"))
        }
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.cardStroke))
        .contextMenu {
            Button { UIPasteboard.general.string = k.publicKey; model.flash(L("Public key disalin")) } label: {
                Label(L("Salin public key"), systemImage: "doc.on.doc")
            }
            ShareLink(item: k.publicKey) { Label(L("Bagikan public key"), systemImage: "square.and.arrow.up") }
            Button { newLabel = k.label; renaming = k } label: { Label(L("Ganti nama"), systemImage: "pencil") }
            Button(role: .destructive) { withAnimation(.djie) { model.deleteKey(k) } } label: { Label(L("Hapus"), systemImage: "trash") }
        }
    }
}

private struct GenerateKeySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var label = "iPhone"
    @State private var result: SshKey?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                if let result {
                    Section {
                        Text(result.publicKey).font(.caption.monospaced()).textSelection(.enabled)
                    } header: { Text(L("Public key")) } footer: {
                        Text(L("Tambahkan public key ini ke ~/.ssh/authorized_keys di server."))
                    }
                    Section {
                        Button { UIPasteboard.general.string = result.publicKey; model.flash(L("Public key disalin")) } label: {
                            Label(L("Salin public key"), systemImage: "doc.on.doc")
                        }
                        ShareLink(item: result.publicKey) { Label(L("Bagikan"), systemImage: "square.and.arrow.up") }
                    }
                } else {
                    Section {
                        TextField(L("Label"), text: $label)
                    } footer: { Text(L("Key Ed25519 baru dibuat di perangkat ini dan disimpan terenkripsi di vault.")) }
                    if let error { Section { Text(error).foregroundStyle(.red) } }
                }
            }
            .navigationTitle(L("Buat SSH key"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(result == nil ? L("Batal") : L("Selesai")) { dismiss() } }
                if result == nil {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(L("Buat")) {
                            do { result = try model.generateKey(label: label) } catch { self.error = error.djieMessage }
                        }.bold()
                    }
                }
            }
        }
    }
}

private struct ImportKeySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var label = ""
    @State private var pem = ""
    @State private var passphrase = ""
    @State private var picking = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(L("Label"), text: $label)
                    Button { picking = true } label: { Label(L("Pilih file…"), systemImage: "folder") }
                    Button {
                        if let s = UIPasteboard.general.string { pem = s }
                    } label: { Label(L("Tempel dari clipboard"), systemImage: "doc.on.clipboard") }
                } footer: { Text(L("Private key format OpenSSH (-----BEGIN OPENSSH PRIVATE KEY-----).")) }
                Section(L("Isi key")) {
                    TextEditor(text: $pem).font(.caption.monospaced()).frame(minHeight: 140)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                }
                Section {
                    FormPasswordField(title: L("Passphrase (jika ada)"), text: $passphrase)
                }
                if let error { Section { Text(error).foregroundStyle(.red).font(.footnote) } }
            }
            .navigationTitle(L("Impor SSH key"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Batal")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Impor")) {
                        do {
                            try model.importKey(label: label.isEmpty ? "SSH key" : label, privateKey: pem,
                                                passphrase: passphrase.isEmpty ? nil : passphrase)
                            model.flash(L("Key “{}” diimport", label.isEmpty ? "SSH key" : label))
                            dismiss()
                        } catch { self.error = error.djieMessage }
                    }.bold().disabled(pem.isEmpty)
                }
            }
            .fileImporter(isPresented: $picking, allowedContentTypes: [.data, .text, .plainText]) { result in
                guard case .success(let url) = result else { return }
                let ok = url.startAccessingSecurityScopedResource()
                defer { if ok { url.stopAccessingSecurityScopedResource() } }
                if let text = try? String(contentsOf: url, encoding: .utf8) {
                    pem = text
                    if label.isEmpty { label = url.deletingPathExtension().lastPathComponent }
                }
            }
        }
    }
}
