import SwiftUI
import UniformTypeIdentifiers

/// Daftar koneksi database (tersimpan di vault, tersinkron dengan desktop).
struct DatabaseView: View {
    @Environment(AppModel.self) private var model
    @State private var editing: DbConnection?
    @State private var picking = false

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: $model.dbRoutes) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    PageHeader(title: "Database", subtitle: model.databases.isEmpty ? nil : L("{} koneksi", model.databases.count)) {
                        CircleIconButton(symbol: "plus", prominent: true) { picking = true }
                    }
                    if model.databases.isEmpty {
                        EmptyState(symbol: "cylinder.split.1x2.fill", title: L("Belum ada koneksi database"),
                                   text: L("MySQL, PostgreSQL, Redis, MongoDB, SQL Server, dan lainnya — langsung atau lewat tunnel SSH.")) {
                            Button { picking = true } label: { Label(L("Tambah koneksi"), systemImage: "plus") }
                                .buttonStyle(PrimaryButtonStyle())
                        }
                        .frame(maxWidth: .infinity).padding(.top, 30)
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 10)], spacing: 10) {
                            ForEach(model.databases) { c in card(c) }
                        }
                    }
                }
                .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 30)
                .animation(.djie, value: model.databases.map(\.id))
            }
            .djiePage()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: UUID.self) { id in
                if let w = model.dbWorkspaces.first(where: { $0.id == id }) { DbScreen(ws: w) }
            }
            .sheet(isPresented: $picking) { PresetPicker { p in picking = false; editing = .blank(p) } }
            .sheet(item: $editing) { DbEditor(original: $0) }
        }
    }

    private func card(_ c: DbConnection) -> some View {
        let p = DbPreset.find(c)
        return HStack(spacing: 14) {
            Text(p.abbr)
                .font(.system(size: 15, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(Color(hex: c.color).gradient, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(c.title).font(.system(.body, design: .rounded).weight(.semibold)).lineLimit(1)
                HStack(spacing: 5) {
                    Text(p.name)
                    if c.engine != .sqlite { Text("· \(c.host):\(c.port)").lineLimit(1) }
                }
                .font(.caption).foregroundStyle(.secondary)
                if let h = model.host(id: c.sshHostId) {
                    Label(L("lewat {}", h.title), systemImage: "lock.shield").font(.caption2).foregroundStyle(Theme.accent)
                }
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
        }
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.cardStroke))
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .onTapGesture { model.openDatabase(c) }
        .contextMenu {
            Button { model.openDatabase(c) } label: { Label(L("Buka"), systemImage: "bolt.fill") }
            Button { editing = c } label: { Label(L("Edit"), systemImage: "pencil") }
            Button(role: .destructive) { withAnimation(.djie) { model.delete(c) } } label: { Label(L("Hapus"), systemImage: "trash") }
        }
    }
}

/// Pilih jenis database.
private struct PresetPicker: View {
    @Environment(\.dismiss) private var dismiss
    let pick: (DbPreset) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                    ForEach(DbPreset.all) { p in
                        Button { pick(p) } label: {
                            HStack(spacing: 10) {
                                Text(p.abbr).font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                                    .frame(width: 36, height: 36)
                                    .background(Color(hex: p.color).gradient, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(p.name).font(.footnote.weight(.semibold)).lineLimit(1)
                                    Text(p.hint).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, minHeight: 64)
                            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.cardStroke))
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
                .padding(16)
            }
            .djiePage()
            .navigationTitle(L("Jenis database"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L("Batal")) { dismiss() } } }
        }
    }
}

