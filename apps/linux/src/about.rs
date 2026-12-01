//! Halaman Tentang: versi app dan riwayat semua versi (CHANGELOG yang ikut di core), dalam bahasa app.

use std::cell::Cell;
use std::rc::Rc;

use adw::prelude::*;
use djie_core::ChangelogRelease;

use crate::ctx::Ctx;
use crate::{page, theme};

pub fn build(ctx: &Ctx) -> gtk::Widget {
    let (root, body) = page::scaffold(&tr!("Tentang"), &tr!("Semua servermu, satu terminal."), &[]);

    // ---- Identitas app ----
    let head = gtk::Box::new(gtk::Orientation::Horizontal, 16);
    head.add_css_class("djie-card");
    head.append(&theme::logo(56));
    let names = gtk::Box::new(gtk::Orientation::Vertical, 2);
    names.set_valign(gtk::Align::Center);
    let n = gtk::Label::builder().label("Djie Shell").xalign(0.0).build();
    n.add_css_class("djie-title");
    let v = gtk::Label::builder()
        .label(tr!("Versi {} · core {}", env!("CARGO_PKG_VERSION"), djie_core::core_version()))
        .xalign(0.0)
        .build();
    v.add_css_class("djie-muted");
    names.append(&n);
    names.append(&v);
    head.append(&names);
    body.append(&head);

    // Tautan
    let links = gtk::FlowBox::builder().selection_mode(gtk::SelectionMode::None).max_children_per_line(4).column_spacing(8).row_spacing(8).build();
    for (title, icon, url) in [
        (tr!("Website"), "web-browser-symbolic", "https://masadjie.github.io/djie-shell/"),
        (tr!("GitHub"), "applications-engineering-symbolic", "https://github.com/masadjie/djie-shell"),
        (tr!("Catatan rilis"), "starred-symbolic", "https://github.com/masadjie/djie-shell/releases"),
        (tr!("Laporkan bug"), "dialog-warning-symbolic", "https://github.com/masadjie/djie-shell/issues"),
    ] {
        let b = gtk::Button::builder().build();
        b.set_child(Some(&adw::ButtonContent::builder().icon_name(icon).label(title).build()));
        b.add_css_class("pill");
        let c = ctx.clone();
        b.connect_clicked(move |_| c.open_url(url));
        links.append(&b);
    }
    body.append(&links);

    // Rincian teknis
    let info = gtk::ListBox::new();
    info.add_css_class("boxed-list");
    info.set_selection_mode(gtk::SelectionMode::None);
    for (k, v) in [
        (tr!("Dibuat oleh"), "Adjie Kurniawan".to_string()),
        (tr!("Antarmuka"), "GTK4 + libadwaita".to_string()),
        (tr!("Inti"), "djie-core · Rust".to_string()),
        (tr!("Enkripsi"), "Argon2id + XChaCha20-Poly1305".to_string()),
        (tr!("Terminal"), "VTE · OpenSSH".to_string()),
        (tr!("Lisensi"), "MIT".to_string()),
    ] {
        let row = adw::ActionRow::builder().title(k).build();
        let l = gtk::Label::new(Some(&v));
        l.add_css_class("djie-muted");
        l.set_selectable(true);
        row.add_suffix(&l);
        info.append(&row);
    }
    body.append(&info);

    body.append(&changelog_view());
    root
}

// ---- Riwayat versi ----

