//! Database ala phpMyAdmin: koneksi tersimpan (PostgreSQL, MySQL/MariaDB, SQL Server, SQLite, Redis,
//! MongoDB, ClickHouse & turunannya), langsung atau lewat tunnel SSH; daftar tabel, data per halaman
//! dengan pencarian, editor SQL, ekspor CSV, serta backup & restore (.gz). Semua lewat DbSession core.

use std::cell::{Cell, RefCell};
use std::rc::Rc;
use std::sync::Arc;
use std::sync::atomic::Ordering;
use std::time::Duration;

use adw::prelude::*;
use djie_core::{DbConnection, DbEngine, DbFilter, DbSession, DbTable, QueryResult, TransferProgress};
use gtk::{gio, glib};

use crate::ctx::{self, Ctx};
use crate::sftp::Progress;
use crate::{config, page, rt, theme, widgets};

pub struct Preset {
    pub name: &'static str,
    pub engine: DbEngine,
    pub port: u16,
    pub tls: bool,
    pub color: &'static str,
    pub abbr: &'static str,
}

const PRESETS: [Preset; 23] = [
    Preset { name: "PostgreSQL", engine: DbEngine::Postgres, port: 5432, tls: false, color: "#336791", abbr: "PG" },
    Preset { name: "MySQL", engine: DbEngine::Mysql, port: 3306, tls: false, color: "#00758F", abbr: "My" },
    Preset { name: "MariaDB", engine: DbEngine::Mariadb, port: 3306, tls: false, color: "#C0765A", abbr: "Ma" },
    Preset { name: "SQL Server", engine: DbEngine::Sqlserver, port: 1433, tls: false, color: "#CC2927", abbr: "MS" },
    Preset { name: "SQLite", engine: DbEngine::Sqlite, port: 0, tls: false, color: "#0F80CC", abbr: "SL" },
    Preset { name: "Redis", engine: DbEngine::Redis, port: 6379, tls: false, color: "#DC382D", abbr: "Rd" },
    Preset { name: "MongoDB", engine: DbEngine::Mongodb, port: 27017, tls: false, color: "#47A248", abbr: "Mg" },
    Preset { name: "ClickHouse", engine: DbEngine::Clickhouse, port: 8123, tls: false, color: "#E8B500", abbr: "CH" },
    Preset { name: "CockroachDB", engine: DbEngine::Postgres, port: 26257, tls: true, color: "#6933FF", abbr: "Cr" },
    Preset { name: "TimescaleDB", engine: DbEngine::Postgres, port: 5432, tls: false, color: "#FDB515", abbr: "Ts" },
    Preset { name: "YugabyteDB", engine: DbEngine::Postgres, port: 5433, tls: false, color: "#FF6E42", abbr: "Yb" },
    Preset { name: "Supabase", engine: DbEngine::Postgres, port: 5432, tls: true, color: "#3ECF8E", abbr: "Sb" },
    Preset { name: "Neon", engine: DbEngine::Postgres, port: 5432, tls: true, color: "#00E599", abbr: "Ne" },
    Preset { name: "Amazon RDS PostgreSQL", engine: DbEngine::Postgres, port: 5432, tls: true, color: "#FF9900", abbr: "RP" },
    Preset { name: "Amazon Aurora MySQL", engine: DbEngine::Mysql, port: 3306, tls: true, color: "#FF9900", abbr: "RM" },
    Preset { name: "TiDB", engine: DbEngine::Mysql, port: 4000, tls: false, color: "#E30C34", abbr: "Ti" },
    Preset { name: "PlanetScale", engine: DbEngine::Mysql, port: 3306, tls: true, color: "#111111", abbr: "PS" },
    Preset { name: "Percona Server", engine: DbEngine::Mysql, port: 3306, tls: false, color: "#E4512B", abbr: "Pc" },
    Preset { name: "Azure SQL", engine: DbEngine::Sqlserver, port: 1433, tls: true, color: "#0078D4", abbr: "Az" },
    Preset { name: "Valkey", engine: DbEngine::Redis, port: 6379, tls: false, color: "#6983FF", abbr: "Vk" },
    Preset { name: "Dragonfly", engine: DbEngine::Redis, port: 6379, tls: false, color: "#8B5CF6", abbr: "Df" },
    Preset { name: "Upstash Redis", engine: DbEngine::Redis, port: 6379, tls: true, color: "#00E9A3", abbr: "Up" },
    Preset { name: "MongoDB Atlas", engine: DbEngine::Mongodb, port: 27017, tls: true, color: "#00684A", abbr: "At" },
];

fn preset_for(c: &DbConnection) -> &'static Preset {
    PRESETS
        .iter()
        .find(|p| p.color.eq_ignore_ascii_case(&c.color) && p.engine == c.engine)
        .or_else(|| PRESETS.iter().find(|p| p.engine == c.engine))
        .unwrap_or(&PRESETS[0])
}

fn is_sql(e: DbEngine) -> bool {
    !matches!(e, DbEngine::Redis | DbEngine::Mongodb)
}

fn placeholder_query(e: DbEngine) -> &'static str {
    match e {
        DbEngine::Redis => "GET key\nHGETALL user:1",
        DbEngine::Mongodb => "db.users.find({\"aktif\": true})",
        DbEngine::Sqlserver => "SELECT TOP 100 * FROM dbo.users",
        _ => "SELECT * FROM users LIMIT 100;",
    }
}

fn title(c: &DbConnection) -> String {
    if !c.label.trim().is_empty() {
        c.label.clone()
    } else if c.engine == DbEngine::Sqlite {
        std::path::Path::new(&c.file_path).file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_default()
    } else {
        c.host.clone()
    }
}

fn err_text(e: impl std::fmt::Display) -> String {
    crate::i18n::msg(&e.to_string())
}

