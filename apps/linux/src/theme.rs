//! Warna brand, CSS app, tema terminal, dan swatch warna host.

use gtk::prelude::*;
use gtk::{gdk, glib};

pub const HOST_COLORS: [&str; 16] = [
    "#3FD0B4", "#22C55E", "#84CC16", "#EAB308", "#F2A65A", "#F97316", "#F0616D", "#E11D48", "#E879C6", "#C084FC",
    "#9D7CF2", "#6366F1", "#5B9CF5", "#06B6D4", "#14B8A6", "#94A3B8",
];

const CSS: &str = r#"
@define-color accent_color #22A890;
@define-color accent_bg_color #3FD0B4;
@define-color accent_fg_color #0B0E13;

.djie-hero { font-size: 28px; font-weight: 800; }
.djie-tagline { font-family: monospace; font-size: 15px; opacity: .7; }
.djie-title { font-size: 24px; font-weight: 800; }
.djie-muted { opacity: .65; }
.djie-hint { font-size: 12px; opacity: .55; }
.djie-error { color: @error_color; font-size: 12px; }
.djie-brand { font-weight: 800; font-size: 16px; }

.djie-sidebar row { border-radius: 8px; margin: 1px 6px; padding: 6px 8px; }

.djie-card {
  border-radius: 14px;
  padding: 14px;
  background: alpha(@view_fg_color, .04);
  border: 1px solid alpha(@view_fg_color, .08);
  transition: background 120ms ease, border-color 120ms ease;
}
.djie-card:hover { background: alpha(@view_fg_color, .07); border-color: alpha(#3FD0B4, .55); }
.djie-card-title { font-weight: 700; font-size: 14px; }
.djie-card-addr { font-family: monospace; font-size: 12px; opacity: .65; }
.djie-chip {
  font-size: 11px; padding: 2px 8px; border-radius: 99px;
  background: alpha(@view_fg_color, .07);
}
.djie-kicker { font-family: monospace; font-size: 11px; font-weight: 700; letter-spacing: 2px; color: #22A890; }
.djie-step { min-width: 22px; min-height: 22px; border-radius: 99px; font-size: 11px; font-weight: 800; background: alpha(#3FD0B4, .2); color: #1E9E86; }
.djie-stat { font-size: 22px; font-weight: 800; }
.djie-card-alert { border-color: alpha(#F0616D, .55); }
.djie-chip.offline { background: alpha(#F0616D, .18); color: #D0404D; }
.djie-chip.warn { background: alpha(#F2A65A, .22); color: #C0702A; }
.djie-abbr { font-weight: 800; font-size: 12px; }
.djie-split { background: alpha(@view_fg_color, .12); }
.djie-split.broadcasting { background: #F2A65A; }
.djie-pane-head { padding: 3px 8px; font-size: 12px; background: @headerbar_bg_color; }
.djie-ac > contents { padding: 4px; }
.djie-ac-list { background: transparent; }
.djie-ac-list row { padding: 3px 6px; border-radius: 6px; }
.djie-chip.team { background: alpha(#5B9CF5, .18); color: #3A78D8; }
.djie-side-head { padding: 2px 10px; margin: 6px 6px 0 6px; min-height: 0; font-size: 10px; font-weight: 700; letter-spacing: 1px; opacity: .55; }
.djie-side-head:hover { opacity: .85; }
.djie-col-head { padding: 0 12px 6px 12px; font-size: 10px; font-weight: 700; letter-spacing: .6px; opacity: .5; }
.djie-col-row { padding: 6px 12px; min-height: 34px; }
.djie-port { padding: 1px 8px; min-height: 0; border-radius: 99px; font-family: monospace; font-size: 11px; color: #2496ED; background: alpha(#2496ED, .12); }
.djie-section-title { font-size: 18px; font-weight: 800; }
.djie-badge { font-size: 10px; font-weight: 800; letter-spacing: 1px; padding: 2px 8px; border-radius: 6px; }
.djie-badge.new { background: alpha(#3FD0B4, .18); color: #1E9E86; }
.djie-badge.fixed { background: alpha(#F2A65A, .2); color: #C0702A; }
.djie-badge.changed { background: alpha(#9D7CF2, .18); color: #7C5CD6; }
.djie-badge.current { background: alpha(#5B9CF5, .18); color: #3A78D8; }
.djie-current-release { box-shadow: inset 3px 0 alpha(#3FD0B4, .7); }
.djie-chip.online { background: alpha(#4ADE80, .18); color: #22A85A; }
.djie-group { font-weight: 700; font-size: 12px; letter-spacing: 1px; opacity: .55; margin-top: 8px; }
.djie-mono { font-family: monospace; }
.djie-pubkey { font-family: monospace; font-size: 11px; padding: 10px; border-radius: 10px; background: alpha(@view_fg_color, .06); }
.djie-swatch { padding: 2px; min-width: 22px; min-height: 22px; border-radius: 99px; border: 2px solid transparent; }
.djie-swatch:checked { border-color: @view_fg_color; background: transparent; }
vte-terminal { padding: 6px 10px; }
"#;

pub fn load_css() {
    let provider = gtk::CssProvider::new();
    provider.load_from_string(CSS);
    if let Some(display) = gdk::Display::default() {
        gtk::style_context_add_provider_for_display(&display, &provider, gtk::STYLE_PROVIDER_PRIORITY_APPLICATION);
    }
    apply_scheme();
    apply_style();
    adw::StyleManager::default().connect_dark_notify(|_| apply_style());
}

pub fn rgba(hex: &str) -> gdk::RGBA {
    gdk::RGBA::parse(hex).unwrap_or(gdk::RGBA::new(0.58, 0.64, 0.72, 1.0))
}

/// Kotak bulat berwarna dengan ikon di tengah (ikon kartu host).
pub fn color_tile(hex: &str, icon: &str, size: i32) -> gtk::Overlay {
    let color = rgba(hex);
    let area = gtk::DrawingArea::builder().content_width(size).content_height(size).build();
    area.set_draw_func(move |_, cr, w, h| {
        let (w, h) = (w as f64, h as f64);
        let r = (w.min(h) * 0.28).max(4.0);
        cr.new_sub_path();
        cr.arc(w - r, r, r, -std::f64::consts::FRAC_PI_2, 0.0);
        cr.arc(w - r, h - r, r, 0.0, std::f64::consts::FRAC_PI_2);
        cr.arc(r, h - r, r, std::f64::consts::FRAC_PI_2, std::f64::consts::PI);
        cr.arc(r, r, r, std::f64::consts::PI, 1.5 * std::f64::consts::PI);
        cr.close_path();
        cr.set_source_rgba(color.red() as f64, color.green() as f64, color.blue() as f64, 0.22);
        let _ = cr.fill_preserve();
        cr.set_source_rgba(color.red() as f64, color.green() as f64, color.blue() as f64, 0.9);
        cr.set_line_width(1.5);
        let _ = cr.stroke();
    });
    let overlay = gtk::Overlay::new();
    overlay.set_child(Some(&area));
    let img = gtk::Image::from_icon_name(icon);
    img.set_pixel_size(size / 2);
    overlay.add_overlay(&img);
    overlay.set_valign(gtk::Align::Center);
    overlay
}

/// Lingkaran warna penuh (pemilih warna host).
pub fn dot(hex: &str, size: i32) -> gtk::DrawingArea {
    let color = rgba(hex);
    let area = gtk::DrawingArea::builder().content_width(size).content_height(size).build();
    area.set_draw_func(move |_, cr, w, h| {
        let r = (w.min(h) as f64) / 2.0;
        cr.arc(w as f64 / 2.0, h as f64 / 2.0, r, 0.0, 2.0 * std::f64::consts::PI);
        cr.set_source_rgba(color.red() as f64, color.green() as f64, color.blue() as f64, 1.0);
        let _ = cr.fill();
    });
    area
}

/// Logo app (PNG ikut dalam binary).
pub fn logo(size: i32) -> gtk::Image {
    let bytes = glib::Bytes::from_static(include_bytes!("../data/icons/com.djieshell.app.png"));
    let img = match gdk::Texture::from_bytes(&bytes) {
        Ok(t) => gtk::Image::from_paintable(Some(&t)),
        Err(_) => gtk::Image::from_icon_name("utilities-terminal-symbolic"),
    };
    img.set_pixel_size(size);
    img
}

// ---- Tema terminal (sama dengan versi Mac) ----

pub struct TermTheme {
    pub id: &'static str,
    pub name: &'static str,
    pub bg: &'static str,
    pub fg: &'static str,
    pub accent: &'static str,
    pub ansi: [&'static str; 16],
}

pub const TERM_THEMES: [TermTheme; 7] = [
    TermTheme { id: "djie", name: "Djie Night", bg: "#0B0E13", fg: "#E6EDF3", accent: "#3FD0B4",
        ansi: ["#1B212A", "#F0616D", "#8BD450", "#F2C55A", "#5B9CF5", "#B48CF2", "#3FD0B4", "#C9D1D9",
               "#4B5563", "#FF7B86", "#A6E36E", "#FFD77A", "#7DB3FF", "#CBA6FF", "#6EE7CF", "#FFFFFF"] },
    TermTheme { id: "ocean", name: "Deep Ocean", bg: "#0A1628", fg: "#D6E4F5", accent: "#5B9CF5",
        ansi: ["#14243B", "#F07178", "#9ADE7B", "#FFCB6B", "#5B9CF5", "#C792EA", "#4FD6E8", "#C3D3E8",
               "#3B4E6B", "#FF8B92", "#B5F09A", "#FFDB8E", "#82B6FF", "#DDB3FF", "#7DE8F5", "#FFFFFF"] },
    TermTheme { id: "violet", name: "Violet Dusk", bg: "#14101F", fg: "#E9E2F7", accent: "#9D7CF2",
        ansi: ["#221B33", "#FF6B8B", "#7EE0A2", "#F5D07A", "#7A9CFF", "#C49BFF", "#6FD9E0", "#D9D0EC",
               "#4A4063", "#FF8FA8", "#9FF0BC", "#FFE19C", "#9DB6FF", "#DCBDFF", "#93EBF0", "#FFFFFF"] },
    TermTheme { id: "forest", name: "Forest Mist", bg: "#0E1612", fg: "#DCEADF", accent: "#7FD18B",
        ansi: ["#1A2620", "#E5786D", "#7FD18B", "#E3C76A", "#6FA8DC", "#C59AD9", "#6CCFBF", "#C8D8CC",
               "#3E5247", "#F2958B", "#A0E3A9", "#F0DA8E", "#93C1E8", "#D8B6E6", "#8FE0D3", "#FFFFFF"] },
    TermTheme { id: "ember", name: "Ember", bg: "#17110E", fg: "#F2E6DC", accent: "#F2A65A",
        ansi: ["#271D18", "#F0616D", "#B6D46B", "#F2A65A", "#7BA7E0", "#D88AC0", "#68C6B8", "#E0D2C5",
               "#544036", "#FF8590", "#CBE68C", "#FFC07E", "#9CC0F0", "#EBA6D4", "#8ADBCE", "#FFFFFF"] },
    TermTheme { id: "paper", name: "Paper Light", bg: "#F7F6F2", fg: "#24262B", accent: "#0F9D84",
        ansi: ["#24262B", "#C8323F", "#3C8A2E", "#A86E00", "#2462C4", "#8A3FC0", "#0F8C80", "#C7C4BC",
               "#6B6E75", "#E04452", "#4FA63F", "#C48612", "#3A7BE0", "#A257D9", "#18A898", "#F7F6F2"] },
    TermTheme { id: "sand", name: "Sand", bg: "#F3EDE2", fg: "#3A3226", accent: "#C46F2E",
        ansi: ["#3A3226", "#B83A3A", "#5E8A2E", "#B07A12", "#3567A8", "#8E4C9E", "#2F8A86", "#CFC6B6",
               "#7A6F5E", "#D14F4F", "#73A33C", "#CC921F", "#4A80C4", "#A865B8", "#3BA39E", "#F3EDE2"] },
];

/// Tanpa pilihan tema: ikut mode app (gelap → Djie Night, terang → Paper Light).
pub fn term_theme(id: Option<&str>) -> &'static TermTheme {
    if let Some(t) = TERM_THEMES.iter().find(|t| Some(t.id) == id) {
        return t;
    }
    if adw::StyleManager::default().is_dark() { &TERM_THEMES[0] } else { &TERM_THEMES[5] }
}

pub fn apply_term_theme(term: &vte::Terminal, id: Option<&str>) {
    use vte::prelude::*;
    let t = term_theme(id);
    let palette: Vec<gdk::RGBA> = t.ansi.iter().map(|c| rgba(c)).collect();
    let refs: Vec<&gdk::RGBA> = palette.iter().collect();
    term.set_colors(Some(&rgba(t.fg)), Some(&rgba(t.bg)), &refs);
    term.set_color_cursor(Some(&rgba(t.accent)));
    let mut sel = rgba(t.accent);
    sel.set_alpha(0.35);
    term.set_color_highlight(Some(&sel));
}

// ---- Gaya tema: "Tenang" (default) & "Aurora" (tema lama), sama dengan macOS ----

#[derive(Clone, Copy, PartialEq, Eq)]
pub enum Style {
    Calm,
    Aurora,
}

fn style_path() -> std::path::PathBuf {
    crate::config::data_dir().join("themeStyle")
}

pub fn style() -> Style {
    if std::fs::read_to_string(style_path()).unwrap_or_default().trim() == "aurora" { Style::Aurora } else { Style::Calm }
}

pub fn set_style(s: Style) {
    let _ = std::fs::write(style_path(), if s == Style::Aurora { "aurora" } else { "calm" });
    apply_style();
}

/// Tampilan: "system" | "light" | "dark".
fn scheme_path() -> std::path::PathBuf {
    crate::config::data_dir().join("appearance")
}

pub fn scheme() -> String {
    let s = std::fs::read_to_string(scheme_path()).unwrap_or_default().trim().to_string();
    if s == "light" || s == "dark" { s } else { "system".into() }
}

pub fn set_scheme(s: &str) {
    let _ = std::fs::write(scheme_path(), s);
    apply_scheme();
}

pub fn apply_scheme() {
    let sm = adw::StyleManager::default();
    sm.set_color_scheme(match scheme().as_str() {
        "light" => adw::ColorScheme::ForceLight,
        "dark" => adw::ColorScheme::ForceDark,
        _ => adw::ColorScheme::Default,
    });
}

thread_local! {
    static STYLE_PROVIDER: gtk::CssProvider = gtk::CssProvider::new();
}

/// Warna ikon sidebar per halaman (gaya Aurora); di gaya Tenang ikon monokrom.
pub const SECTION_COLORS: &[(&str, &str)] = &[
    ("dashboard", "#F59E0B"),
    ("hosts", "#3B82F6"),
    ("server-admin", "#64748B"),
    ("docker", "#2496ED"),
    ("sftp", "#06B6D4"),
    ("database", "#8B5CF6"),
    ("keychain", "#EAB308"),
    ("known-hosts", "#10B981"),
    ("forwarding", "#F97316"),
    ("team", "#22C55E"),
    ("snippets", "#6366F1"),
    ("logs", "#14B8A6"),
    ("donate", "#EC4899"),
    ("about", "#94A3B8"),
];

fn style_css(style: Style, dark: bool) -> String {
    let mut css = String::new();
    match (style, dark) {
        (Style::Calm, true) => css.push_str(
            "@define-color window_bg_color #161618; @define-color view_bg_color #161618; @define-color headerbar_bg_color #161618;
             @define-color sidebar_bg_color #1C1C1F; @define-color card_bg_color #1E1F22; @define-color popover_bg_color #1E1F22; @define-color dialog_bg_color #1E1F22;",
        ),
        (Style::Calm, false) => css.push_str(
            "@define-color window_bg_color #F5F5F7; @define-color view_bg_color #F5F5F7; @define-color headerbar_bg_color #F5F5F7;
             @define-color sidebar_bg_color #FFFFFF; @define-color card_bg_color #FFFFFF; @define-color popover_bg_color #FFFFFF; @define-color dialog_bg_color #FFFFFF;",
        ),
        (Style::Aurora, true) => css.push_str(
            "@define-color window_bg_color #0B0E13; @define-color view_bg_color #0B0E13; @define-color headerbar_bg_color #0B0E13;
             @define-color sidebar_bg_color #0F131A; @define-color card_bg_color alpha(white, .045); @define-color popover_bg_color #141922; @define-color dialog_bg_color #141922;",
        ),
        (Style::Aurora, false) => css.push_str(
            "@define-color window_bg_color #F4F6F9; @define-color view_bg_color #F4F6F9; @define-color headerbar_bg_color #F4F6F9;
             @define-color sidebar_bg_color #FBFCFD; @define-color card_bg_color #FFFFFF; @define-color popover_bg_color #FFFFFF; @define-color dialog_bg_color #FFFFFF;",
        ),
    }
    match style {
        Style::Calm => css.push_str(
            "
            .djie-card { background: @card_bg_color; border: 1px solid alpha(@view_fg_color, .07); box-shadow: none; }
            .djie-card:hover { background: @card_bg_color; border-color: alpha(#3FD0B4, .45); }
            .djie-sidebar row image { color: alpha(@window_fg_color, .72); }
            .djie-sidebar row:selected { background: alpha(#3FD0B4, .14); }
            .djie-sidebar row:selected image { color: #3FD0B4; }
            button.suggested-action { box-shadow: none; }
            ",
        ),
        Style::Aurora => {
            css.push_str(&format!(
                "
                .djie-pages {{ background-image: radial-gradient(ellipse at 12% 0%, alpha(#3FD0B4, {a}) 0%, transparent 45%),
                                                  radial-gradient(ellipse at 95% 10%, alpha(#5B9CF5, {a}) 0%, transparent 40%),
                                                  radial-gradient(ellipse at 60% 100%, alpha(#9D7CF2, {b}) 0%, transparent 45%); }}
                .djie-card {{ background: @card_bg_color; border: 1px solid alpha(@view_fg_color, .08); box-shadow: 0 1px 2px alpha(black, .12); }}
                .djie-card:hover {{ border-color: alpha(#3FD0B4, .55); box-shadow: 0 4px 18px alpha(#3FD0B4, .14); }}
                button.suggested-action {{ box-shadow: 0 3px 10px alpha(#3FD0B4, .3); }}
                .djie-sidebar row:selected {{ background: alpha(#3FD0B4, .16); }}
                ",
                a = if dark { ".10" } else { ".08" },
                b = if dark { ".08" } else { ".06" },
            ));
            for (id, c) in SECTION_COLORS {
                css.push_str(&format!(".djie-sidebar row.sec-{id} image {{ color: {c}; }}\n"));
            }
        }
    }
    css
}

/// Muat ulang CSS gaya (saat gaya atau mode terang/gelap berganti).
pub fn apply_style() {
    let dark = adw::StyleManager::default().is_dark();
    STYLE_PROVIDER.with(|p| {
        p.load_from_string(&style_css(style(), dark));
        if let Some(display) = gdk::Display::default() {
            gtk::style_context_add_provider_for_display(&display, p, gtk::STYLE_PROVIDER_PRIORITY_APPLICATION + 1);
        }
    });
}

/// Kartu host diberi rona warna host 16% (gaya Tenang).
pub fn tint_card(card: &impl IsA<gtk::Widget>, hex: &str) {
    if style() != Style::Calm {
        return;
    }
    let p = gtk::CssProvider::new();
    p.load_from_string(&format!(".djie-card {{ background: mix(@card_bg_color, {hex}, 0.16); }} .djie-card:hover {{ background: mix(@card_bg_color, {hex}, 0.22); }}"));
    #[allow(deprecated)]
    card.style_context().add_provider(&p, gtk::STYLE_PROVIDER_PRIORITY_APPLICATION + 2);
}