fn changelog_view() -> gtk::Widget {
    let releases = djie_core::changelog(crate::i18n::english());
    let current = env!("CARGO_PKG_VERSION");

    let wrap = gtk::Box::new(gtk::Orientation::Vertical, 12);
    wrap.set_margin_top(12);

    let header = gtk::Box::new(gtk::Orientation::Horizontal, 10);
    let title = gtk::Label::builder().label(tr!("Riwayat versi")).xalign(0.0).build();
    title.add_css_class("djie-section-title");
    let count = gtk::Label::new(Some(&tr!("{} rilis", releases.len())));
    count.add_css_class("djie-muted");
    count.set_valign(gtk::Align::Baseline);
    title.set_valign(gtk::Align::Baseline);
    let spacer = gtk::Box::new(gtk::Orientation::Horizontal, 0);
    spacer.set_hexpand(true);
    let toggle_all = gtk::Button::new();
    toggle_all.add_css_class("flat");
    toggle_all.add_css_class("accent");
    header.append(&title);
    header.append(&count);
    header.append(&spacer);
    header.append(&toggle_all);
    wrap.append(&header);

    let list = gtk::ListBox::new();
    list.add_css_class("boxed-list");
    list.set_selection_mode(gtk::SelectionMode::None);
    let mut rows: Vec<adw::ExpanderRow> = Vec::new();
    for (i, r) in releases.iter().enumerate() {
        let row = release_row(r, r.version == current);
        // Rilis terbaru terbuka
        row.set_expanded(i == 0);
        list.append(&row);
        rows.push(row);
    }
    wrap.append(&list);

    // "Buka semua" / "Tutup semua"
    let rows = Rc::new(rows);
    let busy = Rc::new(Cell::new(false));
    let sync = {
        let (rows, b) = (rows.clone(), toggle_all.clone());
        move || {
            let all = !rows.is_empty() && rows.iter().all(|r| r.is_expanded());
            b.set_label(&if all { tr!("Tutup semua") } else { tr!("Buka semua") });
        }
    };
    sync();
    for r in rows.iter() {
        let (s, busy) = (sync.clone(), busy.clone());
        r.connect_expanded_notify(move |_| {
            if !busy.get() {
                s();
            }
        });
    }
    {
        let (rows, s) = (rows.clone(), sync.clone());
        toggle_all.connect_clicked(move |_| {
            let open = !rows.iter().all(|r| r.is_expanded());
            busy.set(true);
            for r in rows.iter() {
                r.set_expanded(open);
            }
            busy.set(false);
            s();
        });
    }
    wrap.upcast()
}

fn release_row(r: &ChangelogRelease, is_current: bool) -> adw::ExpanderRow {
    let changes: usize = r.sections.iter().map(|s| s.items.len()).sum();
    let row = adw::ExpanderRow::builder()
        .title(format!("<b>v{}</b>", gtk::glib::markup_escape_text(&r.version)))
        .use_markup(true)
        .subtitle(gtk::glib::markup_escape_text(&format!("{}  ·  {}", local_date(&r.date), tr!("{} perubahan", changes))))
        .build();
    if is_current {
        let badge = gtk::Label::new(Some(&tr!("VERSI INI")));
        badge.add_css_class("djie-badge");
        badge.add_css_class("current");
        badge.set_valign(gtk::Align::Center);
        row.add_suffix(&badge);
        row.add_css_class("djie-current-release");
    }

    let content = gtk::Box::new(gtk::Orientation::Vertical, 12);
    content.set_margin_top(12);
    content.set_margin_bottom(14);
    content.set_margin_start(16);
    content.set_margin_end(16);
    if let Some(s) = &r.summary {
        let l = md_label(s);
        l.add_css_class("djie-muted");
        content.append(&l);
    }
    for sec in &r.sections {
        let sb = gtk::Box::new(gtk::Orientation::Vertical, 6);
        let badge = gtk::Label::new(Some(&sec.title.to_uppercase()));
        badge.add_css_class("djie-badge");
        badge.add_css_class(section_class(&sec.title));
        badge.set_halign(gtk::Align::Start);
        sb.append(&badge);
        for item in &sec.items {
            sb.append(&bullet(&item.text, false));
            for c in &item.children {
                sb.append(&bullet(c, true));
            }
        }
        content.append(&sb);
    }
    // Isi ditaruh di baris tanpa sorotan klik
    let holder = gtk::ListBoxRow::builder().activatable(false).selectable(false).child(&content).build();
    row.add_row(&holder);
    row
}

fn bullet(text: &str, child: bool) -> gtk::Widget {
    let b = gtk::Box::new(gtk::Orientation::Horizontal, 8);
    if child {
        b.set_margin_start(18);
    }
    let dot = gtk::Label::new(Some("•"));
    dot.set_valign(gtk::Align::Start);
    dot.add_css_class("djie-muted");
    let l = md_label(text);
    if child {
        l.add_css_class("djie-muted");
    }
    b.append(&dot);
    b.append(&l);
    b.upcast()
}

fn md_label(text: &str) -> gtk::Label {
    let l = gtk::Label::builder().wrap(true).wrap_mode(gtk::pango::WrapMode::WordChar).xalign(0.0).hexpand(true).selectable(true).build();
    l.set_markup(&md_to_pango(text));
    l
}

