using System;
using System.Linq;
using System.Threading.Tasks;
using Microsoft.UI.Text;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;

namespace DjieShell.Views;

/// <summary>Semua pengaturan app di satu tempat — sama dengan SettingsView.swift.</summary>
internal sealed class SettingsPage : PageBase
{
    private readonly StackPanel _body = Ui.Col(18);

    public SettingsPage() : base("update")
    {
        Children.Add(Ui.Scroll(_body));
        Render();
    }

    protected override void Render()
    {
        _body.Children.Clear();
        _body.MaxWidth = 860;
        _body.HorizontalAlignment = HorizontalAlignment.Left;
        _body.Children.Add(Ui.Header(L.T("Pengaturan"), L.T("Tampilan, terminal, dan keamanan Djie Shell")));
        _body.Children.Add(AppearanceCard());
        _body.Children.Add(TerminalCard());
        _body.Children.Add(SecurityCard());
        _body.Children.Add(UpdatesCard());
        Ui.StaggerIn(_body, 0);
    }

    private static Border Card(string title, string glyph, string tint, params UIElement?[] rows)
    {
        var col = Ui.Col(14, Ui.Row(8, Ui.TintIcon(glyph, tint, 22, 11, 6), Ui.Text(title, 14, FontWeights.SemiBold)));
        foreach (var r in rows) if (r != null) col.Children.Add(r);
        return Ui.Card(col, 16, 14);
    }

    private static UIElement Label(string title, string detail) =>
        Ui.Col(2, Ui.Text(title, 13, FontWeights.Medium), Ui.Secondary(detail, 11.5, true));

    private static Grid SettingRow(string title, string detail, UIElement control)
    {
        if (control is FrameworkElement fe) fe.VerticalAlignment = VerticalAlignment.Center;
        return Ui.Columns("*,Auto", 16, Label(title, detail), control);
    }

    private static UIElement Line() => new Border { Height = 1, Background = Theme.CardStroke };

    private static ComboBox Combo(string[] items, int selected, Action<int> changed, double minWidth = 180)
    {
        var c = new ComboBox { MinWidth = minWidth };
        foreach (var i in items) c.Items.Add(i);
        c.SelectedIndex = selected;
        c.SelectionChanged += (_, _) => { if (c.SelectedIndex >= 0) changed(c.SelectedIndex); };
        return c;
    }

    private static ToggleSwitch Switch(bool on, Action<bool> changed)
    {
        var t = new ToggleSwitch { IsOn = on, OnContent = "", OffContent = "", MinWidth = 0 };
        t.Toggled += (_, _) => changed(t.IsOn);
        return t;
    }

    // MARK: Tampilan

    private UIElement AppearanceCard()
    {
        var styles = Ui.Row(10);
        foreach (var (id, title) in Theme.Styles)
        {
            var active = Theme.StyleId == id;
            var content = Ui.Col(6, StylePreview(id), Ui.Text(L.T(title), 12, FontWeights.SemiBold));
            var b = Ui.Plain(content, () => M.SetThemeStyle(id), new Thickness(6));
            b.BorderBrush = active ? Theme.AccentBrush : Theme.CardStroke;
            b.BorderThickness = new Thickness(active ? 2 : 1);
            b.CornerRadius = new CornerRadius(10);
            styles.Children.Add(b);
        }

        string[] modes = ["system", "light", "dark"];
        var mode = Combo([L.T("Ikuti sistem"), L.T("Terang"), L.T("Gelap")], Array.IndexOf(modes, M.Appearance), i => M.SetAppearance(modes[i]));
        var lang = Combo(L10n.Choices.Select(L10n.Title).ToArray(), Array.IndexOf(L10n.Choices, L10n.Choice), i => _ = ShellPage.SetLanguage(L10n.Choices[i]));

        return Card(L.T("Tampilan"), G.Sparkle, "#6366F1",
            Ui.Col(10, Label(L.T("Gaya tema"), L.T("Tenang ala app native, Elegan yang hangat, atau Aurora dengan gradien & cahaya")), styles),
            Line(),
            SettingRow(L.T("Mode"), L.T("Terang, gelap, atau ikuti Windows"), mode),
            Line(),
            SettingRow("Bahasa / Language", L.T("Bahasa diterapkan setelah app dibuka ulang"), lang));
    }

