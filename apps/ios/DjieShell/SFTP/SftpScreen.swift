import PhotosUI
import QuickLook
import SwiftUI
import UniformTypeIdentifiers

/// Penjelajah file SFTP untuk satu host.
struct SftpScreen: View {
    @Environment(AppModel.self) private var model
    let session: SftpSession

    @State private var importingFiles = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var pickingPhotos = false
    @State private var newFolder = false
    @State private var newName = ""
    @State private var renaming: FileItem?
    @State private var deleting: FileItem?
    @State private var editing: FileItem?
    @State private var preview: URL?
    @State private var sharing: URL?
    @State private var busy: String?

    var body: some View {
        VStack(spacing: 0) {
            switch session.status {
            case .connecting:
                VStack(spacing: 14) {
                    ProgressView().controlSize(.large)
                    Text(L("Menghubungkan ke {}…", session.host.address)).font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let msg):
                EmptyState(symbol: "exclamationmark.triangle.fill", title: L("Gagal terhubung"), text: msg) {
                    Button { Task { await session.connect() } } label: { Label(L("Coba lagi"), systemImage: "arrow.clockwise") }
                        .buttonStyle(PrimaryButtonStyle())
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .connected:
                browser
            }
        }
        .djiePage()
        .navigationTitle(session.host.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .overlay(alignment: .bottom) {
            VStack(spacing: 8) {
                TransfersBar(session: session, share: { sharing = $0 })
                if session.status == .connected {
                    HostQuickActions(host: session.host, current: .sftp, terminalDir: session.path)
                }
            }
            .padding(.bottom, 10)
        }
        .overlay(alignment: .top) { errorBanner }
        .fileImporter(isPresented: $importingFiles, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { uploadFiles(urls) }
        }
        .photosPicker(isPresented: $pickingPhotos, selection: $photoItems, maxSelectionCount: 20, matching: .any(of: [.images, .videos]))
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            uploadPhotos(items)
            photoItems = []
        }
        .alert(L("Folder baru"), isPresented: $newFolder) {
            TextField(L("Nama folder"), text: $newName).textInputAutocapitalization(.never).autocorrectionDisabled()
            Button(L("Batal"), role: .cancel) {}
            Button(L("Buat")) { let n = newName; Task { await session.mkdir(n) } }
        }
        .alert(L("Ganti nama"), isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField(L("Nama baru"), text: $newName).textInputAutocapitalization(.never).autocorrectionDisabled()
            Button(L("Batal"), role: .cancel) { renaming = nil }
            Button(L("Simpan")) { if let item = renaming { let n = newName; Task { await session.rename(item, to: n) } }; renaming = nil }
        }
        .confirmationDialog(L("Hapus “{}”?", deleting?.name ?? ""), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible) {
            Button(L("Hapus"), role: .destructive) { if let item = deleting { Task { await session.delete(item) } }; deleting = nil }
        } message: {
            Text(deleting?.isDir == true ? L("Folder dan seluruh isinya dihapus dari server.") : L("File dihapus dari server."))
        }
        .sheet(item: $editing) { RemoteTextEditor(session: session, item: $0) }
        .sheet(item: Binding(get: { sharing.map(IdentifiedURL.init) }, set: { sharing = $0?.url })) { ShareSheet(items: [$0.url]) }
        .quickLookPreview($preview)
        .task { if session.status == .connecting { await session.connect() } }
    }

    // MARK: Isi

    private var browser: some View {
        VStack(spacing: 0) {
            breadcrumb
            ScrollView {
                LazyVStack(spacing: 0) {
                    if session.path != "/" {
                        Button { Task { await session.up() } } label: {
                            HStack(spacing: 14) {
                                Image(systemName: "arrow.turn.left.up").font(.system(size: 15, weight: .semibold))
                                    .frame(width: 40, height: 40).background(Theme.ink.opacity(0.06), in: RoundedRectangle(cornerRadius: 11))
                                Text("..").font(.body.monospaced()).foregroundStyle(.secondary)
                                Spacer()
                            }
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PressableStyle())
                        Divider().padding(.leading, 68)
                    }
                    ForEach(session.items) { item in
                        row(item)
                        if item.id != session.items.last?.id { Divider().padding(.leading, 68) }
                    }
                    if session.items.isEmpty && !session.loading {
                        Text(L("Folder ini kosong")).font(.subheadline).foregroundStyle(.secondary).padding(.vertical, 40)
                    }
                }
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.cardStroke))
                .padding(.horizontal, 14)
                .padding(.top, 6)
                .padding(.bottom, 140)
            }
            .refreshable { await session.refresh() }
            .overlay { if session.loading && session.items.isEmpty { ProgressView() } }
        }
    }

    private var breadcrumb: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    Button { Task { await session.open(session.home) } } label: {
                        Image(systemName: "house.fill").font(.system(size: 12, weight: .bold))
                            .frame(width: 30, height: 30).background(Theme.accent.opacity(0.15), in: Circle())
                            .foregroundStyle(Theme.accent)
                    }
                    ForEach(Array(session.crumbs.enumerated()), id: \.offset) { i, c in
                        if i > 0 { Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.tertiary) }
                        Button { Task { await session.open(c.path) } } label: {
                            Text(c.name)
                                .font(.system(size: 13, weight: i == session.crumbs.count - 1 ? .bold : .medium, design: .monospaced))
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(i == session.crumbs.count - 1 ? Theme.ink.opacity(0.1) : .clear, in: Capsule())
                                .foregroundStyle(i == session.crumbs.count - 1 ? .primary : .secondary)
                        }
                        .id(i)
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 8)
            }
            .onChange(of: session.path) { _, _ in withAnimation { proxy.scrollTo(session.crumbs.count - 1, anchor: .trailing) } }
            .onAppear { DispatchQueue.main.async { proxy.scrollTo(session.crumbs.count - 1, anchor: .trailing) } }
        }
    }

    private func row(_ item: FileItem) -> some View {
        Button { tap(item) } label: {
            HStack(spacing: 14) {
                Image(systemName: item.symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color(hex: item.tint))
                    .frame(width: 40, height: 40)
                    .background(Color(hex: item.tint).opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay(alignment: .bottomTrailing) {
                        if item.isSymlink {
                            Image(systemName: "arrow.uturn.right.circle.fill").font(.system(size: 12)).foregroundStyle(.secondary)
                                .background(Circle().fill(Theme.bg)).offset(x: 3, y: 3)
                        }
                    }
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.name).font(.system(.body, design: .rounded).weight(.medium)).foregroundStyle(.primary).lineLimit(1)
                    HStack(spacing: 6) {
                        if !item.isDir { Text(ByteCountFormatter.string(fromByteCount: Int64(item.size), countStyle: .file)) }
                        if let d = item.modified { Text(d, format: .dateTime.day().month(.abbreviated).year().hour().minute()) }
                        Text(permString(item.permissions)).font(.caption2.monospaced())
                    }
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                if item.isDir {
                    Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
                } else {
                    Menu { actions(item) } label: {
                        Image(systemName: "ellipsis").font(.system(size: 15, weight: .bold)).foregroundStyle(.secondary)
                            .frame(width: 32, height: 32).contentShape(Rectangle())
                    }
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .contextMenu { actions(item) }
    }

    @ViewBuilder private func actions(_ item: FileItem) -> some View {
        if !item.isDir {
            Button { previewItem(item) } label: { Label(L("Pratinjau"), systemImage: "eye") }
            if item.isText { Button { editing = item } label: { Label(L("Edit"), systemImage: "pencil.line") } }
        }
        Button { session.download(item) { url in sharing = url } } label: {
            Label(item.isDir ? L("Download folder") : L("Download & bagikan"), systemImage: "arrow.down.circle")
        }
        Button { newName = item.name; renaming = item } label: { Label(L("Ganti nama"), systemImage: "character.cursor.ibeam") }
        Button { UIPasteboard.general.string = item.path; model.flash(L("Path disalin")) } label: { Label(L("Salin path"), systemImage: "doc.on.doc") }
        Divider()
        Button(role: .destructive) { deleting = item } label: { Label(L("Hapus"), systemImage: "trash") }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button { importingFiles = true } label: { Label(L("Upload dari Files"), systemImage: "folder") }
                Button { pickingPhotos = true } label: { Label(L("Upload foto / video"), systemImage: "photo.on.rectangle") }
                Divider()
                Button { newName = ""; newFolder = true } label: { Label(L("Folder baru"), systemImage: "folder.badge.plus") }
            } label: { Image(systemName: "plus.circle.fill").font(.system(size: 18)) }
            .disabled(session.status != .connected)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Toggle(isOn: Binding(get: { session.showHidden }, set: { session.showHidden = $0 })) {
                    Label(L("Tampilkan file tersembunyi"), systemImage: "eye")
                }
                Button { Task { await session.refresh() } } label: { Label(L("Muat ulang"), systemImage: "arrow.clockwise") }
                Button { UIPasteboard.general.string = session.path; model.flash(L("Path disalin")) } label: {
                    Label(L("Salin path folder"), systemImage: "doc.on.doc")
                }
            } label: { Image(systemName: "ellipsis.circle") }
            .disabled(session.status != .connected)
        }
    }

    @ViewBuilder private var errorBanner: some View {
        if let e = session.error {
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                Text(e).font(.footnote).lineLimit(3)
                Spacer()
                Button { withAnimation(.djie) { session.error = nil } } label: { Image(systemName: "xmark").font(.caption.bold()) }
            }
            .padding(12)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(.horizontal, 14).padding(.top, 52)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    // MARK: Aksi

    private func tap(_ item: FileItem) {
        if item.isDir { Task { await session.open(item.path) } } else if item.isText && item.size < 2_000_000 { editing = item } else { previewItem(item) }
    }

    private func previewItem(_ item: FileItem) {
        Task {
            do { preview = try await session.fetchForPreview(item) } catch { session.error = error.djieMessage }
        }
    }

    /// File dari Files: salin dulu ke folder sementara app (akses security-scoped hanya sesaat).
    private func uploadFiles(_ urls: [URL]) {
        var copies: [URL] = []
        for url in urls {
            let ok = url.startAccessingSecurityScopedResource()
            defer { if ok { url.stopAccessingSecurityScopedResource() } }
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("upload-\(UUID().uuidString)", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let dst = dir.appendingPathComponent(url.lastPathComponent)
            do { try FileManager.default.copyItem(at: url, to: dst); copies.append(dst) } catch { session.error = error.localizedDescription }
        }
        session.upload(copies, cleanup: true)
    }

    private func uploadPhotos(_ items: [PhotosPickerItem]) {
        Task {
            let stamp = Date().formatted(.verbatim("\(year: .defaultDigits)\(month: .twoDigits)\(day: .twoDigits)_\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased))\(minute: .twoDigits)\(second: .twoDigits)", timeZone: .current, calendar: .current))
            var urls: [URL] = []
            for (i, item) in items.enumerated() {
                guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
                let ext = item.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
                let dir = FileManager.default.temporaryDirectory.appendingPathComponent("upload-\(UUID().uuidString)", isDirectory: true)
                try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let url = dir.appendingPathComponent("IMG_\(stamp)_\(i + 1).\(ext)")
                if (try? data.write(to: url)) != nil { urls.append(url) }
            }
            session.upload(urls, cleanup: true)
        }
    }

    private func permString(_ p: UInt32) -> String {
        let chars = ["r", "w", "x"]
        return (0..<9).map { i in (p >> UInt32(8 - i)) & 1 == 1 ? chars[i % 3] : "-" }.joined()
    }
}

private struct IdentifiedURL: Identifiable {
    let url: URL
    var id: URL { url }
}

/// Lembar bagikan iOS (Simpan ke Files, AirDrop, buka di app lain, …).
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

/// Daftar transfer di bawah layar.
private struct TransfersBar: View {
    let session: SftpSession
    let share: (URL) -> Void
    @State private var expanded = false

    var body: some View {
        if !session.transfers.isEmpty {
            VStack(spacing: 8) {
                HStack {
                    let running = session.transfers.filter { $0.state == .running }.count
                    Label(running > 0 ? L("{} transfer berjalan", running) : L("Transfer selesai"),
                          systemImage: running > 0 ? "arrow.up.arrow.down.circle.fill" : "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(running > 0 ? Theme.accent : Theme.online)
                    Spacer()
                    if running == 0 {
                        Button(L("Bersihkan")) { session.clearFinished() }.font(.footnote.weight(.semibold))
                    }
                    Button { withAnimation(.djie) { expanded.toggle() } } label: {
                        Image(systemName: expanded ? "chevron.down" : "chevron.up").font(.caption.bold())
                    }
                }
                ForEach(expanded ? session.transfers : Array(session.transfers.prefix(2))) { t in row(t) }
            }
            .padding(14)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.cardStroke))
            .shadow(color: .black.opacity(0.25), radius: 16, y: 6)
            .padding(.horizontal, 12).padding(.bottom, 8)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    private func row(_ t: Transfer) -> some View {
        HStack(spacing: 10) {
            Image(systemName: t.kind == .upload ? "arrow.up" : "arrow.down")
                .font(.system(size: 11, weight: .bold))
                .frame(width: 24, height: 24)
                .background(Theme.ink.opacity(0.08), in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(t.name).font(.footnote.weight(.medium)).lineLimit(1)
                    Spacer()
                    Text(status(t)).font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                }
                if t.state == .running {
                    ProgressView(value: t.fraction).tint(Theme.accent)
                }
            }
            switch t.state {
            case .running:
                Button { session.cancel(t) } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
            case .done:
                if let url = t.localURL {
                    Button { share(url) } label: { Image(systemName: "square.and.arrow.up").foregroundStyle(Theme.accent) }
                } else {
                    Image(systemName: "checkmark").foregroundStyle(Theme.online)
                }
            case .failed:
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            case .cancelled:
                Image(systemName: "minus.circle").foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
    }

    private func status(_ t: Transfer) -> String {
        switch t.state {
        case .running:
            let f = ByteCountFormatter()
            return t.total > 0 ? "\(f.string(fromByteCount: Int64(t.done))) / \(f.string(fromByteCount: Int64(t.total)))" : "…"
        case .done: return L("selesai")
        case .failed(let m): return m
        case .cancelled: return L("dibatalkan")
        }
    }
}

/// Editor teks untuk file di server.
private struct RemoteTextEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let session: SftpSession
    let item: FileItem

    @State private var text = ""
    @State private var original = ""
    @State private var loading = true
    @State private var saving = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Group {
                if loading {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let error, original.isEmpty && text.isEmpty {
                    EmptyState(symbol: "doc.badge.ellipsis", title: L("Tidak bisa dibuka"), text: error) { EmptyView() }
                } else {
                    TextEditor(text: $text)
                        .font(.system(size: 13, design: .monospaced))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .scrollContentBackground(.hidden)
                        .padding(.horizontal, 8)
                        .background(SwiftUI.Color(uiColor: Theme.terminalBg))
                        .foregroundStyle(SwiftUI.Color(white: 0.9))
                }
            }
            .navigationTitle(item.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Tutup")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? L("Menyimpan…") : L("Simpan")) { save() }
                        .bold().disabled(text == original || saving || loading)
                }
            }
            .safeAreaInset(edge: .bottom) {
                if let error, !text.isEmpty || !original.isEmpty {
                    Text(error).font(.footnote).foregroundStyle(.red).padding(8).frame(maxWidth: .infinity).background(.regularMaterial)
                }
            }
        }
        .task {
            do {
                let s = try await session.readText(item)
                text = s; original = s
            } catch { self.error = error.djieMessage }
            loading = false
        }
    }

    private func save() {
        saving = true
        Task {
            do {
                try await session.writeText(item, text)
                original = text
                model.flash(L("Tersimpan ke server"))
                await session.refresh()
                dismiss()
            } catch { self.error = error.djieMessage }
            saving = false
        }
    }
}
