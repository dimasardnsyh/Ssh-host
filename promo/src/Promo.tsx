import React from "react";
import { AbsoluteFill, Audio, interpolate, Sequence, staticFile, useCurrentFrame, useVideoConfig } from "remotion";
import VO from "./vo-durations.json";
import WORDS from "./words.json";
import { Cta06, Donate, Hook, HOOK_CUT, HOOK_MONTAGE_AT, Import, Mobile, More } from "./Scenes06";
import { AppleIcon, AppWindow, Background, C, Callout, Cursor, Eyebrow, Fade, FONT, GRAD, Kinetic, Logo, MONO, useProgress, useSpring, WindowsIcon } from "./ui";

// Durasi minimum tiap scene (frame, 30 fps); diperpanjang agar narasi (public/vo/*.mp3) muat.
// Scene bertumpuk 14 frame agar transisinya crossfade.
const BASE: [string, number][] = [
  ["hook", 196],
  ["logo", 120],
  ["hosts", 210],
  ["import", 200],
  ["dashboard", 210],
  ["terminal", 180],
  ["multi", 190],
  ["admin", 200],
  ["docker", 165],
  ["sftp", 170],
  ["database", 240],
  ["backup", 200],
  ["extras", 170],
  ["tools", 190],
  ["more", 200],
  ["security", 160],
  ["platforms3", 180],
  ["mobile", 220],
  ["donate", 210],
  ["cta", 210],
];
export const OVERLAP = 14;
/** Narasi mulai sekian frame setelah scene muncul. */
export const VO_DELAY = 12;
const SCENES: [string, number][] = BASE.map(([n, d]) => {
  const vo = (VO as Record<string, number>)[n] ?? 0;
  return [n, Math.max(d, Math.ceil(vo * 30) + VO_DELAY + 22 + OVERLAP)];
});
export const TOTAL = SCENES.reduce((a, [, d]) => a + d, 0) - OVERLAP * (SCENES.length - 1);