    private static UIElement StylePreview(string id)
    {
        var (bg, side, bar) = Theme.PreviewColors(id);
        var lines = Ui.Col(4,
            new Border { Width = 34, Height = 5, CornerRadius = new CornerRadius(3), Background = bar },
            new Border { Width = 50, Height = 4, CornerRadius = new CornerRadius(2), Background = Theme.Brush("#FFFFFF", 0.18) },
            new Border { Width = 40, Height = 4, CornerRadius = new CornerRadius(2), Background = Theme.Brush("#FFFFFF", 0.12) });
        lines.Margin = new Thickness(0, 2, 0, 0);
        var inner = Ui.Row(5, new Border { Width = 22, CornerRadius = new CornerRadius(3), Background = side }, lines);
        return new Border { Width = 120, Height = 62, CornerRadius = new CornerRadius(7), Background = bg, Padding = new Thickness(6), Child = inner };
    }

    // MARK: Terminal

    private UIElement TerminalCard()
    {
        var current = Settings.Str(Settings.TerminalTheme);
        var grid = new VariableSizedWrapGrid { Orientation = Orientation.Horizontal, ItemWidth = 158, ItemHeight = 84 };
        grid.Children.Add(Swatch(L.T("Otomatis (ikut mode)"), TerminalThemes.Auto, string.IsNullOrEmpty(current), null));
        foreach (var t in TerminalThemes.All) grid.Children.Add(Swatch(t.Name, t, current == t.Id, t.Id));

        var sizes = TerminalThemes.FontSizes;
        var font = Combo(sizes.Select(s => $"{s} pt").ToArray(), Array.IndexOf(sizes, TerminalThemes.FontSize), i =>
        {
            Settings.Set(Settings.TerminalFontSize, sizes[i]);
            M.ApplyTerminalLook();
        }, 110);

        var ac = Switch(Settings.Bool(Settings.Autocomplete, true), on => { Settings.Set(Settings.Autocomplete, on); M.ApplyTerminalLook(); });
        var putty = Switch(Settings.Bool(Settings.PuttyMouse, true), on => { Settings.Set(Settings.PuttyMouse, on); M.ApplyTerminalLook(); });
        var clear = Ui.Secondary(L.T("Hapus riwayat"), G.Delete, async () =>
        {
            if (await Ui.Confirm(L.T("Hapus semua riwayat perintah?"), L.T("Riwayat hanya tersimpan di PC ini dan dipakai untuk saran autocomplete."), L.T("Hapus")))
            {
                CommandHistory.Clear();
                M.ApplyTerminalLook();
                Render();
            }
        });
        clear.IsEnabled = CommandHistory.Count > 0;

        return Card(L.T("Terminal"), G.Code, "#10B981",
            Ui.Col(8, Label(L.T("Tema terminal bawaan"), L.T("Dipakai host bertema \"Otomatis\". Tema per host tetap bisa diatur di editor host.")), grid),
            Line(),
            SettingRow(L.T("Ukuran font"), L.T("Ctrl + / Ctrl − di terminal untuk sementara, Ctrl + 0 kembali ke ukuran ini"), font),
            Line(),
            SettingRow(L.T("Saran perintah saat mengetik"), L.T("Saran perintah dari riwayat, snippet, dan perintah umum"), ac),
            SettingRow(L.T("Blok = salin, klik kanan = tempel (ala PuTTY)"), L.T("Shift + klik kanan untuk membuka menu ini"), putty),
            SettingRow(L.T("Riwayat perintah"), L.T("{} perintah tersimpan di PC ini", CommandHistory.Count), clear));
    }