/// Tambah / ubah koneksi database.
private struct DbEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let original: DbConnection
    @State private var c: DbConnection
    @State private var port: String
    @State private var importingFile = false
    @State private var error: String?

    init(original: DbConnection) {
        self.original = original
        _c = State(initialValue: original)
        _port = State(initialValue: String(original.port))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(L("Nama (mis. Produksi API)"), text: $c.label)
                    LabeledContent(L("Jenis"), value: DbPreset.find(c).name)
                }
                if c.engine == .sqlite {
                    Section {
                        Button { importingFile = true } label: {
                            Label(c.filePath.isEmpty ? L("Pilih file SQLite…") : (c.filePath as NSString).lastPathComponent, systemImage: "doc")
                        }
                    } footer: { Text(L("File disalin ke folder Djie Shell di iPhone ini (terlihat di app Files).")) }
                } else {
                    Section(L("Server")) {
                        TextField(L("Host"), text: $c.host).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        TextField(L("Port"), text: $port).keyboardType(.numberPad)
                        TextField(L("Username"), text: $c.username).textInputAutocapitalization(.never).autocorrectionDisabled()
                        FormPasswordField(title: L("Password"), text: Binding(get: { c.password ?? "" }, set: { c.password = $0.isEmpty ? nil : $0 }))
                        TextField(c.engine == .redis ? L("Nomor database (0)") : L("Database (opsional)"), text: $c.database)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        Toggle("TLS / SSL", isOn: $c.tls).tint(Theme.accent)
                    }
                    Section {
                        Picker(L("Tunnel SSH"), selection: Binding(get: { c.sshHostId ?? "" }, set: { c.sshHostId = $0.isEmpty ? nil : $0 })) {
                            Text(L("Tidak (langsung)")).tag("")
                            ForEach(model.hosts) { h in Text(h.title).tag(h.id) }
                        }
                    } footer: {
                        Text(L("Lewat tunnel SSH, isi host sebagai alamat database dari sisi server (biasanya 127.0.0.1)."))
                    }
                }
                Section(L("Warna")) {
                    HStack {
                        ForEach(Theme.hostColors, id: \.self) { col in
                            Circle().fill(Color(hex: col)).frame(width: 26, height: 26)
                                .overlay(Circle().strokeBorder(.white, lineWidth: c.color == col ? 2.5 : 0))
                                .onTapGesture { c.color = col }
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
                if let error { Section { Text(error).foregroundStyle(.red).font(.footnote) } }
            }
            .navigationTitle(original.id.isEmpty ? L("Koneksi baru") : L("Edit koneksi"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Batal")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(L("Simpan")) { save() }.bold() }
            }
            .fileImporter(isPresented: $importingFile, allowedContentTypes: [.data, .item]) { result in
                guard case .success(let url) = result else { return }
                let ok = url.startAccessingSecurityScopedResource()
                defer { if ok { url.stopAccessingSecurityScopedResource() } }
                let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Databases", isDirectory: true)
                try? FileManager.default.createDirectory(at: docs, withIntermediateDirectories: true)
                let dst = docs.appendingPathComponent(url.lastPathComponent)
                try? FileManager.default.removeItem(at: dst)
                do {
                    try FileManager.default.copyItem(at: url, to: dst)
                    c.filePath = dst.path
                    if c.label.isEmpty { c.label = url.deletingPathExtension().lastPathComponent }
                } catch { self.error = error.localizedDescription }
            }
        }
    }

    private func save() {
        if c.engine == .sqlite {
            guard !c.filePath.isEmpty else { error = L("Pilih file SQLite dulu"); return }
        } else {
            guard let p = UInt16(port.trimmingCharacters(in: .whitespaces)), p > 0 else { error = L("Port harus angka 1–65535"); return }
            guard !c.host.trimmingCharacters(in: .whitespaces).isEmpty else { error = L("Isi host"); return }
            c.port = p
            c.host = c.host.trimmingCharacters(in: .whitespaces)
        }
        model.save(c)
        dismiss()
    }
}

// MARK: - Satu koneksi terbuka

struct DbScreen: View {
    @Environment(AppModel.self) private var model
    let ws: DbWorkspace
    @State private var mode = 0