fn ssh_targets(ctx: &Ctx, c: &DbConnection) -> (Option<djie_core::SshTarget>, Option<djie_core::SshTarget>) {
    match c.ssh_host_id.as_ref().and_then(|id| ctx.host(id)) {
        Some(h) => {
            let (j, t) = ctx.targets(&h);
            (j, Some(t))
        }
        None => (None, None),
    }
}

// ---- Halaman daftar koneksi ----

pub fn build(ctx: &Ctx) -> gtk::Widget {
    let add = gtk::Button::builder().build();
    add.set_child(Some(&adw::ButtonContent::builder().icon_name("list-add-symbolic").label(tr!("Koneksi Baru")).build()));
    add.add_css_class("suggested-action");
    let c = ctx.clone();
    add.connect_clicked(move |_| editor(&c, None));
    let (root, body) = page::scaffold("Database", &tr!("PostgreSQL, MySQL, MariaDB, SQL Server, SQLite, Redis, MongoDB, ClickHouse & lainnya"), &[add.upcast()]);
    let c = ctx.clone();
    ctx.on_change(move || render_list(&c, &body));
    root
}

fn render_list(ctx: &Ctx, body: &gtk::Box) {
    page::clear(body);
    let conns = ctx.vault().map(|v| v.databases()).unwrap_or_default();
    if conns.is_empty() {
        body.append(
            &adw::StatusPage::builder()
                .icon_name("drive-multidisk-symbolic")
                .title(tr!("Belum ada koneksi database"))
                .description(tr!("Sambungkan langsung, atau lewat tunnel SSH ke database yang hanya bisa diakses dari dalam server."))
                .vexpand(true)
                .build(),
        );
        return;
    }
    let list = gtk::ListBox::new();
    list.add_css_class("boxed-list");
    list.set_selection_mode(gtk::SelectionMode::None);
    for c in conns {
        let p = preset_for(&c);
        let addr = if c.engine == DbEngine::Sqlite {
            c.file_path.clone()
        } else {
            let mut a = format!("{}{}:{}", if c.username.is_empty() { String::new() } else { format!("{}@", c.username) }, c.host, c.port);
            if !c.database.is_empty() {
                a.push_str(&format!("/{}", c.database));
            }
            a
        };
        let mut sub = format!("{} · {}", p.name, if ctx.hide_addresses.get() { "••••••••".into() } else { addr });
        if let Some(h) = c.ssh_host_id.as_ref().and_then(|id| ctx.host(id)) {
            sub.push_str(&format!(" · {}", tr!("Lewat {}", ctx::host_title(&h))));
        }
        let row = adw::ActionRow::builder().title(glib::markup_escape_text(&title(&c))).subtitle(glib::markup_escape_text(&sub)).activatable(true).build();
        row.add_prefix(&abbr_tile(p));
        {
            let (ctx, c) = (ctx.clone(), c.clone());
            row.connect_activated(move |_| open(&ctx, &c));
        }
        let menu = gtk::MenuButton::builder().icon_name("view-more-symbolic").valign(gtk::Align::Center).build();
        menu.add_css_class("flat");
        let pop_box = gtk::Box::new(gtk::Orientation::Vertical, 2);
        let pop = gtk::Popover::builder().child(&pop_box).build();
        menu.set_popover(Some(&pop));
        let mut items: Vec<(&str, String)> = vec![("open", tr!("Buka")), ("edit", tr!("Edit"))];
        if djie_core::backup_supported(c.engine) {
            items.push(("backup", tr!("Backup sekarang")));
            items.push(("restore", tr!("Pulihkan")));
        }
        items.push(("delete", tr!("Hapus")));
        for (act, label) in items {
            let b = gtk::Button::with_label(&label);
            b.add_css_class("flat");
            if act == "delete" {
                b.add_css_class("error");
            }
            let (ctx, c, pop) = (ctx.clone(), c.clone(), pop.clone());
            b.connect_clicked(move |_| {
                pop.popdown();
                match act {
                    "open" => open(&ctx, &c),
                    "edit" => editor(&ctx, Some(c.clone())),
                    "backup" => backup(&ctx, &c),
                    "restore" => restore(&ctx, &c),
                    _ => {
                        if let Some(v) = ctx.vault() {
                            match v.delete_database(c.id.clone()) {
                                Ok(()) => ctx.changed(),
                                Err(e) => ctx.error(e),
                            }
                        }
                    }
                }
            });
            pop_box.append(&b);
        }
        row.add_suffix(&menu);
        list.append(&row);
    }
    body.append(&list);
}

fn abbr_tile(p: &Preset) -> gtk::Overlay {
    let o = theme::color_tile(p.color, "", 36);
    let l = gtk::Label::new(Some(p.abbr));
    l.add_css_class("djie-abbr");
    o.add_overlay(&l);
    o
}

// ---- Editor koneksi ----

