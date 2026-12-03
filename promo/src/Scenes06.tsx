import React from "react";
import { AbsoluteFill, Img, interpolate, staticFile, useCurrentFrame, useVideoConfig, spring } from "remotion";
import { AppleIcon, AppWindow, C, Eyebrow, Fade, FONT, GRAD, Kinetic, Logo, MONO, useSpring, WindowsIcon } from "./ui";
import { useV, Wrap } from "./Promo";

type P = { d: number };

// ---------------------------------------------------------------------------
// Ponsel (iPhone / Android) untuk scene mobile & hook

export const Phone: React.FC<{ width: number; src?: string; android?: boolean; children?: React.ReactNode; glow?: string; style?: React.CSSProperties }> = ({
  width,
  src,
  android,
  children,
  glow = C.teal,
  style,
}) => {
  const r = width * (android ? 0.15 : 0.17);
  return (
    <div
      style={{
        width,
        height: width * 2.16,
        borderRadius: r,
        padding: width * 0.035,
        background: "linear-gradient(160deg, #2b3242, #0b0e14 40%, #1a1f2b)",
        boxShadow: `0 0 0 1px rgba(255,255,255,0.1), 0 70px 120px -40px rgba(0,0,0,0.9), 0 30px 120px -40px ${glow}`,
        position: "relative",
        ...style,
      }}
    >
      <div style={{ position: "relative", width: "100%", height: "100%", borderRadius: r - width * 0.03, overflow: "hidden", background: "#0b0e13" }}>
        {src ? <Img src={staticFile(src)} style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "top" }} /> : children}
        {android ? (
          <div style={{ position: "absolute", top: width * 0.035, left: "50%", width: width * 0.045, height: width * 0.045, marginLeft: -width * 0.0225, borderRadius: "50%", background: "#000" }} />
        ) : (
          !src && <div style={{ position: "absolute", top: width * 0.03, left: "50%", width: width * 0.32, height: width * 0.09, marginLeft: -width * 0.16, borderRadius: width, background: "#000" }} />
        )}
      </div>
    </div>
  );
};

/** Terminal SSH di layar Android (digambar, karena app Android belum ada). */
const AndroidTerminal: React.FC<{ width: number; typedFrom?: number }> = ({ width, typedFrom = 30 }) => {
  const frame = useCurrentFrame();
  const fs = width / 26;
  const cmd = "sudo systemctl restart api";
  const n = Math.max(0, Math.min(cmd.length, Math.floor((frame - typedFrom) / 2.2)));
  const p = (t: string) => (
    <span>
      <span style={{ color: C.teal }}>ubuntu@prod-api</span>:<span style={{ color: C.blue }}>~</span>$ {t}
    </span>
  );
  return (
    <div style={{ position: "absolute", inset: 0, display: "flex", flexDirection: "column", fontFamily: MONO, color: "#cfe0ee" }}>
      <div style={{ display: "flex", justifyContent: "space-between", padding: `${fs * 1.2}px ${fs * 1.4}px ${fs * 0.5}px`, fontSize: fs * 0.95, fontFamily: FONT, fontWeight: 600 }}>
        <span>09:41</span>
        <span>▴ ▮</span>
      </div>
      <div style={{ display: "flex", gap: fs * 0.5, padding: `${fs * 0.4}px ${fs}px` }}>
        {["prod-api", "prod-db", "+"].map((t, i) => (
          <span key={t} style={{ fontSize: fs * 0.8, padding: `${fs * 0.3}px ${fs * 0.6}px`, borderRadius: fs * 0.5, background: i === 0 ? "rgba(63,208,180,0.2)" : "rgba(255,255,255,0.07)", color: i === 0 ? C.teal : "#9aa6b8" }}>
            {t}
          </span>
        ))}
      </div>
      <div style={{ flex: 1, padding: `${fs * 0.6}px ${fs}px`, fontSize: fs * 0.85, lineHeight: 1.65 }}>
        <div>{p("uptime")}</div>
        <div style={{ color: "#5c6678" }}>up 41 days, load 0.42</div>
        <div>{p("docker ps")}</div>
        <div><span style={{ color: "#8bd450" }}>api</span> <span style={{ color: "#5c6678" }}>Up 3 days</span></div>
        <div><span style={{ color: "#8bd450" }}>nginx</span> <span style={{ color: "#5c6678" }}>Up 3 days</span></div>
        <div><span style={{ color: "#8bd450" }}>redis</span> <span style={{ color: "#5c6678" }}>Up 3 days</span></div>
        <div>
          {p(cmd.slice(0, n))}
          <span style={{ color: C.teal, opacity: Math.floor(frame / 15) % 2 ? 0 : 1 }}>▍</span>
        </div>
      </div>
      <div style={{ display: "grid", gridTemplateColumns: "repeat(6, 1fr)", gap: fs * 0.4, padding: `${fs * 0.6}px ${fs * 0.8}px ${fs * 1.2}px`, background: "rgba(255,255,255,0.03)" }}>
        {["esc", "tab", "ctrl", "↑", "↓", "⌨︎"].map((k) => (
          <span key={k} style={{ textAlign: "center", fontSize: fs * 0.75, padding: `${fs * 0.45}px 0`, borderRadius: fs * 0.4, background: "rgba(255,255,255,0.08)" }}>
            {k}
          </span>
        ))}
      </div>
    </div>
  );
};

