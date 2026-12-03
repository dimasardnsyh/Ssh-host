//! Jendela utama: sidebar + tab (Beranda disematkan, lalu satu tab per sesi terminal).

use adw::prelude::*;
use gtk::{gio, glib};

use crate::ctx::{App, Ctx};
use crate::{hosts, keychain, onboarding, snippets, terminal, theme};

/// Satu halaman sidebar: (id, judul, ikon).
type Section = (&'static str, &'static str, &'static str);

/// Kategori sidebar — sama dengan macOS & Windows (Server Lokal belum ada di Linux).
const GROUPS: &[(&str, &str, &[Section])] = &[
    ("main", "Utama", &[("dashboard", "Dashboard", "preferences-system-details-symbolic"), ("hosts", "Hosts", "network-server-symbolic")]),
    ("server", "Server", &[("server-admin", "Kelola Server", "applications-system-symbolic"), ("docker", "Docker", "package-x-generic-symbolic")]),
    ("data", "File & Data", &[("sftp", "SFTP", "folder-remote-symbolic"), ("database", "Database", "drive-multidisk-symbolic")]),
    (
        "access",
        "Akses & Jaringan",
        &[
            ("keychain", "Keychain", "dialog-password-symbolic"),
            ("known-hosts", "Known Hosts", "channel-secure-symbolic"),
            ("forwarding", "Port Forwarding", "network-transmit-receive-symbolic"),
            ("team", "Tim", "system-users-symbolic"),
        ],
    ),
    ("tools", "Alat", &[("snippets", "Snippets", "accessories-text-editor-symbolic"), ("logs", "Logs", "document-open-recent-symbolic")]),
    ("community", "Komunitas", &[("donate", "Donasi", "emblem-favorite-symbolic"), ("about", "Tentang", "help-about-symbolic")]),
];

fn collapsed_path() -> std::path::PathBuf {
    crate::config::data_dir().join("sidebar.collapsed")
}

/// Grup yang dilipat (disimpan lokal, sama dengan pengaturan "sidebar.collapsed" di Mac/Windows).
fn collapsed() -> std::collections::HashSet<String> {
    std::fs::read_to_string(collapsed_path()).unwrap_or_default().split(',').map(str::trim).filter(|s| !s.is_empty()).map(str::to_string).collect()
}

fn set_collapsed(set: &std::collections::HashSet<String>) {
    let mut v: Vec<&String> = set.iter().collect();
    v.sort();
    let _ = std::fs::write(collapsed_path(), v.into_iter().cloned().collect::<Vec<_>>().join(","));
}

/// Sidebar berkategori: judul grup bisa diklik untuk melipat/membuka; grup halaman aktif tetap terbuka.
fn build_sidebar(ctx: &Ctx) -> gtk::Widget {
    let col = gtk::Box::new(gtk::Orientation::Vertical, 2);
    col.set_margin_bottom(6);
    let mut lists: Vec<(gtk::ListBox, &'static [Section])> = Vec::new();
    let mut groups: Vec<(&'static str, gtk::Revealer, gtk::Image, gtk::Button, &'static [Section])> = Vec::new();
    let folded = collapsed();
    for &(gid, title, items) in GROUPS {
        let head = gtk::Button::builder().build();
        head.add_css_class("flat");
        head.add_css_class("djie-side-head");
        let hb = gtk::Box::new(gtk::Orientation::Horizontal, 6);
        let t = gtk::Label::builder().label(tr!(title).to_uppercase()).xalign(0.0).hexpand(true).build();
        let arrow = gtk::Image::from_icon_name("pan-down-symbolic");
        hb.append(&t);
        hb.append(&arrow);
        head.set_child(Some(&hb));
        let list = gtk::ListBox::new();
        list.add_css_class("navigation-sidebar");
        list.add_css_class("djie-sidebar");
        for &(id, title, icon) in items {
            let row = gtk::Box::new(gtk::Orientation::Horizontal, 12);
            row.append(&gtk::Image::from_icon_name(icon));
            row.append(&gtk::Label::new(Some(&tr!(title))));
            list.append(&row);
            // Kelas per halaman: warna ikon di gaya Aurora
            if let Some(r) = list.last_child() {
                r.add_css_class(&format!("sec-{id}"));
            }
        }
        let rev = gtk::Revealer::builder().child(&list).reveal_child(!folded.contains(gid)).transition_type(gtk::RevealerTransitionType::SlideDown).build();
        col.append(&head);
        col.append(&rev);
        lists.push((list, items));
        groups.push((gid, rev, arrow, head, items));
    }
    let groups = std::rc::Rc::new(groups);
    let sync_heads = {
        let g = groups.clone();
        move || {
            for (_, rev, arrow, head, _) in g.iter() {
                let open = rev.reveals_child();
                arrow.set_icon_name(Some(if open { "pan-down-symbolic" } else { "pan-end-symbolic" }));
                head.set_tooltip_text(Some(&if open { tr!("Lipat grup") } else { tr!("Buka grup") }));
            }
        }
    };
    sync_heads();
    for (gid, rev, _, head, items) in groups.iter() {
        let (gid, rev, items, s, c) = (*gid, rev.clone(), *items, sync_heads.clone(), ctx.clone());
        head.connect_clicked(move |_| {
            let active = c.pages.visible_child_name().map(|n| n.to_string()).unwrap_or_default();
            // Grup berisi halaman aktif tetap terbuka
            if rev.reveals_child() && items.iter().any(|(id, _, _)| *id == active) {
                return;
            }
            rev.set_reveal_child(!rev.reveals_child());
            let mut set = collapsed();
            if rev.reveals_child() { set.remove(gid) } else { set.insert(gid.to_string()) };
            set_collapsed(&set);
            s();
        });
    }
    let lists = std::rc::Rc::new(lists);
    for (list, items) in lists.iter() {
        let (c, items) = (ctx.clone(), *items);
        list.connect_row_activated(move |_, row| {
            if let Some((id, _, _)) = items.get(row.index() as usize) {
                c.show_page(id);
            }
        });
    }
    // Sorot halaman aktif di satu daftar saja; buka grupnya bila terlipat
    {
        let (lists, groups, s) = (lists.clone(), groups.clone(), sync_heads.clone());
        let select = move |name: &str| {
            for (list, items) in lists.iter() {
                match items.iter().position(|(id, _, _)| *id == name) {
                    Some(i) => list.select_row(list.row_at_index(i as i32).as_ref()),
                    None => list.unselect_all(),
                }
            }
            for (_, rev, _, _, items) in groups.iter() {
                if items.iter().any(|(id, _, _)| *id == name) && !rev.reveals_child() {
                    rev.set_reveal_child(true);
                }
            }
            s();
        };
        select("hosts");
        ctx.pages.connect_visible_child_name_notify(move |p| select(&p.visible_child_name().map(|n| n.to_string()).unwrap_or_default()));
    }
    col.upcast()
}

pub fn build(app: &adw::Application) {
    let window = adw::ApplicationWindow::builder()
        .application(app)
        .title("Djie Shell")
        .default_width(1200)
        .default_height(780)
        .width_request(360)
        .height_request(320)
        .build();
    let ctx = App::new(window.clone());

    install_language_action(app, &ctx);
    crate::autolock::install_activity(&window);
    let main = build_main(&ctx);
    ctx.root.add_named(&main, Some("main"));
    onboarding::show_start(&ctx);
    install_shortcuts(app, &ctx);
    window.present();
}

fn build_main(ctx: &Ctx) -> gtk::Widget {
    // ---- Sidebar ----
    let sidebar_box = gtk::Box::new(gtk::Orientation::Vertical, 0);

    let brand = gtk::Box::new(gtk::Orientation::Horizontal, 10);
    brand.set_margin_start(14);
    brand.set_margin_end(14);
    brand.set_margin_top(6);
    brand.set_margin_bottom(10);
    brand.append(&theme::logo(30));
    let names = gtk::Box::new(gtk::Orientation::Vertical, 0);
    let n1 = gtk::Label::builder().label("Djie Shell").xalign(0.0).build();
    n1.add_css_class("djie-brand");
    let n2 = gtk::Label::builder().label(tr!("SSH Client")).xalign(0.0).build();
    n2.add_css_class("djie-hint");
    names.append(&n1);
    names.append(&n2);
    brand.append(&names);

    let list_scroll = gtk::ScrolledWindow::builder().vexpand(true).hscrollbar_policy(gtk::PolicyType::Never).child(&build_sidebar(ctx)).build();


    let lock = gtk::Button::builder().icon_name("system-lock-screen-symbolic").tooltip_text(tr!("Kunci vault (Ctrl+Shift+L)")).build();
    lock.add_css_class("flat");
    let c = ctx.clone();
    lock.connect_clicked(move |_| onboarding::lock(&c));
    let footer = gtk::Box::new(gtk::Orientation::Horizontal, 6);
    footer.set_margin_start(10);
    footer.set_margin_end(10);
    footer.set_margin_bottom(10);
    // Status sync Google Drive + menu akun
    footer.append(&crate::sync::status_button(ctx));
    footer.append(&language_button(ctx, false));
    footer.append(&lock);

    sidebar_box.append(&brand);
    sidebar_box.append(&list_scroll);
    sidebar_box.append(&footer);

    let sidebar_view = adw::ToolbarView::new();
    let sh = adw::HeaderBar::new();
    sh.set_show_title(false);
    sidebar_view.add_top_bar(&sh);
    sidebar_view.set_content(Some(&sidebar_box));

    // ---- Halaman di tab Beranda ----
    ctx.pages.add_css_class("djie-pages");
    ctx.pages.add_named(&hosts::build(ctx), Some("hosts"));
    ctx.pages.add_named(&crate::dashboard::build(ctx), Some("dashboard"));
    ctx.pages.add_named(&crate::team::build(ctx), Some("team"));
    ctx.pages.add_named(&keychain::build(ctx), Some("keychain"));
    ctx.pages.add_named(&crate::forwarding::build(ctx), Some("forwarding"));
    ctx.pages.add_named(&crate::sftp::picker(ctx), Some("sftp"));
    ctx.pages.add_named(&crate::page::host_picker(ctx, &tr!("Kelola Server"), &tr!("Proses, service, cron, dan log server — tanpa hafal perintah"), "applications-system-symbolic", crate::admin::open), Some("server-admin"));
    ctx.pages.add_named(&crate::docker::build(ctx), Some("docker"));
    ctx.pages.add_named(&crate::database::build(ctx), Some("database"));
    ctx.pages.add_named(&snippets::build(ctx), Some("snippets"));
    ctx.pages.add_named(&crate::history::known_hosts(ctx), Some("known-hosts"));
    ctx.pages.add_named(&crate::history::logs(ctx), Some("logs"));
    ctx.pages.add_named(&crate::donate::build(ctx), Some("donate"));
    ctx.pages.add_named(&crate::about::build(ctx), Some("about"));
    let home = ctx.tabs.append_pinned(&ctx.pages);
    home.set_title(&tr!("Beranda"));
    home.set_icon(Some(&gio::ThemedIcon::new("view-grid-symbolic")));
    home.set_tooltip(&tr!("Daftar host (Ctrl+0)"));
    *ctx.home.borrow_mut() = Some(home);

    let c = ctx.clone();
    ctx.tabs.connect_close_page(move |view, page| {
        if c.home.borrow().as_ref() == Some(page) {
            view.close_page_finish(page, false);
        } else {
            if !c.may_close(page) {
                view.close_page_finish(page, false);
                return glib::Propagation::Stop;
            }
            terminal::close_page(&c, page);
            c.tab_closed(page);
            view.close_page_finish(page, true);
        }
        glib::Propagation::Stop
    });

    // ---- Area konten ----
    let header = adw::HeaderBar::new();
    let tab_bar = adw::TabBar::builder().view(&ctx.tabs).autohide(false).expand_tabs(false).build();
    header.set_title_widget(Some(&tab_bar));

    let local_btn = gtk::Button::builder().icon_name("utilities-terminal-symbolic").tooltip_text(tr!("Terminal lokal (Ctrl+Shift+T)")).build();
    let c = ctx.clone();
    local_btn.connect_clicked(move |_| terminal::open_local(&c));
    header.pack_start(&local_btn);

    let snippet_btn = gtk::MenuButton::builder().icon_name("accessories-text-editor-symbolic").tooltip_text(tr!("Jalankan snippet di tab ini")).build();
    let popover = gtk::Popover::new();
    snippet_btn.set_popover(Some(&popover));
    {
        let c = ctx.clone();
        let pop = popover.clone();
        popover.connect_show(move |_| fill_snippet_popover(&c, &pop));
    }
    header.pack_end(&snippet_btn);
    let info_btn = gtk::Button::builder().icon_name("preferences-system-details-symbolic").tooltip_text(tr!("Info server")).build();
    {
        let c = ctx.clone();
        info_btn.connect_clicked(move |_| {
            if let Some(s) = terminal::active_session(&c).filter(|s| !s.local) {
                crate::server_info::open(&c, &s.host);
            }
        });
    }
    header.pack_end(&info_btn);
    // Menu terminal: autocomplete & riwayat perintah
    let more = gtk::MenuButton::builder().icon_name("view-more-symbolic").tooltip_text(tr!("Pengaturan")).build();
    let more_box = gtk::Box::new(gtk::Orientation::Vertical, 6);
    more_box.set_margin_top(6);
    more_box.set_margin_bottom(6);
    more_box.set_margin_start(6);
    more_box.set_margin_end(6);
    let ac_switch = gtk::CheckButton::builder().label(tr!("Saran perintah saat mengetik")).active(crate::autocomplete::enabled()).build();
    ac_switch.connect_toggled(|c| crate::autocomplete::set_enabled(c.is_active()));
    let clear_hist = gtk::Button::new();
    clear_hist.add_css_class("flat");
    let hint = gtk::Label::builder().label(tr!("Saran perintah dari riwayat, snippet, dan perintah umum")).wrap(true).max_width_chars(34).xalign(0.0).build();
    hint.add_css_class("djie-hint");
    // ---- Tampilan & gaya tema ----
    let section = |text: String| {
        let l = gtk::Label::builder().label(text.to_uppercase()).xalign(0.0).margin_top(4).build();
        l.add_css_class("djie-group");
        l
    };
    more_box.append(&section(tr!("Tampilan")));
    let schemes = gtk::Box::new(gtk::Orientation::Horizontal, 0);
    schemes.add_css_class("linked");
    let mut first: Option<gtk::ToggleButton> = None;
    for (id, label) in [("system", tr!("Ikuti sistem")), ("light", tr!("Terang")), ("dark", tr!("Gelap"))] {
        let b = gtk::ToggleButton::with_label(&label);
        b.set_hexpand(true);
        if let Some(f) = &first {
            b.set_group(Some(f));
        } else {
            first = Some(b.clone());
        }
        b.set_active(theme::scheme() == id);
        b.connect_toggled(move |b| {
            if b.is_active() {
                theme::set_scheme(id);
            }
        });
        schemes.append(&b);
    }
    more_box.append(&schemes);
    more_box.append(&section(tr!("Gaya tema")));
    let mut first_style: Option<gtk::CheckButton> = None;
    for (st, title, sub) in [
        (theme::Style::Calm, tr!("Tenang"), tr!("Polos, rapi, seperti app native")),
        (theme::Style::Aurora, tr!("Aurora"), tr!("Gradien & cahaya, tema lama")),
    ] {
        let b = gtk::CheckButton::new();
        let bx = gtk::Box::new(gtk::Orientation::Vertical, 0);
        bx.append(&gtk::Label::builder().label(title).xalign(0.0).build());
        let s = gtk::Label::builder().label(sub).xalign(0.0).build();
        s.add_css_class("djie-hint");
        bx.append(&s);
        b.set_child(Some(&bx));
        if let Some(f) = &first_style {
            b.set_group(Some(f));
        } else {
            first_style = Some(b.clone());
        }
        b.set_active(theme::style() == st);
        let c = ctx.clone();
        b.connect_toggled(move |b| {
            if b.is_active() {
                theme::set_style(st);
                // Kartu host digambar ulang (rona warna host di gaya Tenang)
                c.changed();
            }
        });
        more_box.append(&b);
    }
    // ---- Kunci otomatis ----
    more_box.append(&section(tr!("Kunci otomatis")));
    let titles: Vec<String> = crate::autolock::MODES.iter().map(|m| m.title()).collect();
    let refs: Vec<&str> = titles.iter().map(String::as_str).collect();
    let lock_dd = gtk::DropDown::from_strings(&refs);
    lock_dd.set_selected(crate::autolock::MODES.iter().position(|m| *m == crate::autolock::current()).unwrap_or(0) as u32);
    {
        let c = ctx.clone();
        lock_dd.connect_selected_notify(move |d| {
            if let Some(m) = crate::autolock::MODES.get(d.selected() as usize) {
                crate::autolock::set(&c, *m);
            }
        });
    }
    more_box.append(&lock_dd);
    let lock_hint = gtk::Label::builder().label(tr!("Tanpa ini, app langsung terbuka tanpa master password")).wrap(true).max_width_chars(34).xalign(0.0).build();
    lock_hint.add_css_class("djie-hint");
    more_box.append(&lock_hint);
    let lock_now = gtk::Button::with_label(&tr!("Kunci vault sekarang"));
    lock_now.add_css_class("flat");
    {
        let c = ctx.clone();
        lock_now.connect_clicked(move |_| onboarding::lock(&c));
    }
    more_box.append(&lock_now);
    more_box.append(&section(tr!("Autocomplete")));
    more_box.append(&ac_switch);
    more_box.append(&hint);
    more_box.append(&clear_hist);
    let more_pop = gtk::Popover::builder().child(&more_box).build();
    {
        let b = clear_hist.clone();
        more_pop.connect_show(move |_| b.set_label(&tr!("Hapus riwayat perintah ({})", crate::autocomplete::history_count())));
        let c = ctx.clone();
        let p = more_pop.clone();
        clear_hist.connect_clicked(move |_| {
            p.popdown();
            let d = adw::AlertDialog::new(Some(&tr!("Hapus semua riwayat perintah?")), Some(&tr!("Riwayat hanya tersimpan di komputer ini dan dipakai untuk saran autocomplete.")));
            d.add_responses(&[("cancel", &tr!("Batal")), ("clear", &tr!("Hapus"))]);
            d.set_response_appearance("clear", adw::ResponseAppearance::Destructive);
            d.connect_response(None, |_, r| {
                if r == "clear" {
                    crate::autocomplete::clear_history();
                }
            });
            d.present(Some(&c.window));
        });
    }
    more.set_popover(Some(&more_pop));
    header.pack_end(&more);
    info_btn.set_sensitive(false);
    // Tombol snippet hanya untuk tab terminal
    let b = snippet_btn.clone();
    let ib = info_btn.clone();
    let c = ctx.clone();
    ctx.tabs.connect_selected_page_notify(move |_| {
        b.set_sensitive(terminal::active_session(&c).is_some());
        ib.set_sensitive(terminal::active_session(&c).is_some_and(|s| !s.local));
        if let Some(s) = terminal::active_session(&c) {
            s.term.grab_focus();
        }
    });
    snippet_btn.set_sensitive(false);

    let content = adw::ToolbarView::new();
    content.add_top_bar(&header);
    content.set_content(Some(&ctx.tabs));

    let split = adw::OverlaySplitView::builder()
        .sidebar(&sidebar_view)
        .content(&content)
        .min_sidebar_width(200.0)
        .max_sidebar_width(240.0)
        .build();

    // Sidebar jadi overlay di jendela sempit
    let toggle = gtk::ToggleButton::builder().icon_name("sidebar-show-symbolic").tooltip_text(tr!("Sidebar")).visible(false).build();
    split.bind_property("show-sidebar", &toggle, "active").bidirectional().sync_create().build();
    split.bind_property("collapsed", &toggle, "visible").sync_create().build();
    header.pack_start(&toggle);
    let bp = adw::Breakpoint::new(adw::BreakpointCondition::new_length(adw::BreakpointConditionLengthType::MaxWidth, 760.0, adw::LengthUnit::Sp));
    bp.add_setter(&split, "collapsed", Some(&true.to_value()));
    ctx.window.add_breakpoint(bp);

    split.upcast()
}

fn fill_snippet_popover(ctx: &Ctx, popover: &gtk::Popover) {
    let list = gtk::ListBox::new();
    list.add_css_class("boxed-list");
    list.set_selection_mode(gtk::SelectionMode::None);
    let snippets = ctx.snippets();
    if snippets.is_empty() {
        let l = gtk::Label::new(Some(&tr!("Belum ada snippet")));
        l.add_css_class("djie-muted");
        l.set_margin_top(12);
        l.set_margin_bottom(12);
        l.set_margin_start(12);
        l.set_margin_end(12);
        popover.set_child(Some(&l));
        return;
    }
    for s in snippets {
        let row = adw::ActionRow::builder().title(glib::markup_escape_text(&s.label)).subtitle(glib::markup_escape_text(&s.command)).activatable(true).build();
        row.set_subtitle_lines(1);
        let (c, pop, cmd) = (ctx.clone(), popover.clone(), s.command.clone());
        row.connect_activated(move |_| {
            pop.popdown();
            if let Some(sess) = terminal::active_session(&c) {
                sess.send(&format!("{cmd}\n"));
            }
        });
        list.append(&row);
    }
    let scroll = gtk::ScrolledWindow::builder().child(&list).propagate_natural_height(true).max_content_height(400).min_content_width(320).build();
    popover.set_child(Some(&scroll));
}

fn install_shortcuts(app: &adw::Application, ctx: &Ctx) {
    let add = |name: &str, accels: &[&str], f: Box<dyn Fn()>| {
        let a = gio::SimpleAction::new(name, None);
        a.connect_activate(move |_, _| f());
        app.add_action(&a);
        app.set_accels_for_action(&format!("app.{name}"), accels);
    };
    let unlocked = {
        let c = ctx.clone();
        move || c.vault().is_some()
    };
    let (c, u) = (ctx.clone(), unlocked.clone());
    add("local-terminal", &["<Control><Shift>t"], Box::new(move || if u() { terminal::open_local(&c) }));
    let (c, u) = (ctx.clone(), unlocked.clone());
    add("home", &["<Control>0"], Box::new(move || if u() { c.show_page("hosts") }));
    // Klik notifikasi Dashboard
    let (c, u) = (ctx.clone(), unlocked.clone());
    add("show-dashboard", &[], Box::new(move || {
        c.window.present();
        if u() {
            c.show_page("dashboard");
        }
    }));
    let (c, u) = (ctx.clone(), unlocked.clone());
    add("lock", &["<Control><Shift>l"], Box::new(move || if u() { onboarding::lock(&c) }));
    let (c, u) = (ctx.clone(), unlocked.clone());
    add("new-host", &["<Control><Shift>n"], Box::new(move || if u() { crate::editor::open(&c, None) }));
    let (c, u) = (ctx.clone(), unlocked.clone());
    add("close-tab", &["<Control><Shift>w"], Box::new(move || {
        if u() {
            if let Some(p) = c.tabs.selected_page().filter(|p| c.home.borrow().as_ref() != Some(p)) {
                c.tabs.close_page(&p);
            }
        }
    }));
    // Ctrl+1..9 → tab terminal ke-n
    for i in 1..=9u32 {
        let c = ctx.clone();
        add(&format!("tab-{i}"), &[&format!("<Control>{i}")], Box::new(move || {
            let n = c.tabs.n_pages();
            if (i as i32) < n {
                c.tabs.set_selected_page(&c.tabs.nth_page(i as i32));
            }
        }));
    }
}

// ---- Bahasa ----

/// Tombol menu "Bahasa / Language" (Ikuti sistem / Bahasa Indonesia / English).
/// `labeled`: tampilkan nama bahasa aktif di samping ikon (layar welcome & kunci).
pub fn language_button(_ctx: &Ctx, labeled: bool) -> gtk::MenuButton {
    let section = gio::Menu::new();
    for c in crate::i18n::CHOICES {
        let item = gio::MenuItem::new(Some(&crate::i18n::choice_title(c)), None);
        item.set_action_and_target_value(Some("app.language"), Some(&c.to_variant()));
        section.append_item(&item);
    }
    let menu = gio::Menu::new();
    menu.append_section(Some("Bahasa / Language"), &section);
    let b = gtk::MenuButton::builder().menu_model(&menu).tooltip_text("Bahasa / Language").build();
    if labeled {
        let current = if crate::i18n::english() { "English" } else { "Bahasa Indonesia" };
        b.set_child(Some(&adw::ButtonContent::builder().icon_name("preferences-desktop-locale-symbolic").label(current).build()));
    } else {
        b.set_icon_name("preferences-desktop-locale-symbolic");
    }
    b.add_css_class("flat");
    b
}

fn install_language_action(app: &adw::Application, ctx: &Ctx) {
    let a = gio::SimpleAction::new_stateful("language", Some(glib::VariantTy::STRING), &crate::i18n::choice().to_variant());
    let c = ctx.clone();
    a.connect_activate(move |a, param| {
        let Some(choice) = param.and_then(|p| p.get::<String>()) else { return };
        if a.state().and_then(|s| s.get::<String>()).as_deref() == Some(choice.as_str()) {
            return;
        }
        a.set_state(&choice.to_variant());
        crate::i18n::set_choice(&choice);
        let d = adw::AlertDialog::new(
            Some(&tr!("Bahasa diterapkan setelah Djie Shell dibuka ulang")),
            Some(&tr!("Membuka ulang sekarang akan menutup semua tab terminal dan mengunci vault.")),
        );
        d.add_responses(&[("later", &tr!("Nanti")), ("restart", &tr!("Buka ulang sekarang"))]);
        d.set_response_appearance("restart", adw::ResponseAppearance::Suggested);
        d.set_default_response(Some("restart"));
        let c2 = c.clone();
        d.connect_response(None, move |_, r| {
            if r == "restart" {
                relaunch(&c2);
            }
        });
        d.present(Some(&c.window));
    });
    app.add_action(&a);
}

/// Jalankan app lagi setelah proses ini keluar (GApplication hanya mengizinkan satu instance).
fn relaunch(ctx: &Ctx) {
    let exe = std::env::var_os("APPIMAGE").map(std::path::PathBuf::from).or_else(|| std::env::current_exe().ok());
    let Some(exe) = exe else { return };
    let spawned = std::process::Command::new("sh")
        .arg("-c")
        .arg("while kill -0 \"$1\" 2>/dev/null; do sleep 0.2; done; exec \"$0\"")
        .arg(&exe)
        .arg(std::process::id().to_string())
        .spawn();
    match spawned {
        Ok(_) => {
            if let Some(app) = ctx.window.application() {
                app.quit();
            }
        }
        Err(e) => ctx.error(e),
    }
}
