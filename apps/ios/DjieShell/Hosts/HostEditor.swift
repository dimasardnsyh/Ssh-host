import SwiftUI

struct HostEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let original: Host
    @State private var h: Host
    @State private var portText: String
    @State private var error: String?

    init(original: Host) {
        self.original = original
        _h = State(initialValue: original)
        _portText = State(initialValue: String(original.port))
    }

    private var isNew: Bool { original.id.isEmpty }
    private var groups: [String] { Array(Set(model.hosts.compactMap { $0.group }.filter { !$0.isEmpty })).sorted() }

    var body: some View {
        NavigationStack {
            Form {
                Section(L("Alamat")) {
                    TextField(L("Label (mis. prod-api)"), text: $h.label)
                    TextField(L("Hostname atau IP"), text: $h.hostname)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    TextField(L("Port"), text: $portText).keyboardType(.numberPad)
                    TextField(L("Grup (opsional)"), text: Binding(get: { h.group ?? "" }, set: { h.group = $0.isEmpty ? nil : $0 }))
                        .textInputAutocapitalization(.never)
                    if !groups.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                ForEach(groups, id: \.self) { g in
                                    Button(g) { h.group = g }.buttonStyle(.bordered).controlSize(.small)
                                }
                            }
                        }
                    }
                }

                Section(L("Login")) {
                    TextField(L("Username"), text: $h.username)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    Picker(L("Metode"), selection: $h.auth) {
                        Text(L("Password")).tag(AuthMethod.password)
                        Text(L("SSH Key")).tag(AuthMethod.key)
                    }
                    .pickerStyle(.segmented)
                    if h.auth == .key {
                        if model.keys.isEmpty {
                            Text(L("Belum ada SSH key. Buat atau impor di tab Keychain.")).font(.footnote).foregroundStyle(.secondary)
                        } else {
                            Picker(L("Key"), selection: Binding(get: { h.keyId ?? "" }, set: { h.keyId = $0.isEmpty ? nil : $0 })) {
                                Text(L("Pilih key")).tag("")
                                ForEach(model.keys) { k in Text(k.label).tag(k.id) }
                            }
                        }
                    } else {
                        FormPasswordField(title: L("Password (opsional)"), text: Binding(get: { h.password ?? "" }, set: { h.password = $0.isEmpty ? nil : $0 }))
                    }
                }

                Section(L("Warna")) {
                    HStack {
                        ForEach(Theme.hostColors, id: \.self) { c in
                            Circle().fill(Color(hex: c)).frame(width: 28, height: 28)
                                .overlay(Circle().strokeBorder(.white, lineWidth: h.color == c ? 2.5 : 0))
                                .onTapGesture { h.color = c }
                                .frame(maxWidth: .infinity)
                        }
                    }
                }

                Section {
                    Picker(selection: Binding(get: { h.jumpHostId ?? "" }, set: { h.jumpHostId = $0.isEmpty ? nil : $0 })) {
                        Text(L("Tidak ada (langsung)")).tag("")
                        ForEach(model.hosts.filter { $0.id != h.id && !$0.id.isEmpty }) { j in
                            Text(j.title).tag(j.id)
                        }
                    } label: {
                        Label(L("Jump host"), systemImage: "arrow.triangle.branch")
                    }
                    TextField(L("Perintah saat login (opsional)"), text: Binding(get: { h.startupSnippet ?? "" }, set: { h.startupSnippet = $0.isEmpty ? nil : $0 }))
                        .font(.body.monospaced()).textInputAutocapitalization(.never).autocorrectionDisabled()
                } header: { Text(L("Lanjutan")) } footer: {
                    Text(L("Jump host (ProxyJump): koneksi lewat server lain dulu, mis. bastion untuk server di jaringan privat."))
                }

                if let error {
                    Section { Text(error).foregroundStyle(.red).font(.footnote) }
                }
            }
            .navigationTitle(isNew ? L("Host Baru") : L("Edit host"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Batal")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Simpan")) { save() }.bold()
                        .disabled(h.hostname.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func save() {
        guard let port = UInt16(portText.trimmingCharacters(in: .whitespaces)), port > 0 else {
            error = L("Port harus angka 1–65535"); return
        }
        var out = h
        out.port = port
        out.hostname = out.hostname.trimmingCharacters(in: .whitespaces)
        out.label = out.label.trimmingCharacters(in: .whitespaces)
        if out.auth == .key && out.keyId == nil { error = L("Pilih SSH key untuk host ini"); return }
        do {
            try model.save(out)
            dismiss()
        } catch {
            self.error = error.djieMessage
        }
    }
}
