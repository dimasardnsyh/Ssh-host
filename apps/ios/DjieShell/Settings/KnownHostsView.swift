import CryptoKit
import SwiftUI

/// Fingerprint server yang sudah dipercaya (known_hosts di folder app), dipakai oleh koneksi SSH.
struct KnownHostsView: View {
    @Environment(AppModel.self) private var model
    @State private var entries: [KnownHost] = []
    @State private var query = ""
    @State private var toDelete: KnownHost?

    private var filtered: [KnownHost] {
        let q = query.lowercased()
        return q.isEmpty ? entries : entries.filter { $0.hosts.lowercased().contains(q) || $0.keyType.lowercased().contains(q) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(L("Fingerprint server tercatat otomatis saat pertama kali connect. Jika kunci server berubah, koneksi ditolak sampai fingerprint lama dihapus."))
                    .font(.footnote).foregroundStyle(.secondary)
                if entries.isEmpty {
                    EmptyState(symbol: "touchid", title: L("Belum ada known host"),
                               text: L("Fingerprint server otomatis tercatat di sini saat pertama kali kamu connect.")) { EmptyView() }
                        .frame(maxWidth: .infinity).padding(.top, 20)
                } else {
                    SearchBar(text: $query)
                    ForEach(filtered) { e in
                        HStack(spacing: 12) {
                            Image(systemName: "touchid").font(.system(size: 18)).foregroundStyle(Theme.brandGradient)
                                .frame(width: 40, height: 40).background(Theme.ink.opacity(0.06), in: RoundedRectangle(cornerRadius: 11))
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(e.displayHosts(hidden: false)).font(.system(.subheadline, design: .rounded).weight(.semibold)).lineLimit(1)
                                    Text(e.shortType).font(.system(size: 9, weight: .bold, design: .rounded))
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(Theme.accent2.opacity(0.15), in: Capsule()).foregroundStyle(Theme.accent2)
                                }
                                Text(e.fingerprint).font(.caption2.monospaced()).foregroundStyle(.secondary)
                                    .lineLimit(1).truncationMode(.middle)
                            }
                            Spacer()
                            Button { toDelete = e } label: { Image(systemName: "trash").foregroundStyle(.red) }
                                .buttonStyle(.plain).accessibilityLabel(L("Hapus dari known hosts"))
                        }
                        .padding(12)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.cardStroke))
                    }
                }
            }
            .padding(.horizontal, 18).padding(.bottom, 30)
        }
        .djiePage()
        .navigationTitle("Known Hosts")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { reload() }
        .onAppear(perform: reload)
        .confirmationDialog(L("Hapus fingerprint ini?"), isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }),
                            titleVisibility: .visible, presenting: toDelete) { e in
            Button(L("Hapus"), role: .destructive) { delete(e) }
        } message: { _ in
            Text(L("Saat connect berikutnya, fingerprint server akan dicatat ulang. Hapus hanya jika kamu yakin server memang berganti kunci."))
        }
    }

    private func reload() {
        withAnimation(.djie) { entries = KnownHostsFile.read() }
    }

    private func delete(_ e: KnownHost) {
        do {
            try KnownHostsFile.remove(lineAt: e.line)
            model.flash(L("Fingerprint dihapus"))
        } catch {
            model.flash(error.djieMessage)
        }
        reload()
    }
}

struct KnownHost: Identifiable {
    let id = UUID()
    let line: Int
    let hosts: String
    let keyType: String
    let fingerprint: String

    var isHashed: Bool { hosts.hasPrefix("|1|") }
    var shortType: String {
        keyType.replacingOccurrences(of: "ssh-", with: "").replacingOccurrences(of: "ecdsa-sha2-", with: "").uppercased()
    }

    func displayHosts(hidden: Bool) -> String {
        if isHashed { return L("Host ter-hash") }
        return hidden ? hosts.split(separator: ",").map { _ in "••••••" }.joined(separator: ", ") : hosts
    }
}

enum KnownHostsFile {
    /// Di iOS `HOME` = folder data app (lihat `Config.prepareEnvironment`).
    static var url: URL { Config.appSupport.appendingPathComponent(".ssh/known_hosts") }

    static func read() -> [KnownHost] {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return text.components(separatedBy: "\n").enumerated().compactMap { i, raw in
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("#") else { return nil }
            var parts = line.split(separator: " ").map(String.init)
            if parts.first?.hasPrefix("@") == true { parts.removeFirst() } // @cert-authority / @revoked
            guard parts.count >= 3, let keyData = Data(base64Encoded: parts[2]) else { return nil }
            let digest = Data(SHA256.hash(data: keyData)).base64EncodedString().replacingOccurrences(of: "=", with: "")
            return KnownHost(line: i, hosts: parts[0], keyType: parts[1], fingerprint: "SHA256:\(digest)")
        }
    }

    /// Hapus satu baris. Salinan lama disimpan sebagai known_hosts.old (seperti `ssh-keygen -R`).
    static func remove(lineAt index: Int) throws {
        let text = try String(contentsOf: url, encoding: .utf8)
        var lines = text.components(separatedBy: "\n")
        guard index < lines.count else { return }
        let backup = url.deletingLastPathComponent().appendingPathComponent("known_hosts.old")
        try? FileManager.default.removeItem(at: backup)
        try FileManager.default.copyItem(at: url, to: backup)
        lines.remove(at: index)
        try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
    }

    /// Hapus semua baris untuk `host` (port 22 → "host", lainnya → "[host]:port").
    static func remove(host: String, port: UInt16) throws {
        let name = port == 22 ? host : "[\(host)]:\(port)"
        let text = try String(contentsOf: url, encoding: .utf8)
        let lines = text.components(separatedBy: "\n")
        let kept = lines.filter { raw in
            let first = raw.split(separator: " ").first.map(String.init) ?? ""
            return !first.split(separator: ",").map(String.init).contains(name)
        }
        guard kept.count != lines.count else { return }
        try kept.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
    }
}