    private UIElement Swatch(string name, TerminalThemes.Def d, bool active, string? id)
    {
        var dots = Ui.Row(3);
        for (int i = 1; i < 7; i++) dots.Children.Add(new Border { Width = 8, Height = 8, CornerRadius = new CornerRadius(4), Background = Theme.Brush(d.Ansi[i]) });
        var prompt = Ui.Row(0, Ui.Text("$ ", 11, fg: Theme.Brush(d.Accent), mono: true), Ui.Text("ls -la", 11, fg: Theme.Brush(d.Fg), mono: true));
        var preview = new Border { Background = Theme.Brush(d.Bg), CornerRadius = new CornerRadius(7), Padding = new Thickness(8), Child = Ui.Col(4, prompt, dots) };
        var content = Ui.Col(6, preview, Ui.Text(name, 11.5, active ? FontWeights.SemiBold : FontWeights.Normal));
        var b = Ui.Plain(content, () =>
        {
            Settings.Set(Settings.TerminalTheme, id);
            M.ApplyTerminalLook();
            Render();
        }, new Thickness(6));
        b.Width = 150;
        b.HorizontalContentAlignment = HorizontalAlignment.Stretch;
        b.BorderBrush = active ? Theme.AccentBrush : Theme.CardStroke;
        b.BorderThickness = new Thickness(active ? 2 : 1);
        b.CornerRadius = new CornerRadius(10);
        return b;
    }

    // MARK: Keamanan

    private UIElement SecurityCard()
    {
        var hello = new ToggleSwitch { IsOn = HelloUnlock.HasStoredKey, OnContent = "", OffContent = "", MinWidth = 0, IsEnabled = false };
        _ = EnableHello(hello);
        hello.Toggled += (_, _) => { if (hello.IsOn != HelloUnlock.HasStoredKey) M.EnableHello(hello.IsOn); };
        var modes = Enum.GetValues<AutoLockMode>();
        var auto = Combo(modes.Select(AutoLock.Title).ToArray(), Array.IndexOf(modes, AutoLock.Mode), i => { AutoLock.Mode = modes[i]; M.ApplyAutoLock(); }, 260);
        var lockBtn = Ui.Secondary(L.T("Kunci vault sekarang  (Ctrl+Shift+L)"), G.Lock, M.Lock).With(b => b.HorizontalAlignment = HorizontalAlignment.Left);
        return Card(L.T("Keamanan"), G.Lock, "#F59E0B",
            SettingRow(L.T("Buka dengan Windows Hello"), L.T("Kunci vault disimpan di Credential Manager PC ini"), hello),
            SettingRow(L.T("Kunci otomatis"), L.T("Tanpa ini, app langsung terbuka tanpa master password"), auto),
            lockBtn);
    }

    private static async Task EnableHello(ToggleSwitch t) => t.IsEnabled = await HelloUnlock.IsAvailable() || HelloUnlock.HasStoredKey;

    // MARK: Pembaruan

    private UIElement UpdatesCard()
    {
        UIElement status = M.Update is { } u
            ? Ui.Row(10, Ui.Text(L.T("Versi {} tersedia", u.Version), 13, FontWeights.SemiBold, Theme.AccentBrush), Ui.Primary(L.T("Update sekarang"), G.Download, () => _ = M.InstallUpdate()))
            : Ui.Secondary(L.T("Periksa pembaruan"), G.Refresh, () => _ = M.CheckForUpdates(true));
        return Card(L.T("Pembaruan"), G.Download, "#3B82F6",
            SettingRow(L.T("Versi"), $"Djie Shell {Config.Version}", Ui.Secondary(L.T("Riwayat versi"), G.History, () => M.Navigate(Section.About))),
            status);
    }
}