fn editor(ctx: &Ctx, existing: Option<DbConnection>) {
    let is_new = existing.is_none();
    let c = existing.unwrap_or(DbConnection {
        id: String::new(),
        label: String::new(),
        engine: DbEngine::Postgres,
        host: "127.0.0.1".into(),
        port: 5432,
        username: String::new(),
        password: None,
        database: String::new(),
        file_path: String::new(),
        tls: false,
        ssh_host_id: None,
        color: PRESETS[0].color.into(),
        updated_at: 0,
        deleted: false,
    });
    let dialog = adw::Dialog::builder().title(if is_new { tr!("Koneksi Baru") } else { tr!("Edit koneksi") }).content_width(560).content_height(680).build();
    let pg = adw::PreferencesPage::new();
    let g = adw::PreferencesGroup::new();
    let names: Vec<&str> = PRESETS.iter().map(|p| p.name).collect();
    let kind = adw::ComboRow::builder().title(tr!("Jenis")).model(&gtk::StringList::new(&names)).build();
    kind.set_selected(PRESETS.iter().position(|p| std::ptr::eq(p, preset_for(&c))).unwrap_or(0) as u32);
    let label = adw::EntryRow::builder().title(tr!("Nama (mis. DB produksi)")).text(&c.label).build();
    let host = adw::EntryRow::builder().title(tr!("Host")).text(&c.host).build();
    let port = adw::SpinRow::with_range(0.0, 65535.0, 1.0);
    port.set_title(&tr!("Port"));
    port.set_value(c.port as f64);
    let user = adw::EntryRow::builder().title(tr!("Username")).text(&c.username).build();
    let pass = adw::PasswordEntryRow::builder().title(tr!("Password")).text(c.password.as_deref().unwrap_or("")).build();
    let db = adw::EntryRow::builder().title(tr!("Database (opsional)")).text(&c.database).build();
    let file = adw::EntryRow::builder().title(tr!("Path file .sqlite / .db")).text(&c.file_path).build();
    let pick = gtk::Button::builder().icon_name("document-open-symbolic").tooltip_text(tr!("Pilih…")).valign(gtk::Align::Center).build();
    pick.add_css_class("flat");
    file.add_suffix(&pick);
    let tls = adw::SwitchRow::builder().title(tr!("Pakai SSL/TLS")).active(c.tls).build();
    for w in [kind.clone().upcast::<gtk::Widget>(), label.clone().upcast(), host.clone().upcast(), port.clone().upcast(), user.clone().upcast(), pass.clone().upcast(), db.clone().upcast(), file.clone().upcast(), tls.clone().upcast()] {
        g.add(&w);
    }
    pg.add(&g);

    let g2 = adw::PreferencesGroup::builder().title(tr!("Tunnel SSH")).build();
    let hosts = ctx.hosts();
    let mut hn = vec![tr!("Tanpa tunnel — koneksi langsung")];
    hn.extend(hosts.iter().map(ctx::host_title));
    let hr: Vec<&str> = hn.iter().map(String::as_str).collect();
    let ssh = adw::ComboRow::builder().title(tr!("Server")).model(&gtk::StringList::new(&hr)).build();
    ssh.set_selected(c.ssh_host_id.as_ref().and_then(|id| hosts.iter().position(|h| &h.id == id)).map(|i| i as u32 + 1).unwrap_or(0));
    g2.add(&ssh);
    pg.add(&g2);

    let test_label = widgets::hint("");
    test_label.set_wrap(true);
    let g3 = adw::PreferencesGroup::new();
    let test = gtk::Button::with_label(&tr!("Tes koneksi"));
    test.add_css_class("pill");
    test.set_halign(gtk::Align::Center);
    g3.add(&test);
    g3.add(&test_label);
    pg.add(&g3);

    let sync = {
        let (kind, host, port, user, pass, db, file, tls, g2, ssh) = (kind.clone(), host.clone(), port.clone(), user.clone(), pass.clone(), db.clone(), file.clone(), tls.clone(), g2.clone(), ssh.clone());
        move |changed: bool| {
            let p = &PRESETS[kind.selected() as usize];
            let lite = p.engine == DbEngine::Sqlite;
            for w in [host.clone().upcast::<gtk::Widget>(), port.clone().upcast(), user.clone().upcast(), pass.clone().upcast(), db.clone().upcast(), tls.clone().upcast(), g2.clone().upcast()] {
                w.set_visible(!lite);
            }
            file.set_visible(lite);
            db.set_title(&if p.engine == DbEngine::Redis { tr!("Nomor database (0–15)") } else { tr!("Database (opsional)") });
            host.set_title(&if p.engine == DbEngine::Mongodb { tr!("Host atau URI mongodb+srv://…") } else { tr!("Host") });
            if changed {
                port.set_value(p.port as f64);
                tls.set_active(p.tls);
            }
            g2.set_description(Some(&if ssh.selected() > 0 { tr!("Host & port di atas dilihat dari sisi server SSH, biasanya 127.0.0.1.") } else { String::new() }));
        }
    };
    sync(false);
    {
        let s = sync.clone();
        kind.connect_selected_notify(move |_| s(true));
        let s = sync.clone();
        ssh.connect_selected_notify(move |_| s(false));
    }
    {
        let (ctx, file) = (ctx.clone(), file.clone());
        pick.connect_clicked(move |_| {
            let fd = gtk::FileDialog::builder().modal(true).build();
            let f = file.clone();
            fd.open(Some(&ctx.window), gio::Cancellable::NONE, move |r| {
                if let Some(p) = r.ok().and_then(|f| f.path()) {
                    f.set_text(&p.to_string_lossy());
                }
            });
        });
    }
    let collect = {
        let base = c.clone();
        let hosts = hosts.clone();
        move || -> DbConnection {
            let p = &PRESETS[kind.selected() as usize];
            let mut c = base.clone();
            c.engine = p.engine;
            c.color = p.color.into();
            c.label = label.text().trim().to_string();
            c.host = host.text().trim().to_string();
            c.port = port.value() as u16;
            c.username = user.text().trim().to_string();
            c.password = Some(pass.text().to_string()).filter(|s| !s.is_empty());
            c.database = db.text().trim().to_string();
            c.file_path = file.text().trim().to_string();
            c.tls = tls.is_active();
            c.ssh_host_id = (ssh.selected() as usize).checked_sub(1).and_then(|i| hosts.get(i)).map(|h| h.id.clone());
            c
        }
    };
    let collect = Rc::new(collect);
    {
        let (ctx, collect, tl) = (ctx.clone(), collect.clone(), test_label.clone());
        test.connect_clicked(move |b| {
            let conn = collect();
            let (jump, ssh) = ssh_targets(&ctx, &conn);
            tl.set_label(&tr!("Menyambung ke {}…", title(&conn)));
            b.set_sensitive(false);
            let (tl, b) = (tl.clone(), b.clone());
            glib::spawn_future_local(async move {
                let res = rt::run(async move {
                    let s = DbSession::connect_via(conn, jump, ssh).await?;
                    s.tables().await.map(|t| t.len())
                })
                .await;
                b.set_sensitive(true);
                tl.set_label(&match res {
                    Ok(n) => tr!("Berhasil tersambung — {} tabel/koleksi/key ditemukan", n),
                    Err(e) => format!("{} — {}", tr!("Gagal tersambung"), err_text(e)),
                });
            });
        });
    }

    let header = adw::HeaderBar::new();
    let save = gtk::Button::with_label(&tr!("Simpan"));
    let save_open = gtk::Button::with_label(&tr!("Simpan & Buka"));
    save_open.add_css_class("suggested-action");
    header.pack_start(&save);
    header.pack_end(&save_open);
    for (b, open_after) in [(save, false), (save_open, true)] {
        let (ctx, collect, dialog) = (ctx.clone(), collect.clone(), dialog.clone());
        b.connect_clicked(move |_| {
            let Some(v) = ctx.vault() else { return };
            match v.upsert_database(collect()) {
                Ok(saved) => {
                    dialog.close();
                    ctx.changed();
                    if open_after {
                        open(&ctx, &saved);
                    }
                }
                Err(e) => ctx.error(e),
            }
        });
    }
    let view = adw::ToolbarView::new();
    view.add_top_bar(&header);
    view.set_content(Some(&pg));
    dialog.set_child(Some(&view));
    dialog.present(Some(&ctx.window));
}

