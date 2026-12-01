import SwiftUI
import UniformTypeIdentifiers

/// Impor host dari file ekspor PuTTY, WinSCP, MobaXterm, ssh config, atau CSV (lewat Files / AirDrop).
struct ImportHostsSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var picking = false
    @State private var scan: ImportScan?
    @State private var hosts: [ImportedHost] = []
    @State private var picked: Set<Int> = []
    @State private var report: ImportReport?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Group {
                if let report { done(report) } else if let scan { preview(scan) } else { chooser }
            }
            .navigationTitle(scan.map { L("Impor dari {}", $0.title) } ?? L("Impor host"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(report == nil ? L("Batal") : L("Selesai")) { dismiss() }
                }
                if scan != nil && report == nil {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(L("Impor {} host", picked.count)) { runImport() }.bold().disabled(picked.isEmpty)
                    }
                }
            }
            .fileImporter(isPresented: $picking, allowedContentTypes: [.data, .text, .plainText, .commaSeparatedText]) { result in
                switch result {
                case .success(let url): load(url)
                case .failure(let e): error = e.localizedDescription
                }
            }
        }
    }

    private var chooser: some View {
        List {
            Section {
                Text(L("Pindahkan sesi dari aplikasi SSH lain sekaligus, tanpa mengisi satu per satu."))
                    .foregroundStyle(.secondary)
                Button { picking = true } label: {
                    Label(L("Pilih file…"), systemImage: "doc.badge.plus")
                }
            } footer: {
                Text(L("PuTTY/WinSCP .reg, WinSCP.ini, MobaXterm.ini/.mxtsessions, ssh config, CSV"))
            }
            Section(L("Cara mengambil file dari Windows")) {
                Text(LocalizedStringKey(L("PuTTY: `regedit` → ekspor `HKEY_CURRENT_USER\\Software\\SimonTatham\\PuTTY\\Sessions`. WinSCP: Tools → Export/Backup Configuration. MobaXterm: klik kanan folder sesi → Export, atau salin `MobaXterm.ini`.")))
                    .font(.footnote)
                Text(L("Kirim file ke iPhone lewat AirDrop, iCloud Drive, atau email, lalu pilih di sini.")).font(.footnote).foregroundStyle(.secondary)
            }
            if let error {
                Section { Text(error).foregroundStyle(.red).font(.footnote) }
            }
        }
    }

    private func load(_ url: URL) {
        let ok = url.startAccessingSecurityScopedResource()
        defer { if ok { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            let s = try importParse(bytes: data, fileName: url.lastPathComponent)
            let checked = model.importCheck(s.hosts)
            guard !checked.isEmpty else { error = L("Tidak ada sesi SSH di sumber ini"); return }
            hosts = checked
            picked = Set(checked.indices.filter { !checked[$0].exists })
            error = nil
            withAnimation(.djie) { scan = s }
        } catch {
            self.error = Lmsg(error.localizedDescription)
        }
    }

    private func preview(_ s: ImportScan) -> some View {
        List {
            Section {
                ForEach(hosts.indices, id: \.self) { i in row(i) }
            } header: {
                if s.skipped > 0 {
                    Text(L("{} host SSH ditemukan · {} sesi non-SSH (RDP, FTP, Telnet, …) dilewati", hosts.count, s.skipped))
                } else {
                    Text(L("{} host SSH ditemukan", hosts.count))
                }
            }
            if let error {
                Section { Text(error).foregroundStyle(.red).font(.footnote) }
            }
        }
    }

    private func row(_ i: Int) -> some View {
        let h = hosts[i]
        let on = picked.contains(i)
        return Button {
            if on { picked.remove(i) } else { picked.insert(i) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: h.exists ? "checkmark.circle" : (on ? "checkmark.circle.fill" : "circle"))
                    .foregroundStyle(h.exists ? Color.secondary : (on ? Theme.accent : .secondary))
                    .font(.title3)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(h.label).foregroundStyle(.primary).lineLimit(1)
                        if let g = h.group, !g.isEmpty { Text(g).font(.caption).foregroundStyle(.tertiary).lineLimit(1) }
                    }
                    Text(address(h)).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                if h.keyPath != nil { Image(systemName: "key").font(.caption).foregroundStyle(.secondary) }
                if h.password != nil { Image(systemName: "lock").font(.caption).foregroundStyle(.secondary) }
                if h.exists { Text(L("sudah ada")).font(.caption).foregroundStyle(.tertiary) }
            }
        }
        .disabled(h.exists)
    }

    private func address(_ h: ImportedHost) -> String {
        let user = h.username.isEmpty ? "" : "\(h.username)@"
        return h.port == 22 ? "\(user)\(h.hostname)" : "\(user)\(h.hostname):\(h.port)"
    }

    private func runImport() {
        do {
            let r = try model.importHosts(picked.sorted().map { hosts[$0] })
            withAnimation(.djie) { report = r }
        } catch {
            self.error = Lmsg(error.localizedDescription)
        }
    }

    private func done(_ r: ImportReport) -> some View {
        List {
            Section {
                Label(L("{} host diimpor", r.added), systemImage: "checkmark.circle.fill")
                    .foregroundStyle(Color(hex: "#4ADE80")).font(.headline)
                if r.keysAdded > 0 { Text(L("{} SSH key masuk Keychain", r.keysAdded)) }
                if r.skipped > 0 { Text(L("{} host dilewati karena sudah ada", r.skipped)) }
            }
            if !r.warnings.isEmpty {
                Section(L("Perlu dicek")) {
                    ForEach(r.warnings, id: \.self) { Text(Lmsg($0)).font(.footnote) }
                }
            }
        }
    }
}
