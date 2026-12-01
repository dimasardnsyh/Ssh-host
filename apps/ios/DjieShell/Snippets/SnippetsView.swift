import SwiftUI

struct SnippetsView: View {
    @Environment(AppModel.self) private var model
    @State private var editing: Snippet?

    var body: some View {
        NavigationStack {
            Group {
                if model.snippets.isEmpty {
                    ContentUnavailableView {
                        Label(L("Belum ada snippet"), systemImage: "curlybraces")
                    } description: {
                        Text(L("Simpan perintah yang sering dipakai, lalu kirim ke terminal dengan satu ketukan."))
                    } actions: {
                        Button(L("Tambah snippet")) { editing = blank }.buttonStyle(.borderedProminent).tint(Theme.accent)
                    }
                } else {
                    List {
                        ForEach(model.snippets) { s in
                            Button { run(s) } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(s.label).font(.body.weight(.medium)).foregroundStyle(.primary)
                                    Text(s.command).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(2)
                                }
                            }
                            .swipeActions {
                                Button(role: .destructive) { model.delete(s) } label: { Label(L("Hapus"), systemImage: "trash") }
                                Button { editing = s } label: { Label(L("Edit"), systemImage: "pencil") }.tint(.blue)
                            }
                        }
                    }
                }
            }
            .navigationTitle(L("Snippets"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { editing = blank } label: { Image(systemName: "plus") }
                }
            }
            .sheet(item: $editing) { SnippetEditor(original: $0) }
        }
    }

    private var blank: Snippet { Snippet(id: "", label: "", command: "", updatedAt: 0, deleted: false) }

    /// Kirim ke sesi terminal yang sedang aktif, atau salin jika belum ada sesi.
    private func run(_ s: Snippet) {
        if let session = model.activeSession, session.status == .connected {
            session.send(s.command + "\n")
            model.flash(L("Dikirim ke {}", session.title))
        } else {
            UIPasteboard.general.string = s.command
            model.flash(L("Belum ada terminal aktif — perintah disalin"))
        }
    }
}

private struct SnippetEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let original: Snippet
    @State private var s: Snippet

    init(original: Snippet) {
        self.original = original
        _s = State(initialValue: original)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField(L("Nama (mis. Cek disk)"), text: $s.label)
                Section(L("Perintah")) {
                    TextEditor(text: $s.command).font(.body.monospaced()).frame(minHeight: 120)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                }
            }
            .navigationTitle(original.id.isEmpty ? L("Snippet baru") : L("Edit snippet"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Batal")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Simpan")) {
                        var out = s
                        if out.label.isEmpty { out.label = String(out.command.prefix(30)) }
                        model.save(out)
                        dismiss()
                    }.bold().disabled(s.command.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