// ---- Backup & restore ----

fn run_with_progress<F, Fut>(ctx: &Ctx, title_text: String, work: F, done: impl Fn(Result<String, String>) + 'static)
where
    F: FnOnce(Arc<dyn TransferProgress>) -> Fut + 'static,
    Fut: std::future::Future<Output = Result<String, djie_core::CoreError>> + Send + 'static,
{
    let progress = Arc::new(Progress::default());
    let dialog = adw::AlertDialog::new(Some(&title_text), None);
    let bar = gtk::ProgressBar::builder().show_text(true).build();
    let label = widgets::hint("");
    let b = gtk::Box::new(gtk::Orientation::Vertical, 8);
    b.append(&bar);
    b.append(&label);
    dialog.set_extra_child(Some(&b));
    dialog.add_response("cancel", &tr!("Batalkan"));
    {
        let p = progress.clone();
        dialog.connect_response(None, move |_, r| {
            if r == "cancel" {
                p.cancel.store(true, Ordering::Relaxed);
            }
        });
    }
    dialog.set_can_close(false);
    dialog.present(Some(&ctx.window));
    {
        let (p, bar, label) = (progress.clone(), bar.clone(), label.clone());
        glib::timeout_add_local(Duration::from_millis(250), move || {
            if p.finished.load(Ordering::Relaxed) {
                return glib::ControlFlow::Break;
            }
            let (done, total, file) = p.state.lock().map(|s| s.clone()).unwrap_or_default();
            if total > 0 {
                bar.set_fraction((done as f64 / total as f64).clamp(0.0, 1.0));
                bar.set_text(Some(&format!("{} / {}", widgets::bytes(done), widgets::bytes(total))));
            } else {
                bar.pulse();
                bar.set_text(Some(&widgets::bytes(done)));
            }
            label.set_label(&file);
            glib::ControlFlow::Continue
        });
    }
    let p: Arc<dyn TransferProgress> = progress.clone();
    let fut = work(p);
    glib::spawn_future_local(async move {
        let res = rt::run(fut).await;
        progress.finished.store(true, Ordering::Relaxed);
        dialog.set_can_close(true);
        dialog.close();
        done(res.map_err(err_text));
    });
}

fn backup(ctx: &Ctx, c: &DbConnection) {
    let ext = djie_core::backup_extension(c.engine);
    let stamp = glib::DateTime::now_local().ok().and_then(|d| d.format("%Y%m%d-%H%M").ok()).map(|s| s.to_string()).unwrap_or_default();
    let safe: String = title(c).chars().map(|ch| if ch.is_alphanumeric() || ch == '-' { ch } else { '_' }).collect();
    let fd = gtk::FileDialog::builder().title(tr!("Backup · {}", title(c))).modal(true).initial_name(format!("{safe}-{stamp}{ext}")).build();
    fd.set_initial_folder(Some(&gio::File::for_path(config::home())));
    let (ctx2, c) = (ctx.clone(), c.clone());
    fd.save(Some(&ctx.window), gio::Cancellable::NONE, move |r| {
        let Some(path) = r.ok().and_then(|f| f.path()) else { return };
        let dest = path.to_string_lossy().into_owned();
        let (jump, ssh) = ssh_targets(&ctx2, &c);
        let _ = jump; // dump dijalankan di server SSH; jump host belum didukung untuk backup
        let (conn, name) = (c.clone(), title(&c));
        let c3 = ctx2.clone();
        run_with_progress(
            &ctx2,
            tr!("Membuat backup…"),
            move |p| async move {
                let r = djie_core::backup_database(conn, ssh, dest, vec![], p).await?;
                Ok(tr!("Backup {} selesai · {}", name, widgets::bytes(r.bytes)) + &format!(" · {}", r.path))
            },
            move |res| match res {
                Ok(m) => c3.toast(&m),
                Err(e) => c3.toast(&tr!("Backup {} gagal: {}", title(&c), e)),
            },
        );
    });
}

fn restore(ctx: &Ctx, c: &DbConnection) {
    let fd = gtk::FileDialog::builder().modal(true).build();
    fd.set_initial_folder(Some(&gio::File::for_path(config::home())));
    let (ctx2, c) = (ctx.clone(), c.clone());
    fd.open(Some(&ctx.window), gio::Cancellable::NONE, move |r| {
        let Some(path) = r.ok().and_then(|f| f.path()) else { return };
        let src = path.to_string_lossy().into_owned();
        let file_name = path.file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_default();
        let d = adw::AlertDialog::new(
            Some(&tr!("Pulihkan {} dari backup ini?", title(&c))),
            Some(&tr!("{}\n\nTabel di database akan dihapus & dibuat ulang sesuai isi backup. Data yang belum ada di backup akan hilang. Sebaiknya buat backup baru dulu.", file_name)),
        );
        d.add_responses(&[("cancel", &tr!("Batal")), ("restore", &tr!("Pulihkan (timpa data)"))]);
        d.set_response_appearance("restore", adw::ResponseAppearance::Destructive);
        let (ctx3, c2) = (ctx2.clone(), c.clone());
        d.connect_response(None, move |_, r| {
            if r != "restore" {
                return;
            }
            let (_, ssh) = ssh_targets(&ctx3, &c2);
            let (conn, src, name, file) = (c2.clone(), src.clone(), title(&c2), file_name.clone());
            let c4 = ctx3.clone();
            run_with_progress(
                &ctx3,
                tr!("Memulihkan {}…", name.clone()),
                move |p| async move {
                    djie_core::restore_database(conn, ssh, src, vec![], p).await?;
                    Ok(tr!("{} dipulihkan dari {}", name, file))
                },
                move |res| match res {
                    Ok(m) => c4.toast(&m),
                    Err(e) => c4.toast(&tr!("Restore gagal: {}", e)),
                },
            );
        });
        d.present(Some(&ctx2.window));
    });
}

// ---- Workspace (tab) ----

const PAGE: u32 = 100;

struct Work {
    ctx: std::rc::Weak<crate::ctx::App>,
    conn: DbConnection,
    session: RefCell<Option<Arc<DbSession>>>,
    tables: RefCell<Vec<DbTable>>,
    table_list: gtk::ListBox,
    table_filter: gtk::SearchEntry,
    db_select: gtk::DropDown,
    databases: RefCell<Vec<String>>,
    current: RefCell<Option<DbTable>>,
    /// Kolom tabel yang sedang dibuka (untuk pencarian semua kolom).
    columns: RefCell<Vec<String>>,
    offset: Cell<u64>,
    total: Cell<Option<u64>>,
    data_grid: ResultGrid,
    data_status: gtk::Label,
    data_search: gtk::SearchEntry,
    sql: gtk::TextView,
    sql_grid: ResultGrid,
    sql_status: gtk::Label,
    views: adw::ViewStack,
}

pub fn open(ctx: &Ctx, conn: &DbConnection) {
    let root = gtk::Box::new(gtk::Orientation::Vertical, 0);
    let stack = gtk::Stack::builder().transition_type(gtk::StackTransitionType::Crossfade).vexpand(true).build();
    let loading = gtk::Box::new(gtk::Orientation::Vertical, 12);
    loading.set_valign(gtk::Align::Center);
    loading.append(&gtk::Spinner::builder().spinning(true).width_request(24).height_request(24).build());
    loading.append(&widgets::hint(&tr!("Menyambung ke {}…", title(conn))));
    stack.add_named(&loading, Some("loading"));
    let failed = adw::StatusPage::builder().icon_name("dialog-warning-symbolic").title(tr!("Gagal tersambung")).build();
    let retry = gtk::Button::with_label(&tr!("Coba lagi"));
    retry.add_css_class("pill");
    retry.set_halign(gtk::Align::Center);
    failed.set_child(Some(&retry));
    stack.add_named(&failed, Some("failed"));

    let views = adw::ViewStack::new();
    let me = Rc::new(Work {
        ctx: Rc::downgrade(ctx),
        conn: conn.clone(),
        session: RefCell::new(None),
        tables: RefCell::new(Vec::new()),
        table_list: gtk::ListBox::new(),
        table_filter: gtk::SearchEntry::builder().placeholder_text(tr!("Cari tabel…")).build(),
        db_select: gtk::DropDown::from_strings(&[]),
        databases: RefCell::new(Vec::new()),
        current: RefCell::new(None),
        columns: RefCell::new(Vec::new()),
        offset: Cell::new(0),
        total: Cell::new(None),
        data_grid: ResultGrid::new(),
        data_status: widgets::hint(""),
        data_search: gtk::SearchEntry::builder().placeholder_text(tr!("Cari di tabel ini (semua kolom)")).hexpand(true).build(),
        sql: gtk::TextView::builder().monospace(true).top_margin(8).bottom_margin(8).left_margin(10).right_margin(10).wrap_mode(gtk::WrapMode::WordChar).build(),
        sql_grid: ResultGrid::new(),
        sql_status: widgets::hint(&tr!("Tulis query lalu tekan Jalankan")),
        views: views.clone(),
    });

    // ---- Panel kiri: database + tabel ----
    let left = gtk::Box::new(gtk::Orientation::Vertical, 8);
    left.set_width_request(240);
    // Anak dengan hexpand ikut melebarkan panel; panel tabel tetap sempit
    left.set_hexpand(false);
    left.set_margin_top(12);
    left.set_margin_start(12);
    left.set_margin_bottom(12);
    let head = gtk::Box::new(gtk::Orientation::Horizontal, 8);
    head.append(&abbr_tile(preset_for(conn)));
    let n = gtk::Label::builder().label(title(conn)).xalign(0.0).hexpand(true).ellipsize(gtk::pango::EllipsizeMode::End).build();
    n.add_css_class("heading");
    head.append(&n);
    left.append(&head);
    me.db_select.set_visible(false);
    left.append(&me.db_select);
    left.append(&me.table_filter);
    me.table_list.add_css_class("navigation-sidebar");
    left.append(&gtk::ScrolledWindow::builder().vexpand(true).hscrollbar_policy(gtk::PolicyType::Never).child(&me.table_list).build());

    // ---- Data ----
    let data = gtk::Box::new(gtk::Orientation::Vertical, 8);
    data.set_margin_top(8);
    data.set_margin_start(12);
    data.set_margin_end(12);
    data.set_margin_bottom(10);
    let dbar = gtk::Box::new(gtk::Orientation::Horizontal, 6);
    dbar.append(&me.data_search);
    let prev = gtk::Button::builder().icon_name("go-previous-symbolic").tooltip_text(tr!("Sebelumnya")).build();
    let next = gtk::Button::builder().icon_name("go-next-symbolic").tooltip_text(tr!("Berikutnya")).build();
    let reload = gtk::Button::builder().icon_name("view-refresh-symbolic").tooltip_text(tr!("Muat ulang")).build();
    let csv = gtk::Button::builder().icon_name("document-save-symbolic").tooltip_text(tr!("Ekspor CSV")).build();
    for b in [&prev, &next, &reload, &csv] {
        dbar.append(b);
    }
    data.append(&dbar);
    data.append(&me.data_grid.root);
    data.append(&me.data_status);
    views.add_titled(&data, Some("data"), &tr!("Data")).set_icon_name(Some("view-grid-symbolic"));

    // ---- SQL ----
    let sqlv = gtk::Box::new(gtk::Orientation::Vertical, 8);
    sqlv.set_margin_top(8);
    sqlv.set_margin_start(12);
    sqlv.set_margin_end(12);
    sqlv.set_margin_bottom(10);
    let frame = gtk::Frame::new(None);
    frame.set_child(Some(&gtk::ScrolledWindow::builder().child(&me.sql).min_content_height(110).max_content_height(220).propagate_natural_height(true).build()));
    me.sql.buffer().set_text(placeholder_query(conn.engine));
    sqlv.append(&frame);
    let sbar = gtk::Box::new(gtk::Orientation::Horizontal, 8);
    me.sql_status.set_hexpand(true);
    sbar.append(&me.sql_status);
    let run = gtk::Button::builder().tooltip_text(tr!("Ctrl+Enter untuk menjalankan")).build();
    run.set_child(Some(&adw::ButtonContent::builder().icon_name("media-playback-start-symbolic").label(tr!("Jalankan")).build()));
    run.add_css_class("suggested-action");
    sbar.append(&run);
    sqlv.append(&sbar);
    sqlv.append(&me.sql_grid.root);
    views.add_titled(&sqlv, Some("sql"), if is_sql(conn.engine) { "SQL" } else { "Query" }).set_icon_name(Some("utilities-terminal-symbolic"));

    let right = gtk::Box::new(gtk::Orientation::Vertical, 0);
    right.set_hexpand(true);
    let sw = adw::ViewSwitcher::builder().stack(&views).policy(adw::ViewSwitcherPolicy::Wide).halign(gtk::Align::Start).build();
    sw.set_margin_top(10);
    sw.set_margin_start(12);
    right.append(&sw);
    views.set_vexpand(true);
    right.append(&views);
    let split = gtk::Box::new(gtk::Orientation::Horizontal, 0);
    split.append(&left);
    split.append(&gtk::Separator::new(gtk::Orientation::Vertical));
    split.append(&right);
    stack.add_named(&split, Some("ready"));
    root.append(&stack);

    // ---- Sinyal ----
    {
        let m = me.clone();
        me.table_filter.connect_search_changed(move |_| m.render_tables());
    }
    {
        let m = me.clone();
        me.table_list.connect_row_activated(move |_, row| {
            let t = m.filtered_tables().get(row.index() as usize).cloned();
            if let Some(t) = t {
                *m.current.borrow_mut() = Some(t);
                m.offset.set(0);
                m.total.set(None);
                m.columns.borrow_mut().clear();
                m.data_search.set_text("");
                m.views.set_visible_child_name("data");
                m.load_page();
            }
        });
    }
    {
        let m = me.clone();
        me.db_select.connect_selected_notify(move |d| {
            let name = m.databases.borrow().get(d.selected() as usize).cloned();
            if let Some(name) = name {
                m.use_database(name);
            }
        });
    }
    {
        let m = me.clone();
        prev.connect_clicked(move |_| {
            m.offset.set(m.offset.get().saturating_sub(PAGE as u64));
            m.load_page();
        });
        let m = me.clone();
        next.connect_clicked(move |_| {
            let next = m.offset.get() + PAGE as u64;
            if m.total.get().is_none_or(|t| next < t) {
                m.offset.set(next);
                m.load_page();
            }
        });
        let m = me.clone();
        reload.connect_clicked(move |_| m.load_page());
        let m = me.clone();
        me.data_search.connect_activate(move |_| {
            m.offset.set(0);
            m.total.set(None);
            m.load_page();
        });
        let m = me.clone();
        csv.connect_clicked(move |_| m.export_csv());
    }
    {
        let m = me.clone();
        run.connect_clicked(move |_| m.run_sql());
        let keys = gtk::EventControllerKey::new();
        let m = me.clone();
        keys.connect_key_pressed(move |_, key, _, mods| {
            if mods.contains(gtk::gdk::ModifierType::CONTROL_MASK) && (key == gtk::gdk::Key::Return || key == gtk::gdk::Key::KP_Enter) {
                m.run_sql();
                return glib::Propagation::Stop;
            }
            glib::Propagation::Proceed
        });
        me.sql.add_controller(keys);
    }
    let connect = {
        let (me, stack, failed) = (me.clone(), stack.clone(), failed.clone());
        move || {
            let Some(ctx) = me.ctx.upgrade() else { return };
            stack.set_visible_child_name("loading");
            let (jump, ssh) = ssh_targets(&ctx, &me.conn);
            let conn = me.conn.clone();
            let (me, stack, failed) = (me.clone(), stack.clone(), failed.clone());
            glib::spawn_future_local(async move {
                let res = rt::run(async move {
                    let s = DbSession::connect_via(conn, jump, ssh).await?;
                    let dbs = s.databases().await.unwrap_or_default();
                    let tables = s.tables().await?;
                    Ok::<_, djie_core::CoreError>((s, dbs, tables))
                })
                .await;
                match res {
                    Ok((s, dbs, tables)) => {
                        *me.session.borrow_mut() = Some(s);
                        *me.tables.borrow_mut() = tables;
                        me.set_databases(dbs);
                        me.render_tables();
                        stack.set_visible_child_name("ready");
                    }
                    Err(e) => {
                        failed.set_description(Some(&glib::markup_escape_text(&err_text(e))));
                        stack.set_visible_child_name("failed");
                    }
                }
            });
        }
    };
    let c2 = connect.clone();
    retry.connect_clicked(move |_| c2());
    let m = me.clone();
    ctx.add_tab(&root, &title(conn), "drive-multidisk-symbolic", move || {
        m.session.borrow_mut().take();
    });
    connect();
}

impl Work {
    fn session(&self) -> Option<Arc<DbSession>> {
        self.session.borrow().clone()
    }

    fn toast(&self, t: &str) {
        if let Some(c) = self.ctx.upgrade() {
            c.toast(t);
        }
    }

    fn set_databases(&self, dbs: Vec<String>) {
        let current = self.conn.database.clone();
        let refs: Vec<&str> = dbs.iter().map(String::as_str).collect();
        self.db_select.set_model(Some(&gtk::StringList::new(&refs)));
        if let Some(i) = dbs.iter().position(|d| *d == current) {
            self.db_select.set_selected(i as u32);
        } else {
            self.db_select.set_selected(gtk::INVALID_LIST_POSITION);
        }
        self.db_select.set_visible(dbs.len() > 1);
        *self.databases.borrow_mut() = dbs;
    }

    fn use_database(self: &Rc<Self>, name: String) {
        let Some(s) = self.session() else { return };
        let me = self.clone();
        glib::spawn_future_local(async move {
            let res = rt::run(async move {
                s.use_database(name).await?;
                s.tables().await
            })
            .await;
            match res {
                Ok(t) => {
                    *me.tables.borrow_mut() = t;
                    *me.current.borrow_mut() = None;
                    me.render_tables();
                }
                Err(e) => me.toast(&err_text(e)),
            }
        });
    }

    fn filtered_tables(&self) -> Vec<DbTable> {
        let q = self.table_filter.text().to_lowercase();
        self.tables.borrow().iter().filter(|t| q.is_empty() || t.name.to_lowercase().contains(&q)).cloned().collect()
    }

    fn render_tables(&self) {
        self.table_list.remove_all();
        let list = self.filtered_tables();
        if list.is_empty() {
            let l = widgets::hint(&tr!("Tidak ada tabel"));
            l.set_margin_top(8);
            l.set_margin_start(8);
            self.table_list.append(&l);
            return;
        }
        let current_db = self.databases.borrow().get(self.db_select.selected() as usize).cloned().unwrap_or_else(|| self.conn.database.clone());
        for t in list {
            let b = gtk::Box::new(gtk::Orientation::Horizontal, 8);
            b.append(&gtk::Image::from_icon_name(if t.is_view { "view-reveal-symbolic" } else { "view-grid-symbolic" }));
            let plain = t.schema.is_empty() || matches!(t.schema.as_str(), "public" | "dbo" | "main") || t.schema == current_db;
            let name = if plain { t.name.clone() } else { format!("{}.{}", t.schema, t.name) };
            let l = gtk::Label::builder().label(name).xalign(0.0).hexpand(true).ellipsize(gtk::pango::EllipsizeMode::Middle).build();
            b.append(&l);
            if let Some(r) = t.rows {
                let c = widgets::hint(&r.to_string());
                b.append(&c);
            }
            self.table_list.append(&b);
        }
    }

    fn filters(&self) -> Vec<DbFilter> {
        let q = self.data_search.text().trim().to_string();
        if q.is_empty() {
            return vec![];
        }
        // Cari di semua kolom (sama dengan Mac): satu syarat LIKE %…% per kolom, digabung OR
        let cols = self.columns.borrow().clone();
        cols.into_iter().map(|c| DbFilter { column: c, op: "LIKE %...%".into(), value: q.clone() }).collect()
    }

    fn load_page(self: &Rc<Self>) {
        let (Some(s), Some(t)) = (self.session(), self.current.borrow().clone()) else { return };
        let (off, filters) = (self.offset.get(), self.filters());
        let need_total = self.total.get().is_none();
        let me = self.clone();
        self.data_status.set_label(&tr!("Memuat…"));
        glib::spawn_future_local(async move {
            let res = rt::run(async move {
                let r = if filters.is_empty() {
                    s.page(t.schema.clone(), t.name.clone(), PAGE, off).await?
                } else {
                    s.search(t.schema.clone(), t.name.clone(), filters.clone(), true, PAGE, off).await?
                };
                let total = if need_total {
                    if filters.is_empty() { s.count_rows(t.schema.clone(), t.name.clone()).await.ok() } else { s.count_search(t.schema, t.name, filters, true).await.ok() }
                } else {
                    None
                };
                Ok::<_, djie_core::CoreError>((r, total))
            })
            .await;
            match res {
                Ok((r, total)) => {
                    if total.is_some() {
                        me.total.set(total);
                    }
                    let n = r.rows.len() as u64;
                    if me.data_search.text().is_empty() && !r.columns.is_empty() {
                        *me.columns.borrow_mut() = r.columns.clone();
                    }
                    me.data_grid.set(&r);
                    let range = if n == 0 { tr!("Tabel kosong") } else { tr!("Baris {}–{}", off + 1, off + n) };
                    let of = me.total.get().map(|t| tr!(" dari {}{}", t, "")).unwrap_or_default();
                    me.data_status.set_label(&format!("{range}{of} · {} ms", r.elapsed_ms));
                }
                Err(e) => me.data_status.set_label(&err_text(e)),
            }
        });
    }

    fn run_sql(self: &Rc<Self>) {
        let Some(s) = self.session() else { return };
        let b = self.sql.buffer();
        let sql = b.text(&b.start_iter(), &b.end_iter(), false).trim().to_string();
        if sql.is_empty() {
            return;
        }
        let me = self.clone();
        self.sql_status.set_label(&tr!("Memuat…"));
        glib::spawn_future_local(async move {
            match rt::run(async move { s.run(sql).await }).await {
                Ok(r) => {
                    me.sql_grid.set(&r);
                    let msg = if r.columns.is_empty() {
                        tr!("✓ {} baris terpengaruh", r.affected.unwrap_or(0))
                    } else {
                        format!("{} {}{}", r.rows.len(), tr!("Baris"), if r.truncated { format!(" {}", tr!("(dipotong)")) } else { String::new() })
                    };
                    me.sql_status.set_label(&format!("{msg} {}", tr!("· {} ms", r.elapsed_ms)));
                }
                Err(e) => me.sql_status.set_label(&err_text(e)),
            }
        });
    }

    fn export_csv(self: &Rc<Self>) {
        let Some(ctx) = self.ctx.upgrade() else { return };
        let Some(r) = self.data_grid.result.borrow().clone() else { return };
        let name = self.current.borrow().as_ref().map(|t| t.name.clone()).unwrap_or_else(|| "data".into());
        let fd = gtk::FileDialog::builder().modal(true).initial_name(format!("{name}.csv")).build();
        let me = self.clone();
        fd.save(Some(&ctx.window), gio::Cancellable::NONE, move |res| {
            let Some(path) = res.ok().and_then(|f| f.path()) else { return };
            let esc = |v: &str| if v.contains([',', '"', '\n']) { format!("\"{}\"", v.replace('"', "\"\"")) } else { v.to_string() };
            let mut out = r.columns.iter().map(|c| esc(c)).collect::<Vec<_>>().join(",");
            out.push('\n');
            for row in &r.rows {
                out.push_str(&row.iter().map(|v| esc(v.as_deref().unwrap_or(""))).collect::<Vec<_>>().join(","));
                out.push('\n');
            }
            match std::fs::write(&path, out) {
                Ok(()) => me.toast(&tr!("{} data", r.rows.len())),
                Err(e) => me.toast(&err_text(e)),
            }
        });
    }
}

// ---- Tabel hasil ----

/// Grid hasil query: ColumnView dengan kolom dinamis, nilai NULL ditampilkan redup.
struct ResultGrid {
    root: gtk::ScrolledWindow,
    view: gtk::ColumnView,
    result: Rc<RefCell<Option<QueryResult>>>,
}

impl ResultGrid {
    fn new() -> Self {
        let view = gtk::ColumnView::builder().show_row_separators(true).show_column_separators(true).reorderable(false).build();
        view.add_css_class("data-table");
        let root = gtk::ScrolledWindow::builder().vexpand(true).child(&view).build();
        root.add_css_class("djie-card");
        root.add_css_class("djie-files-frame");
        ResultGrid { root, view, result: Rc::new(RefCell::new(None)) }
    }

    fn set(&self, r: &QueryResult) {
        while let Some(c) = self.view.columns().item(0).and_downcast::<gtk::ColumnViewColumn>() {
            self.view.remove_column(&c);
        }
        let store = gio::ListStore::new::<glib::BoxedAnyObject>();
        for row in &r.rows {
            store.append(&glib::BoxedAnyObject::new(row.clone()));
        }
        for (i, name) in r.columns.iter().enumerate() {
            let f = gtk::SignalListItemFactory::new();
            f.connect_setup(|_, item| {
                let l = gtk::Label::builder().xalign(0.0).ellipsize(gtk::pango::EllipsizeMode::End).max_width_chars(40).selectable(false).build();
                l.add_css_class("djie-mono");
                item.downcast_ref::<gtk::ListItem>().unwrap().set_child(Some(&l));
            });
            f.connect_bind(move |_, item| {
                let item = item.downcast_ref::<gtk::ListItem>().unwrap();
                let Some(obj) = item.item().and_downcast::<glib::BoxedAnyObject>() else { return };
                let row = obj.borrow::<Vec<Option<String>>>();
                let l = item.child().and_downcast::<gtk::Label>().unwrap();
                match row.get(i).cloned().flatten() {
                    Some(v) => {
                        l.set_label(&v.replace('\n', " ⏎ "));
                        l.remove_css_class("dim-label");
                        l.set_tooltip_text(if v.len() > 40 { Some(&v) } else { None });
                    }
                    None => {
                        l.set_label("NULL");
                        l.add_css_class("dim-label");
                        l.set_tooltip_text(None);
                    }
                }
            });
            let col = gtk::ColumnViewColumn::builder().title(name).factory(&f).resizable(true).build();
            self.view.append_column(&col);
        }
        self.view.set_model(Some(&gtk::NoSelection::new(Some(store))));
        *self.result.borrow_mut() = Some(r.clone());
    }
}