// Rentang narasi (frame) untuk menurunkan musik saat ada suara (ducking)
const VO_SPANS: [number, number][] = (() => {
  const out: [number, number][] = [];
  let start = 0;
  for (const [n, d] of SCENES) {
    const vo = (VO as Record<string, number>)[n];
    if (vo) out.push([start + VO_DELAY, start + VO_DELAY + Math.ceil(vo * 30)]);
    start += d - OVERLAP;
  }
  return out;
})();
/** Musik latar: 0.17 saat tanpa narasi, turun halus ke 0.10 saat narasi; masuk & keluar pelan. */
const musicVolume = (f: number) => {
  const near = Math.max(0, ...VO_SPANS.map(([a, b]) => (f >= a && f <= b ? 1 : f < a ? 1 - (a - f) / 10 : 1 - (f - b) / 14)));
  const base = 0.17 - 0.07 * Math.min(1, near);
  const env = interpolate(f, [0, 24, TOTAL - 90, TOTAL - 4], [0, 1, 1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  return base * env;
};

/** `noCaptions`: tanpa caption (untuk poster / thumbnail). */
export const Promo: React.FC<{ noCaptions?: boolean }> = ({ noCaptions }) => {
  let start = 0;
  return (
    <AbsoluteFill style={{ background: C.bg, fontFamily: FONT }}>
      <Background />
      <Audio
        src={staticFile("music-long.mp3")}
        volume={(f) => musicVolume(f)}
      />
      {SCENES.map(([name, d]) => {
        const from = start;
        start += d - OVERLAP;
        const Comp = COMPONENTS[name];
        return (
          <Sequence key={name} from={from} durationInFrames={d} name={name}>
            <Comp d={d} />
            {name in VO && (
              <Sequence from={VO_DELAY} name={`vo-${name}`}>
                <Audio src={staticFile(`vo/${name}.mp3`)} volume={0.8} />
                {!noCaptions && <Captions name={name} />}
              </Sequence>
            )}
            {(SFX[name]?.(d) ?? []).map(([f, sfx, vol], i) => (
              <Sequence key={i} from={Math.max(0, Math.round(f))} name={`sfx-${sfx}`}>
                <Audio src={staticFile(`sfx/${sfx}.mp3`)} volume={Math.min(1, vol * (SFX_GAIN[sfx] ?? 1))} />
              </Sequence>
            ))}
          </Sequence>
        );
      })}
    </AbsoluteFill>
  );
};

type P = { d: number };

/** Video vertikal (9:16)? */
export const useV = () => {
  const { width, height } = useVideoConfig();
  return height > width;
};

// Caption karaoke: timing tiap kata dari forced alignment ElevenLabs (src/words.json)
export type Word = { w: string; s: number; e: number };
function lines(words: Word[], max: number): Word[][] {
  const out: Word[][] = [];
  let cur: Word[] = [];
  words.forEach((w, i) => {
    cur.push(w);
    const punct = /[.,!?]$/.test(w.w);
    const rest = words.length - i - 1;
    // Putus di tanda baca atau saat penuh; hindari sisa satu kata sendirian
    if ((punct && cur.length >= 2) || cur.length >= max || (punct && rest === 0)) {
      if (rest === 1 && cur.length < max + 1) return;
      out.push(cur);
      cur = [];
    }
  });
  if (cur.length) out.push(cur);
  return out;
}
export const Captions: React.FC<{ name: string; words?: Record<string, Word[]> }> = ({ name, words: source }) => {
  const frame = useCurrentFrame();
  const v = useV();
  const words = (source ?? (WORDS as Record<string, Word[]>))[name];
  if (!words?.length) return null;
  const t = frame / 30;
  const ls = lines(words, v ? 4 : 6);
  const idx = ls.findIndex((l, i) => {
    const start = l[0].s - 0.08;
    const end = i + 1 < ls.length ? ls[i + 1][0].s - 0.08 : l[l.length - 1].e + 0.5;
    return t >= start && t < end;
  });
  if (idx < 0) return null;
  const line = ls[idx];
  const local = t - (line[0].s - 0.08);
  const end = idx + 1 < ls.length ? ls[idx + 1][0].s - 0.08 : line[line.length - 1].e + 0.5;
  const o = Math.min(1, local / 0.12) * (idx + 1 < ls.length ? 1 : Math.min(1, (end - t) / 0.2));
  const pop = interpolate(local, [0, 0.15], [0.94, 1], { extrapolateRight: "clamp" });
  return (
    <AbsoluteFill style={{ justifyContent: "flex-end", alignItems: "center", paddingBottom: v ? 250 : 54, pointerEvents: "none" }}>
      <div
        style={{
          maxWidth: v ? 960 : 1560,
          padding: v ? "18px 30px" : "14px 30px",
          borderRadius: 20,
          background: "rgba(5,7,10,0.74)",
          border: "1px solid rgba(255,255,255,0.1)",
          backdropFilter: "blur(10px)",
          fontFamily: FONT,
          fontSize: v ? 56 : 42,
          fontWeight: 700,
          letterSpacing: "-0.01em",
          textAlign: "center",
          lineHeight: 1.22,
          opacity: o,
          transform: `scale(${pop})`,
          boxShadow: "0 20px 50px -20px rgba(0,0,0,0.8)",
        }}
      >
        {line.map((w, i) => {
          const active = t >= w.s - 0.03 && t < w.e + 0.05;
          const spoken = t >= w.e;
          return (
            <span key={i} style={{ color: active ? C.teal : spoken ? "#fff" : "rgba(255,255,255,0.55)", transition: "none" }}>
              {w.w}
              {i < line.length - 1 ? " " : ""}
            </span>
          );
        })}
      </div>
    </AbsoluteFill>
  );
};
export const Wrap: React.FC<{ d: number; children: React.ReactNode }> = ({ d, children }) => {
  const frame = useCurrentFrame();
  const o = interpolate(frame, [0, OVERLAP, d - OVERLAP, d], [0, 1, 1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  return <AbsoluteFill style={{ opacity: o }}>{children}</AbsoluteFill>;
};

// Efek suara per scene: [frame relatif scene, nama file di public/sfx, volume]
export type Cue = [number, string, number];
/** Penyeimbang level tiap file SFX (riser & whoosh hasil generator jauh lebih keras). */
export const SFX_GAIN: Record<string, number> = { riser: 0.35, whoosh: 0.45, typing: 0.7, error: 0.7, lock: 0.7, pop: 0.9, ding: 0.8, click: 0.9 };
const SFX: Record<string, (d: number) => Cue[]> = {
  chaos: (d) => [
    ...TERMS.map((_, i): Cue => [TERM_AT(i), i % 3 === 1 ? "error" : "pop", i % 3 === 1 ? 0.35 : 0.4]),
    ...NOTES.map((_, i): Cue => [NOTE_AT(i), "pop", 0.35]),
    [d - 95, "error", 0.4],
    [d - 22, "whoosh", 0.5],
  ],
  problem: (d) => [...[0, 1, 2, 3, 4, 5, 6].map((i): Cue => [6 + i * 5, "pop", 0.3]), [d - 42, "whoosh", 0.55]],
  logo: () => [[0, "riser", 0.6], [16, "ding", 0.35]],
  hosts: () => [[2, "whoosh", 0.45], [70, "pop", 0.4], [80, "click", 0.6], [84, "pop", 0.35], [120, "click", 0.6]],
  terminal: () => [[2, "whoosh", 0.45], [38, "typing", 0.45]],
  sftp: () => [[2, "whoosh", 0.45], [60, "whoosh", 0.25], [78, "whoosh", 0.25], [96, "whoosh", 0.25], [100, "pop", 0.4]],
  database: () => [[2, "whoosh", 0.45], [120, "click", 0.6], [130, "whoosh", 0.3], [150, "pop", 0.4]],
  tools: () => [[6, "whoosh", 0.4], [20, "pop", 0.35], [30, "pop", 0.35], [40, "pop", 0.35]],
  security: () => [[4, "whoosh", 0.35], [52, "lock", 0.7], [50, "pop", 0.25], [64, "pop", 0.25]],
  platforms: () => [[6, "whoosh", 0.45], [16, "whoosh", 0.35]],
  dashboard: () => [[2, "whoosh", 0.45], [70, "pop", 0.4], [110, "error", 0.3], [116, "ding", 0.35]],
  multi: () => [[2, "whoosh", 0.45], [40, "typing", 0.4], [118, "whoosh", 0.3], [140, "pop", 0.4], [152, "pop", 0.35]],
  admin: () => [[2, "whoosh", 0.45], [80, "click", 0.6], [126, "whoosh", 0.3], [150, "pop", 0.4]],
  docker: () => [[2, "whoosh", 0.45], [74, "pop", 0.4], [90, "pop", 0.35]],
  backup: () => [[2, "whoosh", 0.45], [70, "click", 0.6], [96, "ding", 0.35], [130, "pop", 0.4]],
  extras: () => [[4, "whoosh", 0.4], [18, "whoosh", 0.35], [60, "pop", 0.35], [72, "pop", 0.35]],
  platforms3: () => [[6, "whoosh", 0.45], [16, "whoosh", 0.35], [26, "whoosh", 0.35], [70, "ding", 0.3]],
  cta: () => [[0, "riser", 0.45], [34, "pop", 0.45], [56, "ding", 0.4]],
  hook: () => [
    [10, "error", 0.45],
    [28, "error", 0.4],
    [44, "pop", 0.45],
    [HOOK_MONTAGE_AT - 30, "riser", 0.55],
    ...[0, 1, 2, 3, 4, 5, 6].map((i): Cue => [HOOK_MONTAGE_AT + i * HOOK_CUT, "whoosh", 0.5]),
    [HOOK_MONTAGE_AT + 7 * HOOK_CUT, "ding", 0.5],
  ],
  import: () => [[2, "whoosh", 0.45], ...[0, 1, 2, 3, 4].map((i): Cue => [14 + i * 6, "pop", 0.3]), [72, "whoosh", 0.35], ...[0, 1, 2, 3, 4, 5].map((i): Cue => [80 + i * 7, "pop", 0.25]), [150, "ding", 0.35]],
  more: () => [[2, "whoosh", 0.4], ...Array.from({ length: 12 }, (_, i): Cue => [14 + i * 4, "pop", 0.22])],
  mobile: () => [[4, "whoosh", 0.45], [12, "whoosh", 0.3], [22, "whoosh", 0.3], [32, "whoosh", 0.3], [42, "whoosh", 0.3], [50, "typing", 0.3], [60, "ding", 0.35]],
  donate: () => [[6, "whoosh", 0.4], [10, "pop", 0.4], ...[0, 1, 2, 3, 4].map((i): Cue => [34 + i * 5, "pop", 0.28]), [66, "ding", 0.35]],
};

// 0. Hook: ribetnya ngurus banyak server — terminal di mana-mana, error, password tercecer
const TERMS: [number, number, number, string, string, string][] = [
  // x%, y%, rotasi, judul, baris 1, baris error/terakhir
  [14, 20, -4, "root@10.0.1.10", "$ ssh root@10.0.1.10", "ssh: connect to host 10.0.1.10 port 22: Connection timed out"],
  [52, 14, 3, "deploy@staging", "deploy@staging's password:", "Permission denied, please try again."],
  [80, 30, -2, "admin@db-prod", "$ ssh -i ~/keys/old.pem admin@db-prod", "Permission denied (publickey)."],
  [26, 58, 2, "ubuntu@api-2", "$ ssh ubuntu@api-2", "Host key verification failed."],
  [62, 52, -3, "root@10.0.3.7", "root@10.0.3.7's password:", "Too many authentication failures"],
  [42, 82, 4, "pi@homelab", "$ ssh pi@192.168.1.5 -p 2222", "Could not resolve hostname"],
  [86, 76, -5, "ec2-user@web-1", "$ ssh -i ???.pem ec2-user@web-1", "Warning: Identity file ???.pem not accessible"],
  [10, 86, 3, "root@vps-lama", "$ ssh root@103.21.xx.xx", "Connection refused"],
];
const NOTES: [number, number, number, string][] = [
  [30, 36, -7, "prod-db: 10.0.1.20\npw: ???"],
  [72, 62, 6, "pw staging\nada di grup WA"],
  [50, 70, -4, "key .pem-nya\ndi laptop siapa?"],
];
// Posisi untuk video vertikal (x%, y%)
const TERMS_V: [number, number][] = [[30, 10], [70, 17], [34, 27], [66, 38], [32, 50], [68, 61], [30, 72], [66, 82]];
const NOTES_V: [number, number][] = [[74, 30], [24, 41], [72, 70]];
const TERM_AT = (i: number) => 6 + i * 11;
const NOTE_AT = (i: number) => 70 + i * 14;

const Chaos: React.FC<P> = ({ d }) => {
  const frame = useCurrentFrame();
  const v = useV();
  const textAt = d - 95;
  const dim = interpolate(frame, [textAt - 10, textAt + 10], [1, 0.25], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  return (
    <Wrap d={d}>
      <AbsoluteFill style={{ opacity: dim }}>
        {TERMS.map(([hx, hy, rot, title, l1, l2], i) => {
          const [x, y] = v ? TERMS_V[i] : [hx, hy];
          const at = TERM_AT(i);
          const s = useSpring(at, 11);
          const shake = frame >= at && frame < at + 10 ? Math.sin((frame - at) * 2.6) * (10 - (frame - at)) * 0.8 : 0;
          const showErr = frame > at + 12;
          return (
            <div
              key={i}
              style={{
                position: "absolute",
                left: `${x}%`,
                top: `${y}%`,
                width: v ? 500 : 520,
                transform: `translate(-50%,-50%) translateX(${shake}px) rotate(${rot}deg) scale(${(0.5 + 0.5 * s) * (v ? 0.92 : 1)})`,
                opacity: s,
                borderRadius: 14,
                overflow: "hidden",
                background: "rgba(10,12,16,0.96)",
                border: "1px solid rgba(255,255,255,0.12)",
                boxShadow: "0 30px 70px -20px rgba(0,0,0,0.9)",
                fontFamily: MONO,
                fontSize: 17,
              }}
            >
              <div style={{ display: "flex", alignItems: "center", gap: 7, padding: "9px 12px", background: "rgba(255,255,255,0.05)", color: C.ink3, fontSize: 14 }}>
                {[C.red, C.orange, C.green].map((c) => (
                  <span key={c} style={{ width: 10, height: 10, borderRadius: 5, background: c }} />
                ))}
                <span style={{ marginLeft: 8 }}>{title}</span>
              </div>
              <div style={{ padding: "12px 14px 14px", lineHeight: 1.5 }}>
                <div style={{ color: C.ink2 }}>{l1}</div>
                <div style={{ color: showErr ? C.red : "transparent" }}>{l2}</div>
              </div>
            </div>
          );
        })}
        {NOTES.map(([hx, hy, rot, text], i) => {
          const [x, y] = v ? NOTES_V[i] : [hx, hy];
          const s = useSpring(NOTE_AT(i), 10);
          return (
            <div
              key={i}
              style={{
                position: "absolute",
                left: `${x}%`,
                top: `${y}%`,
                transform: `translate(-50%,-50%) rotate(${rot}deg) scale(${1.4 - 0.4 * s})`,
                opacity: s,
                width: 250,
                padding: "22px 20px",
                background: "linear-gradient(160deg, #FFE58A, #F7CF4C)",
                color: "#3b2f00",
                fontFamily: '"Marker Felt", "Comic Sans MS", cursive',
                fontSize: 27,
                lineHeight: 1.25,
                whiteSpace: "pre-line",
                boxShadow: "0 24px 40px -12px rgba(0,0,0,0.7)",
              }}
            >
              {text}
            </div>
          );
        })}
      </AbsoluteFill>
      {frame >= textAt - 4 && (
        <AbsoluteFill style={{ alignItems: "center", justifyContent: "center", flexDirection: "column", gap: 26 }}>
          <Kinetic text="Ribet, kan?" delay={textAt} size={v ? 140 : 150} gradientWords={["Ribet,"]} />
          <Fade delay={textAt + 14}>
            <div style={{ fontFamily: MONO, fontSize: v ? 34 : 32, color: C.ink2, textAlign: "center", maxWidth: v ? 820 : undefined, lineHeight: 1.4 }}>12 server · 12 password · akses SSH di mana-mana</div>
          </Fade>
        </AbsoluteFill>
      )}
    </Wrap>
  );
};

// 1. Masalah: terlalu banyak aplikasi
const Problem: React.FC<P> = ({ d }) => {
  const frame = useCurrentFrame();
  const v = useV();
  const chips: [string, string, number, number][] = v
    ? [
        ["Terminal", "⌨", 28, 14],
        ["Klien FTP", "📁", 72, 22],
        ["phpMyAdmin", "🗄", 30, 31],
        ["Catatan password", "🔑", 64, 62],
        ["Proxy & VPN", "🌐", 72, 70],
        ["Tunnel SSH", "⇄", 28, 67],
        ["Snippet di notes", "{ }", 50, 90],
      ]
    : [
        ["Terminal", "⌨", 16, 22],
        ["Klien FTP", "📁", 78, 18],
        ["phpMyAdmin", "🗄", 12, 70],
        ["Catatan password", "🔑", 80, 72],
        ["Proxy & VPN", "🌐", 50, 12],
        ["Tunnel SSH", "⇄", 30, 86],
        ["Snippet di notes", "{ }", 68, 88],
      ];
  const gather = useProgress(d - 40, d - 6);
  return (
    <Wrap d={d}>
      {chips.map(([label, icon, x, y], i) => {
        const s = useSpring(6 + i * 5, 12);
        const wob = Math.sin(frame / 14 + i) * 10;
        const cx = interpolate(gather, [0, 1], [x, 50]);
        const cy = interpolate(gather, [0, 1], [y, 50]);
        return (
          <div
            key={label}
            style={{
              position: "absolute",
              left: `${cx}%`,
              top: `${cy}%`,
              transform: `translate(-50%,-50%) translateY(${wob}px) rotate(${Math.sin(i * 2.3) * 6 * (1 - gather)}deg) scale(${s * (1 - gather * 0.7)})`,
              opacity: s * (1 - gather),
              padding: "18px 28px",
              borderRadius: 20,
              background: "rgba(20,24,33,0.9)",
              border: "1px solid rgba(255,255,255,0.1)",
              boxShadow: "0 30px 60px -20px rgba(0,0,0,0.8)",
              color: C.ink,
              fontSize: 30,
              fontWeight: 600,
              display: "flex",
              gap: 14,
              alignItems: "center",
              whiteSpace: "nowrap",
            }}
          >
            <span style={{ fontSize: 30 }}>{icon}</span>
            {label}
          </div>
        );
      })}
      <AbsoluteFill style={{ alignItems: "center", justifyContent: "center", opacity: 1 - gather, padding: v ? "0 70px" : 0 }}>
        <Kinetic text="Satu server, terlalu banyak aplikasi?" delay={30} size={v ? 92 : 88} gradientWords={["banyak", "aplikasi?"]} />
      </AbsoluteFill>
    </Wrap>
  );
};

// 2. Logo
const LogoScene: React.FC<P> = ({ d }) => {
  const s = useSpring(0, 11, 0.8);
  const ring = useProgress(0, 40);
  return (
    <Wrap d={d}>
      <AbsoluteFill style={{ alignItems: "center", justifyContent: "center" }}>
        <div
          style={{
            position: "absolute",
            width: 300 + ring * 900,
            height: 300 + ring * 900,
            borderRadius: "50%",
            border: `2px solid ${C.teal}`,
            opacity: 0.5 * (1 - ring),
          }}
        />
        <div style={{ transform: `scale(${0.3 + 0.7 * s}) rotate(${(1 - s) * -20}deg)`, opacity: s, marginBottom: 40 }}>
          <Logo size={220} />
        </div>
        <Kinetic text="Djie Shell" delay={14} size={128} />
        <Fade delay={30} style={{ marginTop: 18 }}>
          <div style={{ fontFamily: MONO, fontSize: 36, color: C.ink2 }}>Semua servermu, satu terminal.</div>
        </Fade>
      </AbsoluteFill>
    </Wrap>
  );
};

/** Tata letak fitur: teks kiri + jendela app kanan. */
export const FeatureLayout: React.FC<{
  d: number;
  eyebrow: string;
  color?: string;
  title: string;
  grad: string[];
  lines: string[];
  children: React.ReactNode;
}> = ({ d, eyebrow, color = C.teal, title, grad, lines, children }) => {
  const v = useV();
  const bullets = (
    <div style={{ display: "flex", flexDirection: "column", gap: v ? 14 : 16, marginTop: 8 }}>
      {lines.map((l, i) => (
        <Fade key={l} delay={26 + i * 8}>
          <div style={{ display: "flex", gap: 16, alignItems: "flex-start", fontSize: v ? 32 : 29, color: C.ink2, lineHeight: 1.35 }}>
            <span style={{ color, marginTop: 2 }}>✓</span>
            {l}
          </div>
        </Fade>
      ))}
    </div>
  );
  if (v)
    return (
      <Wrap d={d}>
        <div style={{ position: "absolute", left: 70, right: 70, top: 150, display: "flex", flexDirection: "column", alignItems: "center", gap: 24, textAlign: "center" }}>
          <Eyebrow color={color}>{eyebrow}</Eyebrow>
          <Kinetic text={title} delay={6} size={78} gradientWords={grad} align="center" />
        </div>
        <div style={{ position: "absolute", left: 100, right: 100, top: 1250 }}>{bullets}</div>
        {children}
      </Wrap>
    );
  return (
    <Wrap d={d}>
      <div style={{ position: "absolute", left: 110, top: 0, bottom: 0, width: 640, display: "flex", flexDirection: "column", justifyContent: "center", gap: 30 }}>
        <Eyebrow color={color}>{eyebrow}</Eyebrow>
        <Kinetic text={title} delay={6} size={74} gradientWords={grad} align="left" />
        {bullets}
      </div>
      {children}
    </Wrap>
  );
};

/** Jendela yang masuk dari kanan lalu melayang pelan. */
export const SlideWindow: React.FC<{ src: string; d: number; width?: number; aspect?: number; zoomTo?: number; origin?: string; glow?: string; top?: number }> = ({
  src,
  d,
  width = 1180,
  aspect,
  zoomTo = 1,
  origin,
  glow,
  top = 160,
}) => {
  const frame = useCurrentFrame();
  const v = useV();
  const s = useSpring(4, 18);
  const zoom = interpolate(frame, [40, d - 20], [1, zoomTo], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  if (v) {
    // Vertikal: jendela di tengah, masuk dari bawah
    return (
      <div style={{ position: "absolute", left: 40, top: 560 + (1 - s) * 260 + Math.sin(frame / 40) * 6, opacity: s }}>
        <AppWindow src={src} width={1000} aspect={aspect} rotateX={6 - s * 3} zoom={zoom} origin={origin} glow={glow} />
      </div>
    );
  }
  return (
    <div style={{ position: "absolute", left: 820 + (1 - s) * 500, top: top + Math.sin(frame / 40) * 6, opacity: s }}>
      <AppWindow src={src} width={width} aspect={aspect} rotateY={-14 + (1 - s) * -20} rotateX={4} zoom={zoom} origin={origin} glow={glow} />
    </div>
  );
};

// 3. Hosts
const Hosts: React.FC<P> = ({ d }) => {
  const v = useV();
  return (
  <FeatureLayout
    d={d}
    eyebrow="Hosts"
    title="Semua server, rapi dalam satu layar."
    grad={["rapi"]}
    lines={["Grup, tag & warna kartu bebas", "Pilih banyak host, connect sekaligus", "Password, SSH key, atau agent"]}
  >
    <SlideWindow src="hosts.jpg" d={d} />
    <Callout text="Connect semua" icon="⚡" delay={70} style={v ? { left: 560, top: 1080 } : { left: 1290, top: 820 }} />
    <Callout text="Production · Staging" icon="▦" color={C.blue} delay={84} style={v ? { left: 90, top: 520 } : { left: 1560, top: 300 }} />
    {!v && <Cursor path={[{ f: 50, x: 1900, y: 900 }, { f: 80, x: 1520, y: 560, click: true }, { f: 120, x: 1700, y: 690, click: true }]} />}
  </FeatureLayout>
  );
};

// 4. Terminal (SSH + lokal)
const Terminal: React.FC<P> = ({ d }) => {
  const frame = useCurrentFrame();
  const v = useV();
  const cmd = "ssh deploy@prod-api";
  const typed = cmd.slice(0, Math.max(0, Math.floor((frame - 40) / 2)));
  return (
    <FeatureLayout
      d={d}
      eyebrow="Terminal"
      color={C.blue}
      title="SSH & terminal lokal, satu tab bar."
      grad={["lokal,"]}
      lines={["zsh di Mac · PowerShell, CMD, WSL di Windows", "Autocomplete dari riwayat & snippet", "7 tema terminal, multi-tab"]}
    >
      <SlideWindow src="local-mac.png" d={d} aspect={903 / 1400} glow={C.blue} />
      <Fade delay={36} style={{ position: "absolute", left: v ? 150 : 1000, top: v ? 1060 : 830 }}>
        <div
          style={{
            fontFamily: MONO,
            fontSize: 30,
            color: C.ink,
            padding: "18px 26px",
            borderRadius: 16,
            background: "rgba(8,10,14,0.92)",
            border: "1px solid rgba(255,255,255,0.12)",
            boxShadow: `0 30px 80px -20px rgba(0,0,0,0.9), 0 0 50px -20px ${C.blue}`,
          }}
        >
          <span style={{ color: C.green }}>➜</span> <span style={{ color: C.teal }}>~</span> {typed}
          <span style={{ opacity: Math.floor(frame / 8) % 2 ? 1 : 0, color: C.teal }}>▍</span>
        </div>
      </Fade>
    </FeatureLayout>
  );
};

// 5. SFTP
const Sftp: React.FC<P> = ({ d }) => {
  const frame = useCurrentFrame();
  const v = useV();
  return (
    <FeatureLayout
      d={d}
      eyebrow="SFTP"
      color={C.teal}
      title="File server, semudah seret & lepas."
      grad={["seret", "lepas."]}
      lines={["Dua panel: lokal ↔ server", "Upload & download folder, paralel", "Progress, kecepatan, chmod"]}
    >
      <SlideWindow src="sftp.jpg" d={d} aspect={838 / 1300} />
      {[0, 1, 2].map((i) => {
        const t = interpolate(frame, [60 + i * 18, 110 + i * 18], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
        return (
          <div
            key={i}
            style={{
              position: "absolute",
              left: v ? 200 + t * 600 : 1060 + t * 560,
              top: (v ? 760 : 480) + i * 70 - Math.sin(t * Math.PI) * 120,
              opacity: t > 0 && t < 1 ? 1 : 0,
              fontSize: 48,
              filter: "drop-shadow(0 10px 20px rgba(0,0,0,0.6))",
            }}
          >
            {["📄", "🗂", "🖼"][i]}
          </div>
        );
      })}
      <Callout text="3 file · 12,4 MB/s" icon="⇅" delay={100} style={v ? { left: 560, top: 1060 } : { left: 1420, top: 860 }} />
    </FeatureLayout>
  );
};

// 6. Database
const Database: React.FC<P> = ({ d }) => {
  const frame = useCurrentFrame();
  const v = useV();
  const swap = interpolate(frame, [130, 150], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  return (
    <FeatureLayout
      d={d}
      eyebrow="Database"
      color={C.orange}
      title="Database ala phpMyAdmin, di dalam app."
      grad={["phpMyAdmin,"]}
      lines={["MySQL, PostgreSQL, SQL Server, SQLite, Redis, MongoDB", "Cari per kolom: =, LIKE %…%, IN, BETWEEN", "Cari cepat & daftar tabel bisa disembunyikan"]}
    >
      <div style={{ opacity: 1 - swap }}>
        <SlideWindow src="database.jpg" d={d} zoomTo={1.18} origin="78% 45%" glow={C.orange} />
      </div>
      <div style={{ opacity: swap }}>
        <SlideWindow src="database-search.jpg" d={d} glow={C.orange} />
      </div>
      {!v && <Cursor path={[{ f: 60, x: 1900, y: 1000 }, { f: 95, x: 1690, y: 700 }, { f: 120, x: 1790, y: 940, click: true }]} />}
      <Callout text="“kopi” di semua kolom" icon="⌕" color={C.orange} delay={150} style={v ? { left: 480, top: 1080 } : { left: 1300, top: 860 }} />
    </FeatureLayout>
  );
};

// 7. Keychain, tunnel, proxy
const Tools: React.FC<P> = ({ d }) => {
  const v = useV();
  const cards: [string, string, string, string, number][] = [
    ["keychain.jpg", "SSH Key", "Ed25519 sekali klik", C.orange, 1032 / 1600],
    ["forwarding.jpg", "Port Forwarding", "Local, remote, SOCKS", C.green, 1032 / 1600],
    ["proxy-win.png", "Proxy", "SOCKS5 & HTTP kantor", C.purple, 1640 / 900],
  ];
  return (
    <Wrap d={d}>
      <div style={{ position: "absolute", top: v ? 150 : 90, left: v ? 70 : 0, right: v ? 70 : 0, display: "flex", flexDirection: "column", alignItems: "center", gap: 20 }}>
        <Eyebrow color={C.purple}>Keychain · Tunnel · Proxy</Eyebrow>
        <Kinetic text="Semua alat jaringan, siap pakai." delay={6} size={v ? 78 : 74} gradientWords={["siap", "pakai."]} />
      </div>
      <div
        style={{
          position: "absolute",
          top: v ? 520 : 360,
          left: 0,
          right: 0,
          display: "flex",
          flexDirection: v ? "column" : "row",
          justifyContent: "center",
          alignItems: v ? "center" : "flex-start",
          gap: v ? 34 : 46,
        }}
      >
        {cards.map(([src, title, sub, color, aspect], i) => {
          const s = useSpring(20 + i * 10, 15);
          const w = v ? (aspect > 1 ? 240 : 440) : aspect > 1 ? 300 : 520;
          return (
            <div
              key={src}
              style={{
                transform: `translateY(${(1 - s) * 140}px)`,
                opacity: s,
                display: "flex",
                flexDirection: v ? "row" : "column",
                gap: v ? 34 : 22,
                alignItems: "center",
                width: v ? 900 : undefined,
              }}
            >
              <AppWindow src={src} width={w} aspect={aspect > 1 ? 1.12 : aspect} glow={color} position={aspect > 1 ? "50% 86%" : "50% 50%"} />
              <div style={{ textAlign: v ? "left" : "center" }}>
                <div style={{ fontSize: v ? 40 : 34, fontWeight: 700, color: C.ink }}>{title}</div>
                <div style={{ fontSize: 24, color: C.ink2, marginTop: 6 }}>{sub}</div>
              </div>
            </div>
          );
        })}
      </div>
    </Wrap>
  );
};

// 8. Keamanan
const Security: React.FC<P> = ({ d }) => {
  const frame = useCurrentFrame();
  const v = useV();
  const lock = useSpring(4, 10);
  const shackle = interpolate(frame, [40, 56], [-26, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  const items: [string, string][] = [
    ["Argon2id + XChaCha20-Poly1305", C.teal],
    ["Sync terenkripsi lewat Google Drive-mu", C.blue],
    ["Touch ID · Windows Hello", C.purple],
    ["Tanpa akun, tanpa server kami", C.green],
  ];
  return (
    <Wrap d={d}>
      <AbsoluteFill style={{ alignItems: "center", justifyContent: v ? "flex-start" : "center", gap: 40, padding: v ? "330px 70px 0" : 0 }}>
        <div style={{ transform: `scale(${lock})`, opacity: lock, position: "relative", width: 170, height: 190 }}>
          <div
            style={{
              position: "absolute",
              left: 35,
              top: 0 + shackle,
              width: 100,
              height: 110,
              borderRadius: "50px 50px 0 0",
              border: "16px solid #cfd8e3",
              borderBottom: "none",
            }}
          />
          <div style={{ position: "absolute", left: 0, top: 80, width: 170, height: 110, borderRadius: 26, background: GRAD, boxShadow: `0 30px 80px -20px ${C.teal}` }} />
        </div>
        <Kinetic text="Kuncinya cuma kamu yang pegang." delay={20} size={v ? 84 : 78} gradientWords={["kamu"]} />
        <div style={{ display: "flex", gap: 22, flexWrap: "wrap", justifyContent: "center", maxWidth: v ? 900 : 1500, flexDirection: v ? "column" : "row", alignItems: "center" }}>
          {items.map(([t, c], i) => (
            <Fade key={t} delay={50 + i * 7}>
              <div
                style={{
                  padding: "14px 26px",
                  borderRadius: 999,
                  border: `1px solid ${c}55`,
                  background: `${c}14`,
                  color: C.ink,
                  fontSize: v ? 32 : 27,
                  fontWeight: 600,
                }}
              >
                {t}
              </div>
            </Fade>
          ))}
        </div>
      </AbsoluteFill>
    </Wrap>
  );
};

// 9. Mac & Windows
const Platforms: React.FC<P> = ({ d }) => {
  const frame = useCurrentFrame();
  const v = useV();
  const a = useSpring(6, 16);
  const b = useSpring(16, 16);
  const label = { marginTop: 22, textAlign: "center" as const, fontSize: 30, fontWeight: 700, color: C.ink, display: "flex", gap: 12, justifyContent: "center", alignItems: "center" };
  if (v)
    return (
      <Wrap d={d}>
        <div style={{ position: "absolute", top: 150, left: 70, right: 70, display: "flex", flexDirection: "column", alignItems: "center", gap: 20 }}>
          <Eyebrow color={C.blue}>macOS · Windows</Eyebrow>
          <Kinetic text="Native di Mac & Windows." delay={4} size={82} gradientWords={["Mac", "Windows."]} />
        </div>
        <div style={{ position: "absolute", left: 150, top: 420 + Math.sin(frame / 35) * 6, transform: `translateX(${(1 - a) * -300}px)`, opacity: a }}>
          <AppWindow src="hosts.jpg" width={780} glow={C.teal} />
          <div style={label}><AppleIcon /> macOS · SwiftUI</div>
        </div>
        <div style={{ position: "absolute", left: 150, top: 1010 + Math.cos(frame / 35) * 6, transform: `translateX(${(1 - b) * 300}px)`, opacity: b }}>
          <AppWindow src="db-win.png" width={780} aspect={1640 / 2560} glow={C.blue} />
          <div style={label}><WindowsIcon /> Windows · WinUI 3</div>
        </div>
      </Wrap>
    );
  return (
    <Wrap d={d}>
      <div style={{ position: "absolute", top: 90, left: 0, right: 0, display: "flex", flexDirection: "column", alignItems: "center", gap: 20 }}>
        <Eyebrow color={C.blue}>macOS · Windows</Eyebrow>
        <Kinetic text="Native di Mac & Windows." delay={4} size={80} gradientWords={["Mac", "Windows."]} />
      </div>
      <div style={{ position: "absolute", left: 140, top: 370 + Math.sin(frame / 35) * 6, transform: `translateX(${(1 - a) * -300}px)`, opacity: a }}>
        <AppWindow src="hosts.jpg" width={800} rotateY={12} glow={C.teal} />
        <div style={{ marginTop: 28, textAlign: "center", fontSize: 30, fontWeight: 700, color: C.ink, display: "flex", gap: 12, justifyContent: "center", alignItems: "center" }}><AppleIcon /> macOS · SwiftUI</div>
      </div>
      <div style={{ position: "absolute", right: 140, top: 370 + Math.cos(frame / 35) * 6, transform: `translateX(${(1 - b) * 300}px)`, opacity: b }}>
        <AppWindow src="db-win.png" width={800} aspect={1640 / 2560} rotateY={-12} glow={C.blue} />
        <div style={{ marginTop: 28, textAlign: "center", fontSize: 30, fontWeight: 700, color: C.ink, display: "flex", gap: 12, justifyContent: "center", alignItems: "center" }}><WindowsIcon /> Windows · WinUI 3</div>
      </div>
      <Fade delay={40} style={{ position: "absolute", left: 0, right: 0, bottom: 70, textAlign: "center" }}>
        <div style={{ fontFamily: MONO, fontSize: 26, color: C.ink2 }}>Satu inti Rust · vault yang sama di semua perangkat</div>
      </Fade>
    </Wrap>
  );
};


// 3b. Dashboard semua server + notifikasi
const Dashboard: React.FC<P> = ({ d }) => {
  const frame = useCurrentFrame();
  const v = useV();
  const n = useSpring(100, 13);
  return (
    <FeatureLayout
      d={d}
      eyebrow="Dashboard"
      color={C.red}
      title="Semua server, sekali lihat."
      grad={["sekali", "lihat."]}
      lines={["CPU, RAM, disk & uptime tiap 5 detik", "Merah saat penuh atau mati", "Notifikasi desktop, tanpa agen"]}
    >
      <SlideWindow src="dashboard.jpg" d={d} zoomTo={1.12} origin="70% 40%" glow={C.red} />
      <div
        style={{
          position: "absolute",
          right: v ? 70 : 60,
          top: v ? 470 : 70,
          width: v ? 640 : 520,
          transform: `translateY(${(1 - n) * -60}px)`,
          opacity: n * interpolate(frame, [d - 30, d - 14], [1, 0], { extrapolateLeft: "clamp", extrapolateRight: "clamp" }),
          padding: "18px 22px",
          borderRadius: 18,
          background: "rgba(22,26,34,0.92)",
          border: "1px solid rgba(255,255,255,0.12)",
          boxShadow: "0 30px 60px -20px rgba(0,0,0,0.8)",
          display: "flex",
          gap: 16,
          alignItems: "center",
        }}
      >
        <Logo size={54} />
        <div>
          <div style={{ fontSize: v ? 30 : 25, fontWeight: 700, color: C.ink }}>web-2 tidak bisa dihubungi</div>
          <div style={{ fontSize: v ? 24 : 20, color: C.ink2, marginTop: 4 }}>Djie Shell · Dashboard</div>
        </div>
      </div>
    </FeatureLayout>
  );
};

// 4b. Split & broadcast + jalankan perintah di banyak server
const Multi: React.FC<P> = ({ d }) => {
  const frame = useCurrentFrame();
  const v = useV();
  const swap = interpolate(frame, [118, 138], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  return (
    <FeatureLayout
      d={d}
      eyebrow="Split · Broadcast · Jalankan"
      color={C.orange}
      title="Satu perintah, banyak server."
      grad={["banyak", "server."]}
      lines={["2–4 terminal berdampingan", "Broadcast: ketik sekali, jalan di semua", "Hasil per server: exit code & output"]}
    >
      <div style={{ opacity: 1 - swap }}>
        <SlideWindow src="split.jpg" d={d} aspect={900 / 1600} glow={C.orange} />
      </div>
      <div style={{ opacity: swap }}>
        <SlideWindow src="run-many.jpg" d={d} aspect={1025 / 1600} glow={C.orange} />
      </div>
      <Callout text="Broadcast ke 3 terminal" icon="◉" color={C.orange} delay={60} style={v ? { left: 380, top: 1080 } : { left: 1260, top: 860 }} />
    </FeatureLayout>
  );
};

// 4c. Kelola Server: proses, service, cron, log
const Admin: React.FC<P> = ({ d }) => {
  const frame = useCurrentFrame();
  const v = useV();
  const swap = interpolate(frame, [126, 146], [0, 1], { extrapolateLeft: "clamp", extrapolateRight: "clamp" });
  return (
    <FeatureLayout
      d={d}
      eyebrow="Kelola Server"
      color={C.blue}
      title="Urus server tanpa hafal perintah."
      grad={["tanpa", "hafal"]}
      lines={["Proses ala htop, kill sekali klik", "Service systemd: start, stop, restart", "Cron dalam bahasa biasa · log live"]}
    >
      <div style={{ opacity: 1 - swap }}>
        <SlideWindow src="server-admin.jpg" d={d} glow={C.blue} />
      </div>
      <div style={{ opacity: swap }}>
        <SlideWindow src="cron.jpg" d={d} aspect={820 / 1280} glow={C.blue} />
      </div>
      {!v && <Cursor path={[{ f: 50, x: 1900, y: 900 }, { f: 80, x: 1560, y: 640, click: true }]} />}
      <Callout text="“Tiap hari pukul 02.30”" icon="◷" color={C.blue} delay={150} style={v ? { left: 420, top: 1080 } : { left: 1300, top: 860 }} />
    </FeatureLayout>
  );
};

// 4d. Docker
const Docker: React.FC<P> = ({ d }) => {
  const v = useV();
  return (
    <FeatureLayout
      d={d}
      eyebrow="Docker"
      color="#2496ED"
      title="Docker di semua server, satu layar."
      grad={["satu", "layar."]}
      lines={["Container per proyek Compose", "CPU, RAM, log & shell container", "Lokal atau lewat SSH, tanpa agen"]}
    >
      <SlideWindow src="docker.jpg" d={d} aspect={880 / 1600} glow="#2496ED" />
      <Callout text="Lokal · lewat SSH" icon="◆" color="#2496ED" delay={74} style={v ? { left: 460, top: 1060 } : { left: 1380, top: 840 }} />
    </FeatureLayout>
  );
};

// 6b. Backup database
const Backup: React.FC<P> = ({ d }) => {
  const v = useV();
  return (
    <FeatureLayout
      d={d}
      eyebrow="Backup database"
      color={C.green}
      title="Backup sekali klik, atau tiap malam."
      grad={["tiap", "malam."]}
      lines={["MySQL, PostgreSQL, MongoDB, SQLite", "Dump di server lewat SSH, tanpa install", "Opsional langsung ke Google Drive"]}
    >
      <SlideWindow src="backup.jpg" d={d} aspect={820 / 1280} glow={C.green} />
      {!v && <Cursor path={[{ f: 40, x: 1900, y: 900 }, { f: 70, x: 1390, y: 455, click: true }]} />}
      <Callout text="Backup selesai · 900 B" icon="✓" color={C.green} delay={96} style={v ? { left: 440, top: 1080 } : { left: 1340, top: 860 }} />
    </FeatureLayout>
  );
};

// 6c. Server Lokal & Tim
const Extras: React.FC<P> = ({ d }) => {
  const frame = useCurrentFrame();
  const v = useV();
  const a = useSpring(8, 16);
  const b = useSpring(20, 16);
  const card = (src: string, aspect: number, title: string, sub: string, color: string, s: number, dir: number) => (
    <div style={{ transform: `translateY(${(1 - s) * 120 * dir}px)`, opacity: s, display: "flex", flexDirection: "column", alignItems: "center", gap: 20 }}>
      <AppWindow src={src} width={v ? 900 : 780} aspect={aspect} glow={color} />
      <div style={{ textAlign: "center" }}>
        <div style={{ fontSize: v ? 40 : 34, fontWeight: 700, color: C.ink }}>{title}</div>
        <div style={{ fontSize: v ? 28 : 24, color: C.ink2, marginTop: 6 }}>{sub}</div>
      </div>
    </div>
  );
  return (
    <Wrap d={d}>
      <div style={{ position: "absolute", top: v ? 150 : 80, left: v ? 70 : 0, right: v ? 70 : 0, display: "flex", flexDirection: "column", alignItems: "center", gap: 20 }}>
        <Eyebrow color={C.orange}>Server Lokal · Tim</Eyebrow>
        <Kinetic text="Server lokal & tim, sudah termasuk." delay={6} size={v ? 74 : 70} gradientWords={["sudah", "termasuk."]} />
      </div>
      <div style={{ position: "absolute", top: v ? 480 : 330 + Math.sin(frame / 40) * 5, left: 0, right: 0, display: "flex", flexDirection: v ? "column" : "row", justifyContent: "center", alignItems: "center", gap: v ? 50 : 70 }}>
        {card("local-server.jpg", 900 / 1600, "Server Lokal", "Apache/Nginx + PHP, MySQL, Postgres, Mongo", C.orange, a, 1)}
        {card("team.jpg", 838 / 1300, "Tim", "Bagikan host lewat email, terenkripsi", C.green, b, -1)}
      </div>
    </Wrap>
  );
};

// 9b. Mac, Windows & Linux
const Platforms3: React.FC<P> = ({ d }) => {
  const frame = useCurrentFrame();
  const v = useV();
  const springs = [useSpring(6, 16), useSpring(14, 16), useSpring(22, 16)];
  const items: [string, number, string, React.ReactNode, string][] = [
    ["hosts.jpg", 1032 / 1600, C.teal, <AppleIcon key="a" />, "macOS · SwiftUI"],
    ["db-win.png", 1640 / 2560, C.blue, <WindowsIcon key="w" />, "Windows · WinUI 3"],
    ["linux-hosts.jpg", 1038 / 1600, C.orange, <span key="l" style={{ fontSize: 30 }}>🐧</span>, "Linux · GTK4 (beta)"],
  ];
  return (
    <Wrap d={d}>
      <div style={{ position: "absolute", top: v ? 150 : 80, left: v ? 70 : 0, right: v ? 70 : 0, display: "flex", flexDirection: "column", alignItems: "center", gap: 20 }}>
        <Eyebrow color={C.blue}>macOS · Windows · Linux</Eyebrow>
        <Kinetic text="Mac, Windows, dan sekarang Linux." delay={4} size={v ? 76 : 74} gradientWords={["Linux."]} />
      </div>
      <div style={{ position: "absolute", top: v ? 470 : 360, left: 0, right: 0, display: "flex", flexDirection: v ? "column" : "row", justifyContent: "center", alignItems: "center", gap: v ? 40 : 44 }}>
        {items.map(([src, aspect, color, icon, label], i) => (
          <div key={src} style={{ transform: `translateY(${(1 - springs[i]) * 160 + Math.sin(frame / 35 + i) * 5}px)`, opacity: springs[i] }}>
            <AppWindow src={src} width={v ? 620 : 540} aspect={aspect} rotateY={v ? 0 : (1 - i) * 10} glow={color} />
            <div style={{ marginTop: 22, textAlign: "center", fontSize: v ? 32 : 28, fontWeight: 700, color: C.ink, display: "flex", gap: 12, justifyContent: "center", alignItems: "center" }}>
              {icon} {label}
            </div>
          </div>
        ))}
      </div>
      <Fade delay={40} style={{ position: "absolute", left: 0, right: 0, bottom: v ? 430 : 170, textAlign: "center" }}>
        <div style={{ fontFamily: MONO, fontSize: v ? 28 : 26, color: C.ink2 }}>Satu inti Rust untuk semua platform</div>
      </Fade>
    </Wrap>
  );
};

// 10. Ajakan
const Cta: React.FC<P> = ({ d }) => {
  const v = useV();
  const s = useSpring(0, 12);
  const btn = useSpring(34, 14);
  return (
    <Wrap d={d}>
      <AbsoluteFill style={{ alignItems: "center", justifyContent: "center" }}>
        <div style={{ transform: `scale(${0.5 + 0.5 * s})`, opacity: s, marginBottom: 30 }}>
          <Logo size={170} />
        </div>
        <Kinetic text="Djie Shell" delay={8} size={120} />
        <Fade delay={22} style={{ marginTop: 16 }}>
          <div style={{ fontSize: v ? 40 : 36, color: C.ink2 }}>Gratis · open source · tanpa iklan</div>
        </Fade>
        <div style={{ display: "flex", flexDirection: v ? "column" : "row", gap: 26, marginTop: 56, transform: `scale(${0.7 + 0.3 * btn})`, opacity: btn }}>
          <div style={{ padding: "26px 44px", borderRadius: 20, background: GRAD, color: "#06110f", fontSize: 32, fontWeight: 700, boxShadow: `0 30px 70px -20px ${C.teal}`, display: "flex", gap: 14, alignItems: "center" }}>
            <AppleIcon size={32} /> Download untuk Mac
          </div>
          <div style={{ padding: "26px 44px", borderRadius: 20, background: "rgba(255,255,255,0.06)", border: "1px solid rgba(255,255,255,0.14)", color: C.ink, fontSize: 32, fontWeight: 700, display: "flex", gap: 14, alignItems: "center" }}>
            <WindowsIcon size={30} /> Download untuk Windows
          </div>
          <div style={{ padding: "26px 44px", borderRadius: 20, background: "rgba(255,255,255,0.06)", border: "1px solid rgba(255,255,255,0.14)", color: C.ink, fontSize: 32, fontWeight: 700, display: "flex", gap: 14, alignItems: "center" }}>
            <span style={{ fontSize: 32 }}>🐧</span> Download untuk Linux
          </div>
        </div>

        <Fade delay={56} style={{ marginTop: 48 }}>
          <div style={{ fontFamily: MONO, fontSize: 30, color: C.teal }}>masadjie.github.io/djie-shell</div>
        </Fade>
      </AbsoluteFill>
    </Wrap>
  );
};

const COMPONENTS: Record<string, React.FC<P>> = {
  chaos: Chaos,
  problem: Problem,
  logo: LogoScene,
  hosts: Hosts,
  terminal: Terminal,
  sftp: Sftp,
  database: Database,
  tools: Tools,
  security: Security,
  platforms: Platforms,
  platforms3: Platforms3,
  dashboard: Dashboard,
  multi: Multi,
  admin: Admin,
  docker: Docker,
  backup: Backup,
  extras: Extras,
  cta: Cta06,
  hook: Hook,
  import: Import,
  more: More,
  mobile: Mobile,
  donate: Donate,
};
