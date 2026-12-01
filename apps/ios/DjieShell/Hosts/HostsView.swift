import SwiftUI

struct HostsView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var editing: Host?
    @State private var importing = false
    @State private var path = NavigationPath()

    private var filtered: [Host] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return model.hosts }
        return model.hosts.filter { h in
            ([h.label, h.hostname, h.username, h.group ?? ""] + h.tags).contains { $0.lowercased().contains(q) }
        }
    }

    /// Dikelompokkan per grup; host tanpa grup di bagian "Hosts".
    private var grouped: [(String, [Host])] {
        let dict = Dictionary(grouping: filtered) { $0.group?.isEmpty == false ? $0.group! : "" }
        return dict.keys.sorted { a, b in a.isEmpty ? false : (b.isEmpty ? true : a < b) }.map { ($0, dict[$0]!) }
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if model.hosts.isEmpty {
                    empty
                } else {
                    List {
                        ForEach(grouped, id: \.0) { group, hosts in
                            Section(group.isEmpty ? "Hosts" : group) {
                                ForEach(hosts) { h in row(h) }
                            }
                        }
                    }
                    .searchable(text: $query, prompt: L("Cari host, IP, tag…"))
                    .overlay {
                        if filtered.isEmpty { ContentUnavailableView.search(text: query) }
                    }
                }
            }
            .navigationTitle("Hosts")
            .navigationDestination(for: UUID.self) { id in
                if let s = model.sessions.first(where: { $0.id == id }) { TerminalScreen(session: s) }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { importing = true } label: { Image(systemName: "square.and.arrow.down") }
                        .accessibilityLabel(L("Impor host"))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { editing = .blank() } label: { Image(systemName: "plus") }
                        .accessibilityLabel(L("Host Baru"))
                }
            }
            .sheet(item: $editing) { HostEditor(original: $0) }
            .sheet(isPresented: $importing) { ImportHostsSheet() }
        }
    }

    private func row(_ h: Host) -> some View {
        Button { open(h) } label: {
            HStack(spacing: 12) {
                HostBadge(color: h.color)
                VStack(alignment: .leading, spacing: 2) {
                    Text(h.title).font(.body.weight(.medium)).foregroundStyle(.primary).lineLimit(1)
                    Text(h.address).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                if model.sessions.contains(where: { $0.host.id == h.id && $0.status == .connected }) {
                    Circle().fill(Color(hex: "#4ADE80")).frame(width: 8, height: 8)
                }
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
            }
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) { model.delete(h) } label: { Label(L("Hapus"), systemImage: "trash") }
            Button { editing = h } label: { Label(L("Edit"), systemImage: "pencil") }.tint(.blue)
        }
        .contextMenu {
            Button { open(h) } label: { Label(L("Connect"), systemImage: "bolt.fill") }
            Button { editing = h } label: { Label(L("Edit"), systemImage: "pencil") }
            Button {
                var copy = h
                copy.id = ""
                copy.label = L("{} (salinan)", h.title)
                editing = copy
            } label: { Label(L("Duplikat"), systemImage: "doc.on.doc") }
            Button { UIPasteboard.general.string = h.hostname } label: { Label(L("Salin alamat"), systemImage: "doc.on.clipboard") }
            Button(role: .destructive) { model.delete(h) } label: { Label(L("Hapus"), systemImage: "trash") }
        }
    }

    private func open(_ h: Host) {
        model.connect(h)
        if let s = model.activeSession { path.append(s.id) }
    }

    private var empty: some View {
        VStack(spacing: 16) {
            Image(systemName: "server.rack").font(.system(size: 44)).foregroundStyle(Theme.brandGradient)
            Text(L("Belum ada host")).font(.title3.bold())
            Text(L("Tambahkan server pertamamu, lalu connect dengan satu ketukan."))
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            VStack(spacing: 10) {
                Button { editing = .blank() } label: { Label(L("Tambah host"), systemImage: "plus") }
                    .buttonStyle(PrimaryButtonStyle())
                Button { importing = true } label: { Label(L("Impor dari aplikasi lain"), systemImage: "square.and.arrow.down") }
                    .buttonStyle(.bordered).controlSize(.large)
            }
            .padding(.top, 6)
        }
        .padding(32)
        .frame(maxWidth: 420)
    }
}