    var body: some View {
        VStack(spacing: 0) {
            switch ws.status {
            case .connecting:
                VStack(spacing: 14) {
                    ProgressView().controlSize(.large)
                    Text(L("Menghubungkan ke {}…", ws.conn.title)).font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let msg):
                EmptyState(symbol: "exclamationmark.triangle.fill", title: L("Gagal terhubung"), text: msg) {
                    Button { Task { await model.connect(ws) } } label: { Label(L("Coba lagi"), systemImage: "arrow.clockwise") }
                        .buttonStyle(PrimaryButtonStyle())
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .ready:
                Picker("", selection: $mode) {
                    Text(ws.conn.engine.isSQL ? L("Tabel") : L("Isi")).tag(0)
                    Text(ws.conn.engine.isSQL ? "SQL" : L("Perintah")).tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 14).padding(.vertical, 8)
                if mode == 0 { DbBrowser(ws: ws) } else { DbQuery(ws: ws) }
            }
        }
        .djiePage()
        .navigationTitle(ws.conn.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { if ws.status == .connecting { await model.connect(ws) } }
    }
}

/// Daftar database → tabel.
private struct DbBrowser: View {
    let ws: DbWorkspace
    @State private var showSystem = false

    var body: some View {
        List {
            if let e = ws.error {
                Label(e, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.orange)
            }
            ForEach(ws.userDatabases, id: \.self) { db in dbSection(db) }
            if !ws.systemDatabases.isEmpty {
                Section {
                    DisclosureGroup(L("Database sistem ({})", ws.systemDatabases.count), isExpanded: $showSystem) {
                        ForEach(ws.systemDatabases, id: \.self) { db in
                            NavigationLink { TableList(ws: ws, db: db) } label: { Label(db, systemImage: "cylinder") }
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .overlay { if ws.databases.isEmpty { Text(L("Tidak ada database")).foregroundStyle(.secondary) } }
    }

    private func dbSection(_ db: String) -> some View {
        NavigationLink { TableList(ws: ws, db: db) } label: {
            HStack {
                Image(systemName: "cylinder.fill").foregroundStyle(Color(hex: ws.conn.color))
                Text(db).font(.system(.body, design: .monospaced))
                Spacer()
                if ws.activeDatabase == db { Text(L("aktif")).font(.caption2).foregroundStyle(Theme.accent) }
            }
        }
    }
}

private struct TableList: View {
    let ws: DbWorkspace
    let db: String
    @State private var query = ""

    private var tables: [DbTable] {
        let all = ws.tables[db] ?? []
        return query.isEmpty ? all : all.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        List {
            ForEach(tables, id: \.name) { t in
                NavigationLink { TableData(ws: ws, db: db, table: t) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: t.isView ? "eye" : "tablecells").foregroundStyle(t.isView ? Theme.accent3 : Theme.accent2)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t.name).font(.system(.subheadline, design: .monospaced))
                            HStack(spacing: 8) {
                                if let r = t.rows { Text(L("{} baris", r)) }
                                if let s = t.sizeBytes { Text(Fmt.bytes(s)) }
                            }
                            .font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .djiePage()
        .searchable(text: $query, prompt: L("Cari tabel"))
        .navigationTitle(db)
        .navigationBarTitleDisplayMode(.inline)
        .overlay {
            if ws.loading && ws.tables[db] == nil { ProgressView() }
            else if ws.tables[db]?.isEmpty == true { Text(L("Belum ada tabel")).foregroundStyle(.secondary) }
        }
        .task { if ws.tables[db] == nil { await ws.loadTables(db) } }
        .refreshable { await ws.loadTables(db) }
    }
}

/// Data satu tabel, per halaman, dengan pencarian di semua kolom.
private struct TableData: View {
    let ws: DbWorkspace
    let db: String
    let table: DbTable

    var body: some View {
        VStack(spacing: 8) {
            if ws.conn.engine.isSQL {
                HStack {
                    SearchBar(text: Binding(get: { ws.search }, set: { ws.search = $0 }))
                        .onSubmit { ws.offset = 0; Task { await ws.loadPage() } }
                    if !ws.search.isEmpty {
                        Button(L("Cari")) { ws.offset = 0; Task { await ws.loadPage() } }.font(.subheadline.weight(.semibold))
                    }
                }
                .padding(.horizontal, 14)
            }
            if let e = ws.error {
                Label(e, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.orange).padding(.horizontal, 14)
            }
            if let r = ws.page, ws.table?.name == table.name {
                ResultGrid(result: r)
                HStack {
                    Button { Task { await ws.prev() } } label: { Image(systemName: "chevron.left") }.disabled(ws.offset == 0)
                    Spacer()
                    Text(pageLabel(r)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    Spacer()
                    Button { Task { await ws.next() } } label: { Image(systemName: "chevron.right") }
                        .disabled(r.rows.count < Int(ws.pageSize))
                }
                .padding(.horizontal, 20).padding(.bottom, 10)
            } else {
                ProgressView().frame(maxHeight: .infinity)
            }
        }
        .djiePage()
        .navigationTitle(table.name)
        .navigationBarTitleDisplayMode(.inline)
        .task { if ws.table?.name != table.name { await ws.openTable(table, in: db) } }
    }

    private func pageLabel(_ r: QueryResult) -> String {
        let from = ws.offset + (r.rows.isEmpty ? 0 : 1), to = ws.offset + UInt64(r.rows.count)
        if let t = ws.totalRows, ws.search.isEmpty { return L("{}–{} dari {}", from, to, t) }
        return "\(from)–\(to)"
    }
}

/// Editor query + hasil.
private struct DbQuery: View {
    let ws: DbWorkspace
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 8) {
            TextEditor(text: Binding(get: { ws.query }, set: { ws.query = $0 }))
                .font(.system(size: 13, design: .monospaced))
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(height: 130)
                .background(SwiftUI.Color(uiColor: Theme.terminalBg), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .foregroundStyle(SwiftUI.Color(white: 0.9))
                .focused($focused)
                .padding(.horizontal, 14)
            HStack {
                if !ws.history.isEmpty {
                    Menu {
                        ForEach(ws.history, id: \.self) { h in Button(h) { ws.query = h } }
                    } label: { Label(L("Riwayat"), systemImage: "clock.arrow.circlepath").font(.footnote) }
                }
                Spacer()
                Button {
                    focused = false
                    Task { await ws.run() }
                } label: {
                    HStack(spacing: 6) {
                        if ws.loading { ProgressView().tint(.black) } else { Image(systemName: "play.fill") }
                        Text(L("Jalankan"))
                    }
                    .padding(.horizontal, 6)
                }
                .buttonStyle(PrimaryButtonStyle(height: 40))
                .frame(width: 150)
                .disabled(ws.loading)
            }
            .padding(.horizontal, 14)
            if let e = ws.error {
                Label(e, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14)
            }
            if let r = ws.result {
                HStack(spacing: 10) {
                    if !r.columns.isEmpty { Text(L("{} baris", r.rows.count)) }
                    if let a = r.affected { Text(L("{} baris terpengaruh", a)) }
                    Text("\(r.elapsedMs) ms")
                    if r.truncated { Text(L("dipotong")).foregroundStyle(.orange) }
                    Spacer()
                }
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                .padding(.horizontal, 16)
                if !r.columns.isEmpty { ResultGrid(result: r) }
            }
            Spacer(minLength: 0)
        }
    }
}

/// Tabel hasil: geser ke kanan/kiri & atas/bawah; ketuk sel untuk melihat / menyalin isinya.
struct ResultGrid: View {
    let result: QueryResult
    @State private var cell: CellValue?

    private let width: CGFloat = 150

    var body: some View {
        ScrollView([.horizontal, .vertical]) {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                Section {
                    ForEach(Array(result.rows.enumerated()), id: \.offset) { i, row in
                        HStack(spacing: 0) {
                            ForEach(Array(row.enumerated()), id: \.offset) { j, v in
                                Text(v ?? "NULL")
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(v == nil ? .tertiary : .primary)
                                    .lineLimit(1)
                                    .frame(width: width, alignment: .leading)
                                    .padding(.horizontal, 8).padding(.vertical, 7)
                                    .contentShape(Rectangle())
                                    .onTapGesture { cell = CellValue(column: result.columns.indices.contains(j) ? result.columns[j] : "", value: v) }
                            }
                        }
                        .background(i % 2 == 0 ? Theme.ink.opacity(0.03) : .clear)
                    }
                } header: {
                    HStack(spacing: 0) {
                        ForEach(result.columns, id: \.self) { c in
                            Text(c).font(.system(size: 12, weight: .bold, design: .monospaced)).lineLimit(1)
                                .frame(width: width, alignment: .leading)
                                .padding(.horizontal, 8).padding(.vertical, 8)
                        }
                    }
                    .background(.regularMaterial)
                }
            }
        }
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.cardStroke))
        .padding(.horizontal, 14)
        .sheet(item: $cell) { c in
            NavigationStack {
                ScrollView {
                    Text(c.value ?? "NULL").font(.system(size: 13, design: .monospaced)).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading).padding()
                }
                .navigationTitle(c.column).navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button { UIPasteboard.general.string = c.value ?? "" } label: { Image(systemName: "doc.on.doc") }
                    }
                }
            }
            .presentationDetents([.medium, .large])
        }
    }

    struct CellValue: Identifiable {
        let id = UUID()
        let column: String
        let value: String?
    }
}