// ---------------------------------------------------------------------------
// 0. Hook: notifikasi "server down" jam 2 pagi → montase cepat → (logo di scene berikut)

const MONTAGE: [string, string, number][] = [
  // gambar, kata besar, aspek
  ["dashboard.jpg", "Dashboard.", 1032 / 1600],
  ["split.jpg", "SSH.", 1032 / 1600],
  ["docker.jpg", "Docker.", 1032 / 1600],
  ["database.jpg", "Database.", 1032 / 1600],
  ["sftp.jpg", "SFTP.", 1032 / 1600],
  ["server-admin.jpg", "Server.", 1032 / 1600],
  ["ios-terminal.png", "Mobile.", 0],
];
export const HOOK_MONTAGE_AT = 78;
export const HOOK_CUT = 9;

export const Hook: React.FC<P> = ({ d }) => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const v = useV();
  const notif = (delay: number, icon: string, title: string, body: string, color: string, y: number) => {
    const s = spring({ frame: frame - delay, fps, config: { damping: 14, stiffness: 140 } });
    const shake = frame - delay > 0 && frame - delay < 10 ? Math.sin((frame - delay) * 2.4) * (10 - (frame - delay)) * 1.4 : 0;
    return (
      <div
        style={{
          position: "absolute",
          left: "50%",
          top: y,
          width: v ? 900 : 760,
          marginLeft: v ? -450 : -380,
          transform: `translateY(${(1 - s) * -160}px) translateX(${shake}px) scale(${0.9 + 0.1 * s})`,
          opacity: s,
          display: "flex",
          gap: 22,
          alignItems: "center",
          padding: "24px 28px",
          borderRadius: 30,
          background: "rgba(28,32,42,0.82)",
          border: "1px solid rgba(255,255,255,0.1)",
          backdropFilter: "blur(20px)",
          boxShadow: `0 40px 80px -30px rgba(0,0,0,0.9), 0 0 80px -30px ${color}`,
          fontFamily: FONT,
        }}
      >
        <div style={{ width: 64, height: 64, borderRadius: 16, background: color, display: "grid", placeItems: "center", fontSize: 34 }}>{icon}</div>
        <div style={{ flex: 1 }}>
          <div style={{ display: "flex", justifyContent: "space-between", color: C.ink, fontSize: 30, fontWeight: 700 }}>
            <span>{title}</span>
            <span style={{ fontSize: 22, color: C.ink3, fontWeight: 500 }}>sekarang</span>
          </div>
          <div style={{ color: C.ink2, fontSize: 25, marginTop: 4 }}>{body}</div>
        </div>
      </div>
    );
  };
  const m = frame - HOOK_MONTAGE_AT;
  const idx = Math.floor(m / HOOK_CUT);
  const inMontage = m >= 0 && idx < MONTAGE.length;
  const intro = interpolate(frame, [HOOK_MONTAGE_AT - 8, HOOK_MONTAGE_AT], [1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const flash = interpolate(m - MONTAGE.length * HOOK_CUT, [0, 3, 12], [0, 0.9, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const clockPulse = 0.5 + 0.5 * Math.sin(frame / 6);
  return (
    <AbsoluteFill style={{ background: "#030406" }}>
      {/* Babak 1: jam 02:13 + notifikasi server bermasalah */}
      <AbsoluteFill style={{ opacity: intro }}>
        <AbsoluteFill style={{ background: "radial-gradient(60% 50% at 50% 40%, rgba(240,97,109,0.16), transparent 70%)", opacity: clockPulse }} />
        <div style={{ position: "absolute", top: v ? 300 : 120, left: 0, right: 0, textAlign: "center", fontFamily: FONT }}>
          <div style={{ fontSize: v ? 60 : 44, color: C.ink2, fontWeight: 500 }}>Selasa, 2 Desember</div>
          <div style={{ fontSize: v ? 260 : 200, fontWeight: 800, letterSpacing: "-0.04em", color: C.ink, lineHeight: 1 }}>02:13</div>
        </div>
        {notif(10, "🔴", "prod-api · DOWN", "Health check gagal 3× berturut-turut", C.red, v ? 820 : 470)}
        {notif(28, "🔥", "prod-db · CPU 98%", "Load 14.2 · disk 91% penuh", C.orange, v ? 990 : 610)}
        {notif(44, "💬", "Bos", "Servernya kenapa?? Customer pada komplain", C.blue, v ? 1160 : 750)}
      </AbsoluteFill>

      {/* Babak 2: montase cepat dengan kata besar */}
      {inMontage && (() => {
        const [src, word, aspect] = MONTAGE[idx];
        const local = m - idx * HOOK_CUT;
        const zoom = 1.18 - local * 0.012;
        const slam = spring({ frame: local, fps, config: { damping: 11, stiffness: 220 } });
        const rgb = Math.max(0, 6 - local) * 2;
        const phone = aspect === 0;
        return (
          <AbsoluteFill style={{ alignItems: "center", justifyContent: "center", overflow: "hidden" }}>
            <AbsoluteFill style={{ background: idx % 2 ? "radial-gradient(70% 60% at 50% 50%, rgba(157,124,242,0.28), #030406)" : "radial-gradient(70% 60% at 50% 50%, rgba(63,208,180,0.24), #030406)" }} />
            <div style={{ transform: `scale(${zoom}) rotate(${(idx % 2 ? 1 : -1) * 2}deg)`, filter: `drop-shadow(${rgb}px 0 0 rgba(240,97,109,0.5)) drop-shadow(${-rgb}px 0 0 rgba(91,156,245,0.5))` }}>
              {phone ? <Phone width={v ? 560 : 400} src={src} /> : <AppWindow src={src} width={v ? 1300 : 1500} aspect={aspect} />}
            </div>
            <AbsoluteFill style={{ alignItems: "center", justifyContent: "center", background: "rgba(3,4,6,0.35)" }}>
              <div
                style={{
                  fontFamily: FONT,
                  fontSize: v ? 190 : 220,
                  fontWeight: 900,
                  letterSpacing: "-0.05em",
                  transform: `scale(${1.6 - 0.6 * slam})`,
                  opacity: Math.min(1, slam * 1.5),
                  backgroundImage: GRAD,
                  WebkitBackgroundClip: "text",
                  backgroundClip: "text",
                  color: "transparent",
                  filter: "drop-shadow(0 20px 60px rgba(0,0,0,0.8))",
                }}
              >
                {word}
              </div>
            </AbsoluteFill>
          </AbsoluteFill>
        );
      })()}

      {/* Babak 3: satu app untuk semuanya */}
      {m >= MONTAGE.length * HOOK_CUT && (
        <AbsoluteFill style={{ alignItems: "center", justifyContent: "center" }}>
          <Kinetic text="Satu app. Semua beres." delay={HOOK_MONTAGE_AT + MONTAGE.length * HOOK_CUT + 2} size={v ? 120 : 130} gradientWords={["Semua", "beres."]} />
        </AbsoluteFill>
      )}
      <AbsoluteFill style={{ background: "#fff", opacity: flash, pointerEvents: "none" }} />
      <AbsoluteFill style={{ opacity: interpolate(frame, [d - 12, d], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" }), background: C.bg }} />
    </AbsoluteFill>
  );
};

// ---------------------------------------------------------------------------
// Impor dari aplikasi lain

const SOURCES: [string, string, string][] = [
  ["PuTTY", ".reg / registry", C.blue],
  ["WinSCP", "WinSCP.ini", C.green],
  ["MobaXterm", ".mxtsessions", C.orange],
  ["Termius", "CSV", C.purple],
  ["~/.ssh/config", "OpenSSH", C.teal],
];
const IMPORTED: [string, string, string][] = [
  ["prod-api", "ubuntu@10.0.1.10", "Produksi"],
  ["prod-db", "postgres@10.0.1.20", "Produksi"],
  ["kasir-01", "root@kasir1.toko.id:2200", "Klien/Toko"],
  ["kasir-02", "root@kasir2.toko.id:2200", "Klien/Toko"],
  ["staging", "deploy@staging", "Staging"],
  ["bastion", "ops@203.0.113.1", "Infra"],
];

export const Import: React.FC<P> = ({ d }) => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const v = useV();
  const panel = useSpring(10, 16);
  const W = v ? 900 : 760;
  return (
    <Wrap d={d}>
      <div style={{ position: "absolute", top: v ? 140 : 80, left: v ? 70 : 0, right: v ? 70 : 0, display: "flex", flexDirection: "column", alignItems: "center", gap: 20 }}>
        <Eyebrow color={C.purple}>Baru · Impor host</Eyebrow>
        <Kinetic text="Pindah aplikasi? Sekali impor." delay={4} size={v ? 74 : 72} gradientWords={["Sekali", "impor."]} />
      </div>
      <div style={{ position: "absolute", top: v ? 470 : 300, left: 0, right: 0, display: "flex", flexDirection: v ? "column" : "row", alignItems: "center", justifyContent: "center", gap: v ? 50 : 110 }}>
        {/* Sumber */}
        <div style={{ display: "flex", flexDirection: v ? "row" : "column", flexWrap: "wrap", justifyContent: "center", gap: 16, width: v ? 940 : 420 }}>
          {SOURCES.map(([name, sub, color], i) => {
            const s = spring({ frame: frame - 14 - i * 6, fps, config: { damping: 15, stiffness: 130 } });
            const fly = interpolate(frame, [70 + i * 7, 92 + i * 7], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
            return (
              <div
                key={name}
                style={{
                  transform: `translateX(${(1 - s) * -120 + (v ? 0 : fly * 60)}px) scale(${1 - fly * 0.06})`,
                  opacity: s * (1 - fly * 0.45),
                  display: "flex",
                  alignItems: "center",
                  gap: 16,
                  padding: "18px 24px",
                  borderRadius: 18,
                  background: "rgba(16,20,28,0.86)",
                  border: `1px solid ${color}55`,
                  boxShadow: `0 0 40px -18px ${color}`,
                  fontFamily: FONT,
                }}
              >
                <span style={{ width: 14, height: 14, borderRadius: 7, background: color, boxShadow: `0 0 16px ${color}` }} />
                <span style={{ fontSize: 30, fontWeight: 700, color: C.ink }}>{name}</span>
                <span style={{ fontSize: 22, color: C.ink3, fontFamily: MONO }}>{sub}</span>
              </div>
            );
          })}
        </div>
        {!v && (
          <div style={{ fontSize: 80, color: C.teal, opacity: interpolate(frame, [60, 80], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" }), transform: `translateX(${Math.sin(frame / 6) * 8}px)` }}>→</div>
        )}
        {/* Djie Shell: daftar host terisi */}
        <div
          style={{
            width: W,
            borderRadius: 26,
            background: "rgba(15,19,26,0.95)",
            border: "1px solid rgba(255,255,255,0.1)",
            boxShadow: `0 60px 140px -40px rgba(0,0,0,0.9), 0 0 120px -50px ${C.teal}`,
            padding: 28,
            transform: `translateY(${(1 - panel) * 80}px)`,
            opacity: panel,
            fontFamily: FONT,
          }}
        >
          <div style={{ display: "flex", alignItems: "center", gap: 16, marginBottom: 18 }}>
            <Logo size={46} />
            <span style={{ fontSize: 32, fontWeight: 800, color: C.ink }}>Impor dari MobaXterm</span>
            <span style={{ marginLeft: "auto", fontSize: 22, color: C.ink3 }}>pratinjau</span>
          </div>
          {IMPORTED.map(([label, addr, group], i) => {
            const s = spring({ frame: frame - 80 - i * 7, fps, config: { damping: 16, stiffness: 140 } });
            return (
              <div key={label} style={{ display: "flex", alignItems: "center", gap: 16, padding: "12px 14px", borderRadius: 14, background: "rgba(255,255,255,0.035)", marginBottom: 8, transform: `translateX(${(1 - s) * 40}px)`, opacity: s }}>
                <span style={{ width: 30, height: 30, borderRadius: 8, background: C.teal, color: "#06110f", display: "grid", placeItems: "center", fontWeight: 900, fontSize: 20 }}>✓</span>
                <span style={{ fontSize: 26, fontWeight: 700, color: C.ink, minWidth: 150 }}>{label}</span>
                <span style={{ fontSize: 21, color: C.ink2, fontFamily: MONO, flex: 1 }}>{addr}</span>
                <span style={{ fontSize: 19, color: C.ink3 }}>{group}</span>
              </div>
            );
          })}
          <div style={{ marginTop: 16, display: "flex", justifyContent: "space-between", alignItems: "center" }}>
            <span style={{ fontSize: 22, color: C.ink2 }}>Folder jadi grup · key .ppk & password ikut</span>
            <span
              style={{
                padding: "14px 24px",
                borderRadius: 14,
                background: GRAD,
                color: "#06110f",
                fontWeight: 800,
                fontSize: 24,
                transform: `scale(${1 + 0.06 * Math.max(0, Math.sin((frame - 140) / 3)) * (frame > 140 && frame < 150 ? 1 : 0)})`,
              }}
            >
              Impor {Math.min(24, Math.max(0, Math.floor((frame - 80) / 3)))} host
            </span>
          </div>
        </div>
      </div>
    </Wrap>
  );
};

// ---------------------------------------------------------------------------
// Dan masih banyak lagi: grid fitur

const MORE: [string, string][] = [
  ["🪟", "Split & broadcast terminal"],
  ["🔑", "Isi password sudo otomatis"],
  ["📝", "Edit file langsung di server"],
  ["📈", "Info server, grafik live"],
  ["⚡", "Autocomplete perintah"],
  ["🧭", "Jump host & proxy kantor"],
  ["🔀", "Port forwarding & SOCKS"],
  ["🛡️", "Known hosts & fingerprint"],
  ["📜", "Snippets & riwayat sesi"],
  ["👆", "Touch ID · Face ID"],
  ["🌐", "Indonesia & English"],
  ["🧾", "Riwayat versi di app"],
];

export const More: React.FC<P> = ({ d }) => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const v = useV();
  const cols = v ? 2 : 4;
  return (
    <Wrap d={d}>
      <div style={{ position: "absolute", top: v ? 150 : 90, left: 0, right: 0, display: "flex", flexDirection: "column", alignItems: "center", gap: 20 }}>
        <Eyebrow color={C.teal}>Fitur lengkap</Eyebrow>
        <Kinetic text="Dan masih banyak lagi." delay={4} size={v ? 84 : 80} gradientWords={["banyak", "lagi."]} />
      </div>
      <div
        style={{
          position: "absolute",
          top: v ? 480 : 330,
          left: v ? 60 : 120,
          right: v ? 60 : 120,
          display: "grid",
          gridTemplateColumns: `repeat(${cols}, 1fr)`,
          gap: v ? 22 : 24,
        }}
      >
        {MORE.map(([icon, text], i) => {
          const s = spring({ frame: frame - 14 - i * 4, fps, config: { damping: 13, stiffness: 150 } });
          const hi = Math.floor((frame - 40) / 10) % MORE.length === i && frame > 40;
          return (
            <div
              key={text}
              style={{
                transform: `scale(${0.6 + 0.4 * s}) translateY(${(1 - s) * 40 + Math.sin(frame / 30 + i) * 3}px)`,
                opacity: s,
                display: "flex",
                alignItems: "center",
                gap: 16,
                padding: v ? "26px 24px" : "26px 26px",
                borderRadius: 20,
                background: hi ? "rgba(63,208,180,0.14)" : "rgba(16,20,28,0.86)",
                border: `1px solid ${hi ? C.teal : "rgba(255,255,255,0.09)"}`,
                boxShadow: hi ? `0 0 60px -20px ${C.teal}` : "0 24px 50px -24px rgba(0,0,0,0.8)",
                fontFamily: FONT,
              }}
            >
              <span style={{ fontSize: v ? 40 : 38 }}>{icon}</span>
              <span style={{ fontSize: v ? 32 : 29, fontWeight: 700, color: C.ink, lineHeight: 1.2 }}>{text}</span>
            </div>
          );
        })}
      </div>
    </Wrap>
  );
};

// ---------------------------------------------------------------------------
// iOS & Android (segera)

export const Mobile: React.FC<P> = ({ d }) => {
  const frame = useCurrentFrame();
  const v = useV();
  const a = useSpring(10, 15);
  const b = useSpring(20, 15);
  const c = useSpring(30, 15);
  const e = useSpring(40, 15);
  const W = v ? 236 : 300;
  const bob = (i: number) => Math.sin(frame / 28 + i * 1.3) * 10;
  return (
    <Wrap d={d}>
      <AbsoluteFill style={{ background: "radial-gradient(50% 45% at 50% 62%, rgba(63,208,180,0.16), transparent 70%)" }} />
      <div style={{ position: "absolute", top: v ? 140 : 70, left: v ? 60 : 0, right: v ? 60 : 0, display: "flex", flexDirection: "column", alignItems: "center", gap: 18 }}>
        <Fade>
          <div style={{ display: "inline-flex", alignItems: "center", gap: 12, padding: "10px 20px", borderRadius: 999, background: GRAD, color: "#06110f", fontFamily: MONO, fontWeight: 700, fontSize: 22, letterSpacing: "0.12em" }}>
            <span style={{ width: 10, height: 10, borderRadius: 5, background: "#06110f", opacity: 0.4 + 0.6 * Math.abs(Math.sin(frame / 10)) }} />
            SEGERA · iOS & ANDROID
          </div>
        </Fade>
        <Kinetic text="Servermu, di dalam saku." delay={6} size={v ? 88 : 84} gradientWords={["di", "dalam", "saku."]} />
      </div>
      <div style={{ position: "absolute", top: v ? 600 : 300, left: 0, right: 0, display: "flex", justifyContent: "center", alignItems: "flex-start", gap: v ? 18 : 46, flexWrap: "nowrap" }}>
        <div style={{ transform: `translateY(${(1 - a) * 260 + bob(0) + (v ? 0 : 60)}px) rotate(-6deg)`, opacity: a }}>
          <Phone width={W} src="ios-hosts.png" />
        </div>
        <div style={{ transform: `translateY(${(1 - b) * 260 + bob(1)}px)`, opacity: b }}>
          <Phone width={W} src="ios-terminal.png" />
        </div>
        <div style={{ transform: `translateY(${(1 - c) * 260 + bob(2) + (v ? 0 : 30)}px) rotate(4deg)`, opacity: c }}>
          <Phone width={W} src="ios-dashboard.png" glow={C.purple} />
        </div>
        <div style={{ transform: `translateY(${(1 - e) * 260 + bob(3) + (v ? 0 : 90)}px) rotate(8deg)`, opacity: e }}>
          <Phone width={W} android glow={C.green}>
            <AndroidTerminal width={W} typedFrom={50} />
          </Phone>
        </div>
      </div>
      <Fade delay={46} style={{ position: "absolute", left: 0, right: 0, bottom: v ? 200 : 60, display: "flex", justifyContent: "center", gap: 22, fontFamily: FONT }}>
        {[
          [<AppleIcon key="a" size={30} />, "App Store"],
          [<span key="g" style={{ fontSize: 26 }}>▶</span>, "Google Play"],
        ].map(([icon, label]) => (
          <div key={label as string} style={{ display: "flex", alignItems: "center", gap: 14, padding: "14px 26px", borderRadius: 16, background: "rgba(16,20,28,0.9)", border: "1px solid rgba(255,255,255,0.12)", color: C.ink }}>
            {icon}
            <div>
              <div style={{ fontFamily: MONO, fontSize: 15, letterSpacing: "0.1em", color: C.ink3 }}>SEGERA DI</div>
              <div style={{ fontSize: 28, fontWeight: 800 }}>{label}</div>
            </div>
          </div>
        ))}
      </Fade>
    </Wrap>
  );
};

// ---------------------------------------------------------------------------
// Donasi lewat Saweria

export const Donate: React.FC<P> = ({ d }) => {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const v = useV();
  const card = useSpring(8, 14);
  const hearts = Array.from({ length: 14 }, (_, i) => i);
  return (
    <Wrap d={d}>
      <AbsoluteFill style={{ background: "radial-gradient(45% 45% at 30% 55%, rgba(242,166,90,0.16), transparent 70%)" }} />
      {hearts.map((i) => {
        const t = (frame + i * 23) % 140;
        const x = (i * 137) % 100;
        return (
          <div key={i} style={{ position: "absolute", left: `${x}%`, top: `${100 - t * 0.8}%`, fontSize: 26 + (i % 4) * 8, opacity: interpolate(t, [0, 20, 110, 140], [0, 0.5, 0.5, 0]), transform: `rotate(${Math.sin((frame + i * 9) / 18) * 18}deg)` }}>
            {i % 3 ? "❤️" : "☕"}
          </div>
        );
      })}
      <div style={{ position: "absolute", inset: 0, display: "flex", flexDirection: v ? "column" : "row", alignItems: "center", justifyContent: "center", gap: v ? 60 : 110, padding: v ? "140px 70px" : 0 }}>
        <div style={{ transform: `scale(${0.7 + 0.3 * card}) rotate(${(1 - card) * -10 - 3 + Math.sin(frame / 30) * 1.5}deg)`, opacity: card }}>
          <div style={{ width: v ? 560 : 460, padding: 28, borderRadius: 34, background: "#fff", boxShadow: `0 60px 120px -40px rgba(0,0,0,0.9), 0 0 120px -40px ${C.orange}` }}>
            <Img src={staticFile("saweria-qr.png")} style={{ width: "100%", display: "block" }} />
          </div>
          <div style={{ marginTop: 22, textAlign: "center", fontFamily: MONO, fontSize: v ? 34 : 30, color: C.orange, fontWeight: 700 }}>saweria.co/adjiedotapk</div>
        </div>
        <div style={{ display: "flex", flexDirection: "column", gap: 26, alignItems: v ? "center" : "flex-start", textAlign: v ? "center" : "left", maxWidth: v ? 940 : 760 }}>
          <Eyebrow color={C.orange}>Donasi</Eyebrow>
          <Kinetic text="Gratis selamanya. Traktir kopi lewat Saweria." delay={6} size={v ? 78 : 72} gradientWords={["Saweria."]} align={v ? "center" : "left"} />
          <div style={{ display: "flex", flexWrap: "wrap", gap: 14, justifyContent: v ? "center" : "flex-start" }}>
            {["QRIS", "GoPay", "OVO", "DANA", "LinkAja"].map((p, i) => {
              const s = spring({ frame: frame - 34 - i * 5, fps, config: { damping: 13, stiffness: 150 } });
              return (
                <span key={p} style={{ transform: `scale(${0.6 + 0.4 * s})`, opacity: s, padding: "12px 22px", borderRadius: 14, background: "rgba(242,166,90,0.12)", border: `1px solid ${C.orange}66`, color: C.ink, fontFamily: FONT, fontSize: 28, fontWeight: 700 }}>
                  {p}
                </span>
              );
            })}
          </div>
          <Fade delay={64}>
            <div style={{ fontSize: v ? 32 : 28, color: C.ink2, fontFamily: FONT }}>Scan, isi nominal seikhlasnya — tanpa kirim bukti transfer.</div>
          </Fade>
        </div>
      </div>
    </Wrap>
  );
};

// ---------------------------------------------------------------------------
// Penutup baru: semua platform + mobile segera + Saweria

export const Cta06: React.FC<P> = ({ d }) => {
  const v = useV();
  const s = useSpring(0, 12);
  const btn = useSpring(30, 14);
  const pill = (icon: React.ReactNode, label: string, primary = false) => (
    <div
      style={{
        padding: v ? "22px 34px" : "22px 36px",
        borderRadius: 20,
        background: primary ? GRAD : "rgba(255,255,255,0.06)",
        border: primary ? "none" : "1px solid rgba(255,255,255,0.14)",
        color: primary ? "#06110f" : C.ink,
        fontSize: 30,
        fontWeight: 700,
        display: "flex",
        gap: 14,
        alignItems: "center",
        boxShadow: primary ? `0 30px 70px -20px ${C.teal}` : "none",
      }}
    >
      {icon} {label}
    </div>
  );
  return (
    <Wrap d={d}>
      <AbsoluteFill style={{ alignItems: "center", justifyContent: "center", fontFamily: FONT }}>
        <div style={{ transform: `scale(${0.5 + 0.5 * s})`, opacity: s, marginBottom: 26 }}>
          <Logo size={160} />
        </div>
        <Kinetic text="Djie Shell" delay={8} size={120} />
        <Fade delay={20} style={{ marginTop: 14 }}>
          <div style={{ fontSize: v ? 38 : 34, color: C.ink2 }}>Gratis · open source · tanpa iklan</div>
        </Fade>
        <div style={{ display: "flex", flexDirection: v ? "column" : "row", gap: 20, marginTop: 46, transform: `scale(${0.7 + 0.3 * btn})`, opacity: btn }}>
          {pill(<AppleIcon size={30} />, "Mac", true)}
          {pill(<WindowsIcon size={28} />, "Windows")}
          {pill(<span style={{ fontSize: 30 }}>🐧</span>, "Linux")}
          {pill(<span style={{ fontSize: 26 }}>📱</span>, "iOS & Android · segera")}
        </div>
        <Fade delay={50} style={{ marginTop: 44, display: "flex", flexDirection: v ? "column" : "row", gap: v ? 14 : 44, alignItems: "center" }}>
          <div style={{ fontFamily: MONO, fontSize: 30, color: C.teal }}>masadjie.github.io/djie-shell</div>
          <div style={{ fontFamily: MONO, fontSize: 26, color: C.orange }}>❤ saweria.co/adjiedotapk</div>
        </Fade>
      </AbsoluteFill>
    </Wrap>
  );
};