fn section_class(title: &str) -> &'static str {
    match title.to_lowercase().as_str() {
        "baru" | "new" => "new",
        "diperbaiki" | "fixed" => "fixed",
        _ => "changed",
    }
}

fn esc(s: &str) -> String {
    gtk::glib::markup_escape_text(s).to_string()
}

/// Markdown inline (**tebal**, `kode`, [tautan](url)) → Pango markup; sisa teks di-escape.
pub fn md_to_pango(s: &str) -> String {
    let mut out = String::with_capacity(s.len() + 16);
    let mut rest = s;
    while !rest.is_empty() {
        if let Some(after) = rest.strip_prefix("**") {
            if let Some(end) = after.find("**") {
                out.push_str("<b>");
                out.push_str(&md_to_pango(&after[..end]));
                out.push_str("</b>");
                rest = &after[end + 2..];
                continue;
            }
        }
        if let Some(after) = rest.strip_prefix('`') {
            if let Some(end) = after.find('`') {
                out.push_str("<tt>");
                out.push_str(&esc(&after[..end]));
                out.push_str("</tt>");
                rest = &after[end + 1..];
                continue;
            }
        }
        if let Some(after) = rest.strip_prefix('[') {
            if let Some(close) = after.find("](") {
                if let Some(end) = after[close + 2..].find(')') {
                    let label = &after[..close];
                    let url = &after[close + 2..close + 2 + end];
                    if !label.contains('[') && !url.contains(char::is_whitespace) {
                        out.push_str(&format!("<a href=\"{}\">{}</a>", esc(url), md_to_pango(label)));
                        rest = &after[close + 3 + end..];
                        continue;
                    }
                }
            }
        }
        // Salin sampai penanda berikutnya
        let first = rest.chars().next().map(char::len_utf8).unwrap_or(1);
        let next = rest[first..].find(['*', '`', '[']).map(|i| i + first).unwrap_or(rest.len());
        out.push_str(&esc(&rest[..next]));
        rest = &rest[next..];
    }
    out
}

/// "2026-12-01" → "1 Des 2026" / "1 Dec 2026"
fn local_date(iso: &str) -> String {
    const ID: [&str; 12] = ["Jan", "Feb", "Mar", "Apr", "Mei", "Jun", "Jul", "Agu", "Sep", "Okt", "Nov", "Des"];
    const EN: [&str; 12] = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"];
    let p: Vec<&str> = iso.trim().split('-').collect();
    let (Some(y), Some(m), Some(d)) = (p.first(), p.get(1).and_then(|m| m.parse::<usize>().ok()), p.get(2).and_then(|d| d.parse::<u32>().ok())) else {
        return iso.to_string();
    };
    if !(1..=12).contains(&m) {
        return iso.to_string();
    }
    let months = if crate::i18n::english() { EN } else { ID };
    format!("{d} {} {y}", months[m - 1])
}

#[cfg(test)]
mod tests {
    use super::md_to_pango;

    #[test]
    fn inline_markdown() {
        assert_eq!(md_to_pango("**Baru** `a<b>` & [web](https://x.y/?a=1&b=2)"),
            "<b>Baru</b> <tt>a&lt;b&gt;</tt> &amp; <a href=\"https://x.y/?a=1&amp;b=2\">web</a>");
        assert_eq!(md_to_pango("2 * 3 [x] `"), "2 * 3 [x] `");
        assert_eq!(md_to_pango("🐧 **Linux (beta)** — ok"), "🐧 <b>Linux (beta)</b> — ok");
    }

    /// Semua teks CHANGELOG (ID & EN) harus jadi Pango markup yang valid.
    #[test]
    fn whole_changelog_is_valid_markup() {
        for english in [false, true] {
            let releases = djie_core::changelog(english);
            assert!(!releases.is_empty());
            for r in releases {
                let texts = r.summary.iter().cloned().chain(r.sections.iter().flat_map(|s| {
                    s.items.iter().flat_map(|i| std::iter::once(i.text.clone()).chain(i.children.iter().cloned()))
                }));
                for t in texts {
                    let m = md_to_pango(&t);
                    // <a> hanya dikenal GtkLabel, bukan parser Pango
                    let plain = m.replace("</a>", "</span>").replace("<a href=", "<span font_family=");
                    assert!(gtk::pango::parse_markup(&plain, '\0').is_ok(), "v{}: {m}", r.version);
                }
            }
        }
    }
}
