import SwiftUI

struct SnippetsView: View {
    @Environment(AppModel.self) private var model
    /// Dibuka dari Pengaturan (di dalam NavigationStack lain).
    var embedded = false
    @State private var editing: Snippet?

    var body: some View {
        StackIfNeeded(embedded: embedded) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    PageHeader(title: L("Snippets"), subtitle: model.snippets.isEmpty ? nil : L("{} perintah tersimpan", model.snippets.count)) {
                        CircleIconButton(symbol: "plus", prominent: true) { editing = blank }
                    }
                    if model.snippets.isEmpty {
                        EmptyState(symbol: "curlybraces", title: L("Belum ada snippet"),
                                   text: L("Simpan perintah yang sering dipakai, lalu kirim ke terminal dengan satu ketukan.")) {
                            Button { editing = blank } label: { Label(L("Tambah snippet"), systemImage: "plus") }
                                .buttonStyle(PrimaryButtonStyle())
                        }
                        .frame(maxWidth: .infinity).padding(.top, 30)
                    } else {
                        VStack(spacing: 10) {
                            ForEach(model.snippets) { s in
                                Button { run(s) } label: { card(s) }
                                    .buttonStyle(PressableStyle())
                                    .contextMenu {
                                        Button { run(s) } label: { Label(L("Kirim ke terminal"), systemImage: "paperplane.fill") }
                                        Button { UIPasteboard.general.string = s.command; model.flash(L("Perintah disalin")) } label: {
                                            Label(L("Salin perintah"), systemImage: "doc.on.doc")
                                        }
                                        Button { editing = s } label: { Label(L("Edit"), systemImage: "pencil") }
                                        Button(role: .destructive) { withAnimation(.djie) { model.delete(s) } } label: { Label(L("Hapus"), systemImage: "trash") }
                                    }
                            }
                        }
                    }
                }
                .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 30)
                .animation(.djie, value: model.snippets.map(\.id))
            }
            .djiePage()
            .toolbar(embedded ? .visible : .hidden, for: .navigationBar)
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $editing) { SnippetEditor(original: $0) }
        }
    }

    private func card(_ s: Snippet) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(s.label).font(.system(.body, design: .rounded).weight(.semibold)).foregroundStyle(.primary).lineLimit(1)
                Spacer()
                Image(systemName: "paperplane.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.accent)
            }
            HStack(alignment: .top, spacing: 8) {
                Text("$").foregroundStyle(Theme.accent)
                Text(s.command).foregroundStyle(Color(white: 0.88)).lineLimit(3).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .font(.system(size: 13, design: .monospaced))
            .padding(12)
            .background(SwiftUI.Color(uiColor: Theme.terminalBg), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.cardStroke))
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
