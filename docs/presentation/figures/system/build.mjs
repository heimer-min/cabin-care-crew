// CABIN CARE 시스템 그림 — 기내 단면 모형 (anatomy 스킬 방식)
// 실행: node docs/presentation/figures/system/build.mjs [--light]
// 스킬 폴더(환경 변수 ANATOMY_KIT)의 kit를 읽기만 한다. 결과: 같은 폴더의 system.html / system-light.html
import { writeFileSync, readFileSync, readdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

// anatomy 스킬 폴더: 환경 변수 ANATOMY_KIT, 없으면 ~/anatomy-lab 안에서 kit/iso-kit.mjs가 있는 폴더를 찾는다
import { existsSync, readdirSync as ls } from "node:fs";
import { homedir } from "node:os";
function findKit(dir, depth = 0) {
  if (existsSync(join(dir, "kit", "iso-kit.mjs"))) return dir;
  if (depth > 4) return null;
  let names = [];
  try { names = ls(dir, { withFileTypes: true }).filter((d) => d.isDirectory() && d.name !== "node_modules" && d.name !== ".git").map((d) => d.name); } catch { return null; }
  for (const n of names) { const hit = findKit(join(dir, n), depth + 1); if (hit) return hit; }
  return null;
}
const KIT = process.env.ANATOMY_KIT || findKit(join(homedir(), "anatomy-lab"));
if (!KIT) { console.error("anatomy 스킬 폴더를 찾지 못했어요. ANATOMY_KIT=<스킬 폴더> node build.mjs 로 실행하세요."); process.exit(1); }
const k = await import(pathToFileURL(join(KIT, "kit/iso-kit.mjs")).href);
const { kitScript } = await import(pathToFileURL(join(KIT, "scripts/inline-kit.mjs")).href);

const HERE = dirname(fileURLToPath(import.meta.url));
const theme = process.argv.includes("--light") ? "light" : "dark";
const WIDTH = 900;
const HEIGHT = 600;

// 세계 좌표: x = 비행기 길이(앞쪽 = -x), y = 폭(왼쪽 창가 = -y), z = 위. 약 1단위 = 1cm 느낌
const FLOOR = { x: -156, y: -64, w: 286, d: 128, r: 4 };
const WALL = { x: -156, y: -72, w: 282, d: 8, r: 1 };
const WALL_H = 92;
const SEAT_W = 16;
const ROWS = [{ n: 29, x: 28 }, { n: 30, x: 60 }]; // 29열은 왼쪽 3석만(30C 앞 좌석에 QR)
const LEFT = ["A", "B", "C"].map((s, i) => ({ s, y: -64 + i * SEAT_W }));
const RIGHT = ["G", "H", "J"].map((s, i) => ({ s, y: 16 + i * SEAT_W }));
const GALLEY = { x: -152, y: -64, w: 56, d: 30, r: 2 };
const COUNTER = { x: -152, y: -34, w: 56, d: 14, r: 2 };
const RACK = { x: -88, y: -63, w: 38, d: 24, r: 1 };

const P = k.fitProjection(
  [...k.boxCorners(FLOOR, -10, 0), ...k.boxCorners(WALL, 0, WALL_H), [-87, -68, 140], [FLOOR.x + FLOOR.w, 64, 50]],
  WIDTH,
  HEIGHT,
  { pad: 26, azimuth: 45 },
);

const at = (p) => k.iso(p, P);
const S = (paths, style) => k.solidSvg(paths, style);
const L = (d, style) => k.lineSvg(d, style);
const D = (pts, style) => k.dotsSvg(pts, style);
const poly = (pts, closed = false) => k.pathOf(pts.map(at), closed);
const depth = (p) => k.depthOf(p, P);
const items = []; // { key, svg } 뒤에서 앞으로
const add = (key, svg) => items.push({ key: typeof key === "number" ? key : depth(key), svg });
const fx = (name, svg, on = false) => `<g data-fx="${name}" style="opacity:${on ? 1 : 0}">${svg}</g>`;

// ── 바닥과 벽 ─────────────────────────────────────────────
function floor() {
  const out = [`<path class="iso-halo" d="${k.haloOf(FLOOR, -10, 10, P)}"/>`];
  out.push(S(k.slabOf(FLOOR, -10, 10, P, 4, 1.2), { tone: "lo" }));
  // 통로 카펫과 좌석 레일
  out.push(L(k.lineOnTop([FLOOR.x + 2, -16], [FLOOR.x + FLOOR.w - 2, -16], 0, P), { tone: "faint" }));
  out.push(L(k.lineOnTop([FLOOR.x + 2, 16], [FLOOR.x + FLOOR.w - 2, 16], 0, P), { tone: "faint" }));
  for (const y of [-58, -26, 22, 54]) out.push(L(k.lineOnTop([-20, y], [FLOOR.x + FLOOR.w - 4, y], 0, P), { tone: "faint" }));
  const ticks = k.topTicks(FLOOR.x + 6, FLOOR.x + FLOOR.w - 6, 4, 5, 62.5, 0, [1.4, 2.6], P);
  out.push(L(ticks.minor, { tone: "faint" }), L(ticks.major, { tone: "lo" }));
  out.push(D(k.corners(FLOOR, 5).map(([x, y]) => at([x, y, 0])), { size: 0.5 }));
  return out.join("");
}

function wall() {
  const out = [S(k.slabOf(WALL, 0, WALL_H, P, 2, 0.6), { tone: "mid" })];
  const f = WALL.y + WALL.d; // 보이는 앞면(y)
  // 창문: 좌석 줄마다 하나
  for (const r of ROWS) {
    const cx = r.x + 10, z0 = 46, z1 = 70, hw = 7;
    const win = [];
    for (let i = 0; i <= 16; i++) {
      const t = (i / 16) * Math.PI * 2;
      win.push([cx + Math.cos(t) * hw, f, (z0 + z1) / 2 + Math.sin(t) * (z1 - z0) / 2]);
    }
    out.push(`<path class="iso-solid" data-tone="lo" d="${poly(win, true)}"/>`);
    out.push(L(poly(win.map(([x, y, z]) => [cx + (x - cx) * 0.72, y, (z0 + z1) / 2 + (z - (z0 + z1) / 2) * 0.78]), true), { tone: "faint" }));
    out.push(L(poly([[cx - 5, f, 66], [cx + 5, f, 66]]), { tone: "faint" }));
  }
  // 벽 패널 이음새와 짐칸 아래 선
  for (const x of [-100, -30, 30, 96]) out.push(L(poly([[x, f, 2], [x, f, WALL_H - 2]]), { tone: "faint" }));
  out.push(L(poly([[WALL.x + 1, f, 80], [WALL.x + WALL.w - 1, f, 80]]), { tone: "lo" }));
  return out.join("");
}

// ── 갤리와 사무장 폰 ──────────────────────────────────────
function galley() {
  const out = [S(k.slabOf(GALLEY, 0, 74, P, 3, 0.8), { tone: "mid" })];
  const f = GALLEY.y + GALLEY.d;
  // 카트 칸 두 개와 위 수납함
  for (const [x0, x1] of [[GALLEY.x + 3, GALLEY.x + 27], [GALLEY.x + 29, GALLEY.x + 53]]) {
    out.push(L(poly([[x0, f, 2], [x1, f, 2], [x1, f, 36], [x0, f, 36]], true), { tone: "lo" }));
    out.push(L(poly([[x0 + 3, f, 30], [x1 - 3, f, 30]]), { tone: "faint" }));
    out.push(D([at([(x0 + x1) / 2, f, 33])], { size: 0.5 }));
  }
  for (const x0 of [0, 1, 2, 3].map((i) => GALLEY.x + 3 + i * 13)) out.push(L(poly([[x0, f, 50], [x0 + 11.5, f, 50], [x0 + 11.5, f, 70], [x0, f, 70]], true), { tone: "lo" }));
  out.push(D([0, 1, 2, 3].map((i) => at([GALLEY.x + 8.75 + i * 13, f, 60])), { size: 0.45 }));
  return out.join("");
}
function counter() {
  const out = [S(k.slabOf(COUNTER, 0, 38, P, 3, 0.6), { tone: "mid" })];
  const f = COUNTER.y + COUNTER.d;
  out.push(L(poly([[COUNTER.x + 4, f, 6], [COUNTER.x + 52, f, 6], [COUNTER.x + 52, f, 32], [COUNTER.x + 4, f, 32]], true), { tone: "faint" }));
  out.push(L(poly([[COUNTER.x + 28, f, 6], [COUNTER.x + 28, f, 32]]), { tone: "faint" }));
  out.push(S(k.slabOf({ x: COUNTER.x - 1, y: COUNTER.y - 1, w: COUNTER.w + 2, d: COUNTER.d + 2, r: 2 }, 38, 1.5, P, 3, 0.4), { tone: "mid" }));
  return out.join("");
}

// 납작하게 놓인 폰 (화면 위로). name: 화면 빛 효과 이름
function phone(cx, cy, z, name, { w = 9, d = 5 } = {}) {
  const body = { x: cx - w / 2, y: cy - d / 2, w, d, r: 1.1 };
  const screen = k.insetPlan(body, 0.7);
  const out = [S(k.slabOf(body, z, 1.2, P, 4, 0.3), { tone: "hi", crease: "lo" })];
  out.push(`<path class="iso-solid" data-tone="lo" d="${k.planOutline(screen, z + 1.2, P, 4)}"/>`);
  out.push(fx(name, `<path class="iso-solid" data-tone="lit" data-lit="" d="${k.planOutline(screen, z + 1.22, P, 4)}"/>`));
  out.push(D([at([cx + w / 2 - 1.1, cy, z + 1.2])], { size: 0.35, tone: "lo" }));
  return out.join("");
}

// ── 장비 선반: 기내 서버 · 젯슨 · 와이파이 공유기 ───────────
function rack() {
  const out = [`<path class="iso-halo" d="${k.haloOf(RACK, 0, 1, P)}"/>`];
  const posts = k.corners(RACK, 1.5);
  const back = posts.filter(([x, y]) => depth([x, y, 0]) < depth([RACK.x + RACK.w / 2, RACK.y + RACK.d / 2, 0]));
  const front = posts.filter((p) => !back.includes(p));
  const post = ([x, y]) => S(k.slabOf({ x: x - 1.5, y: y - 1.5, w: 3, d: 3, r: 0.4 }, 0, 62, P, 2), { tone: "mid", crease: "none" });
  back.forEach((p) => out.push(post(p)));
  for (const z of [1, 28, 50]) out.push(S(k.slabOf(k.insetPlan(RACK, 0.5), z, 1.6, P, 2, 0.3), { tone: "lo" }));
  // 기내 서버: 앞면에 디스크 칸과 불빛
  out.push('<g data-dev="srv">');
  const srv = { x: RACK.x + 3, y: RACK.y + 3, w: RACK.w - 6, d: RACK.d - 6, r: 1 };
  out.push(S(k.slabOf(srv, 2.6, 22, P, 2, 0.5), { tone: "hi", crease: "lo" }));
  const fx_ = srv.x + srv.w, fy = srv.y + srv.d;
  for (let i = 0; i < 4; i++) {
    const y0 = srv.y + 2 + i * 4.4;
    out.push(L(poly([[fx_, y0, 6], [fx_, y0 + 3.4, 6], [fx_, y0 + 3.4, 20], [fx_, y0, 20]], true), { tone: "lo" }));
  }
  for (let i = 0; i < 5; i++) out.push(L(poly([[srv.x + 2 + i * 6, fy, 5], [srv.x + 2 + i * 6, fy, 22]]), { tone: "faint" }));
  out.push(D([0, 1, 2].map((i) => at([fx_, srv.y + 4 + i * 5, 22.6])), { size: 0.5, tone: "lo" }));
  out.push(fx("srv", D([0, 1, 2].map((i) => at([fx_, srv.y + 4 + i * 5, 22.6])), { size: 0.75, tone: "hi" }) + `<path class="iso-solid" data-tone="lit" data-lit="" d="${k.planOutline(k.insetPlan(srv, 3), 24.62, P, 2)}" style="opacity:.35"/>`));
  out.push('</g><g data-dev="jet">');
  // 젯슨: 방열판 달린 작은 상자
  const jet = { x: RACK.x + 6, y: RACK.y + 5, w: 22, d: 14, r: 1.2 };
  out.push(S(k.slabOf(jet, 29.6, 8, P, 3, 0.5), { tone: "mid" }));
  out.push(S(k.slabOf(k.insetPlan(jet, 2), 37.6, 1.2, P, 3, 0.2), { tone: "hi", crease: "lo" }));
  for (let i = 0; i < 8; i++) {
    const x = jet.x + 3.5 + i * 2.1;
    out.push(S(k.slabOf({ x, y: jet.y + 2.6, w: 0.8, d: jet.d - 5.2, r: 0.2 }, 38.8, 3.4, P, 1), { tone: "mid", crease: "none" }));
  }
  out.push(D([at([jet.x + jet.w, jet.y + 4, 34]), at([jet.x + jet.w, jet.y + 7, 34])], { size: 0.45, tone: "lo" }));
  out.push(fx("jet", D([at([jet.x + jet.w, jet.y + 4, 34]), at([jet.x + jet.w, jet.y + 7, 34])], { size: 0.8, tone: "hi" }) + `<path class="iso-solid" data-tone="lit" data-lit="" d="${k.planOutline(k.insetPlan(jet, 2), 38.82, P, 3)}" style="opacity:.4"/>`));
  out.push('</g><g data-dev="rt">');
  // 와이파이 공유기 + 안테나 두 개
  const rt = { x: RACK.x + 8, y: RACK.y + 6, w: 20, d: 11, r: 1.5 };
  out.push(S(k.slabOf(rt, 51.6, 4, P, 3, 0.5), { tone: "hi", crease: "lo" }));
  out.push(D([0, 1, 2, 3].map((i) => at([rt.x + rt.w, rt.y + 2.5 + i * 2, 53.6])), { size: 0.4, tone: "lo" }));
  for (const x of [rt.x + 3, rt.x + rt.w - 3]) out.push(S(k.cylinder(x, rt.y + 2, 0.8, 55.6, 12, P, 10), { tone: "mid", crease: "none" }));
  out.push(fx("rt", D([0, 1, 2, 3].map((i) => at([rt.x + rt.w, rt.y + 2.5 + i * 2, 53.6])), { size: 0.7, tone: "hi" })));
  out.push("</g>");
  front.forEach((p) => out.push(post(p)));
  // 선반 안 케이블(서버·젯슨 → 공유기)
  out.push(k.wireSvg(at([srv.x + srv.w - 2, srv.y + 1, 24.6]), at([rt.x + rt.w - 4, rt.y + 1, 51.6]), { via: [at([srv.x + srv.w - 2, RACK.y + 1.4, 40])], tone: "lo" }));
  out.push(D(k.corners(RACK, 4).map(([x, y]) => at([x, y, 51.6])), { size: 0.4 }));
  return out.join("");
}

// 위성 안테나(돔) — 벽 위, 장비 선반 위쪽
const ANT = [-69, -68];
function antenna() {
  const out = [];
  const [x, y] = ANT;
  out.push(S(k.slabOf({ x: x - 9, y: y - 4, w: 18, d: 8, r: 1 }, WALL_H, 2, P, 2, 0.4), { tone: "mid" }));
  out.push(S(k.cylinder(x, y, 2, WALL_H + 2, 8, P, 16), { tone: "mid", crease: "none" }));
  out.push(S(k.cylinder(x, y, 8, WALL_H + 10, 3, P, 40, 0.6), { tone: "mid" }));
  out.push(S(k.cylinder(x, y, 6.4, WALL_H + 13, 3, P, 40, 1.2), { tone: "hi", crease: "lo" }));
  out.push(S(k.cylinder(x, y, 3.6, WALL_H + 16, 2, P, 32, 1.2), { tone: "hi", crease: "lo" }));
  out.push(L(k.sideArc(x, y, 8, WALL_H + 11.5, P, 24), { tone: "faint" }));
  out.push(D([at([x - 7, y, WALL_H + 2]), at([x + 7, y, WALL_H + 2])], { size: 0.45 }));
  out.push(fx("ant", D([at([x, y, WALL_H + 18])], { size: 1.3, tone: "hi", pulse: true })));
  // 공유기에서 안테나로 가는 케이블(벽을 타고)
  out.push(k.wireSvg(at([RACK.x + 10, RACK.y + 6, 55.6]), at([x - 4, y + 4, WALL_H]), { via: [at([RACK.x + 10, -63.4, 62]), at([x - 4, -63.4, 86])], tone: "lo" }));
  return out.join("");
}

// ── 좌석 ──────────────────────────────────────────────────
function seat(x0, y0, { tray = false, qr = false, call = false } = {}) {
  const out = [];
  out.push(S(k.slabOf({ x: x0 + 2, y: y0 + 3, w: 3, d: 2, r: 0.4 }, 0, 12, P, 1), { tone: "lo", crease: "none" }));
  out.push(S(k.slabOf({ x: x0 + 14, y: y0 + 11, w: 3, d: 2, r: 0.4 }, 0, 12, P, 1), { tone: "lo", crease: "none" }));
  out.push(S(k.slabOf({ x: x0, y: y0 + 0.6, w: 19, d: SEAT_W - 1.2, r: 2 }, 12, 4, P, 3, 0.5), { tone: "mid" }));
  out.push(S(k.slabOf({ x: x0 + 0.6, y: y0 + 1.2, w: 16, d: SEAT_W - 2.4, r: 3 }, 16, 3.4, P, 4, 1), { tone: "mid" }));
  out.push(L(k.lineOnTop([x0 + 3, y0 + SEAT_W / 2], [x0 + 14, y0 + SEAT_W / 2], 19.4, P), { tone: "faint" }));
  out.push(S(k.slabOf({ x: x0 + 17, y: y0 + 0.8, w: 5, d: SEAT_W - 1.6, r: 2 }, 16, 30, P, 3, 0.8), { tone: "mid" }));
  out.push(S(k.slabOf({ x: x0 + 16.4, y: y0 + 2.6, w: 5.4, d: SEAT_W - 5.2, r: 2 }, 46, 5, P, 3, 1), { tone: "mid" }));
  const back = x0 + 22; // 등받이 뒷면(+x, 뒷줄 승객 쪽)
  out.push(L(poly([[back, y0 + 2.4, 40], [back, y0 + SEAT_W - 2.4, 40]]), { tone: "faint" }));
  if (qr) {
    out.push('<g data-dev="qr">');
    const q = [[back + 0.1, y0 + 4.5, 31], [back + 0.1, y0 + 11.5, 31], [back + 0.1, y0 + 11.5, 38], [back + 0.1, y0 + 4.5, 38]];
    out.push(`<path class="iso-solid" data-tone="hi" d="${poly(q, true)}"/>`);
    const cells = [[0, 0], [0, 4], [4, 0], [2, 2], [4, 4], [1, 3], [3, 1], [2, 4], [4, 2]];
    for (const [a, b] of cells) {
      const yy = y0 + 5.2 + a * 1.3, zz = 31.7 + b * 1.3;
      out.push(`<path class="iso-solid" data-tone="lo" d="${poly([[back + 0.2, yy, zz], [back + 0.2, yy + 1.1, zz], [back + 0.2, yy + 1.1, zz + 1.1], [back + 0.2, yy, zz + 1.1]], true)}"/>`);
    }
    out.push(fx("qr", `<path class="iso-solid" data-tone="lit" data-lit="" d="${poly(q, true)}" style="opacity:.55"/>`));
    out.push("</g>");
  }
  if (tray) {
    const t = { x: back, y: y0 + 1.2, w: 14, d: SEAT_W - 2.4, r: 1 };
    out.push(S(k.slabOf({ x: back, y: y0 + 1.4, w: 10.6, d: 1, r: 0.3 }, 27.4, 1, P, 1), { tone: "lo", crease: "none" }));
    out.push(S(k.slabOf(t, 27, 1.4, P, 2, 0.3), { tone: "mid" }));
    out.push(L(k.planOutline(k.insetPlan(t, 1.2), 28.4, P, 2), { tone: "faint" }));
  }
  return out.join("");
}
function armrest(x0, y) {
  return S(k.slabOf({ x: x0 + 3, y: y - 1.2, w: 16, d: 2.4, r: 0.8 }, 16, 7.6, P, 2, 0.4), { tone: "mid" });
}

// ── 승무원 거치대(YAL·YAR) ────────────────────────────────
function stand(cx, cy, name) {
  const out = [`<g data-dev="${name}"><path class="iso-halo" d="${k.haloOf({ x: cx - 5, y: cy - 5, w: 10, d: 10, r: 3 }, 0, 1, P)}"/>`];
  out.push(S(k.cylinder(cx, cy, 5, 0, 1.6, P, 28, 0.4), { tone: "lo" }));
  out.push(S(k.cylinder(cx, cy, 1.2, 1.6, 30, P, 14), { tone: "mid", crease: "none" }));
  out.push(S(k.slabOf({ x: cx - 12, y: cy - 8, w: 24, d: 16, r: 1.6 }, 31.6, 1.4, P, 2, 0.3), { tone: "mid" }));
  out.push(k.faceTextSvg(k.topMatrix([cx, cy - 5.4], 33, P, "x"), name.toUpperCase(), { size: 3.4, tone: "hi", anchor: "middle" }));
  out.push(`<g data-shake="${name}">${phone(cx, cy + 1.5, 33, name, { w: 19, d: 9 })}</g></g>`);
  return out.join("");
}

// 번호판(바닥에 놓인 작은 판)
function tag(x, y, n, z = 0, w = 11) {
  const plan = { x: x - w / 2, y: y - w / 2, w, d: w, r: w * 0.15 };
  return S(k.slabOf(plan, z, 0.8, P, 3, 0.2), { tone: "mid" }) + k.faceTextSvg(k.topMatrix([x, y + w * 0.24], z + 0.8, P, "x"), String(n), { size: w * 0.69, tone: "hi", anchor: "middle" });
}

// ── 조립(뒤에서 앞으로) ───────────────────────────────────
add(-1e6, floor());
add(-1e5, wall());
add(-9e4, `<g data-dev="ant">${antenna()}</g>`);
add([GALLEY.x + 30, GALLEY.y + 15, 30], galley());
add([COUNTER.x + 30, COUNTER.y + 7, 20], counter());
add([COUNTER.x + 30, -27, 40], `<g data-dev="pur">${phone(COUNTER.x + 30, -27, 39.5, "pur", { w: 19, d: 10 })}</g>`);
add([RACK.x + 19, RACK.y + 12, 30], rack());
add([108, -11, 10], stand(108, -11, "yal"));
add([108, 11, 10], stand(108, 11, "yar"));
for (const r of ROWS) {
  for (const blk of r.n === 29 ? [LEFT] : [LEFT, RIGHT]) {
    for (const s of blk) {
      const isQR = r.n === 29 && s.s === "C";
      add([r.x + 10, s.y + 8, 20], seat(r.x, s.y, { tray: isQR, qr: isQR }));
    }
    const ys = [blk[0].y, blk[0].y + SEAT_W * 3];
    for (const y of ys) add([r.x + 10, y + 0.5, 22], armrest(r.x, y));
  }
}
// 30C 승객 폰(29C 좌석 뒤 접이식 테이블 위)과 콜버튼(30C 팔걸이)
const TRAY_PHONE = [ROWS[0].x + 29, LEFT[2].y + 8, 28.4];
add([TRAY_PHONE[0], TRAY_PHONE[1], 40], `<g data-dev="p">${phone(TRAY_PHONE[0], TRAY_PHONE[1], TRAY_PHONE[2], "p", { w: 11, d: 13 })}</g>`);
const CALL = [ROWS[1].x + 14, LEFT[2].y + SEAT_W, 23.6];
add([CALL[0], CALL[1] + 1, 30], `<g data-dev="call">` + S(k.cylinder(CALL[0], CALL[1], 1.1, 23.6, 0.8, P, 14), { tone: "hi", crease: "lo" }) + fx("call", D([at([CALL[0], CALL[1], 24.4])], { size: 1.4, tone: "hi", pulse: true })) + "</g>");
// 번호판
items.sort((a, b) => a.key - b.key);

// ── 데이터가 다니는 길(무선은 점선, 선반 안은 케이블) ────────
const N = {
  qr: [ROWS[0].x + 22.2, LEFT[2].y + 8, 34.5],
  p: [TRAY_PHONE[0], TRAY_PHONE[1], 30],
  rt: [RACK.x + 18, RACK.y + 11.5, 56],
  srv: [RACK.x + RACK.w - 3, RACK.y + 12, 14],
  jet: [RACK.x + 28, RACK.y + 12, 34],
  ant: [ANT[0], ANT[1], WALL_H + 19],
  sky: [ANT[0] - 18, ANT[1], 140],
  pur: [COUNTER.x + 30, -27, 41],
  yal: [108, -10, 34.6],
  yar: [108, 12, 34.6],
  call: [CALL[0], CALL[1], 24.4],
};
// ── 기기 이름과 색 ────────────────────────────────────────
const COLOR = { pax: "#2F80ED", srv: "#27AE60", ai: "#9B51E0", crew: "#F2994A", net: "#2D9CDB", out: "#EB5757" };
const NAME = {
  qr: ["좌석 QR", "pax"], p: ["승객 폰 · 30C", "pax"], rt: ["와이파이", "net"], srv: ["기내 서버", "srv"],
  jet: ["기내 로컬 AI 서버", "ai"], ant: ["위성 안테나", "out"], sky: ["바깥 인터넷", "out"], pur: ["사무장 폰", "crew"],
  yal: ["YAL 폰 · 30C 담당", "crew"], yar: ["YAR 폰 · 조용", "crew"], call: ["콜버튼", "out"],
};
const SCREEN = Object.fromEntries(Object.entries(N).map(([n, p]) => [n, at(p)]));
// 실제 시연 구성에서만 보이는 바깥 장소(화면 좌표)
Object.assign(SCREEN, { inet: [600, 58], db: [790, 150], home: [190, 70], wx: [852, 46] });
Object.assign(NAME, { inet: ["인터넷", "net"], db: ["인터넷 데이터베이스 · Supabase", "srv"], home: ["우리 집 로컬 AI 서버", "ai"], wx: ["날씨 서비스", "out"] });
function extSvg() {
  const [ix, iy] = SCREEN.inet, [dx, dy] = SCREEN.db, [hx, hy] = SCREEN.home, [wx, wy] = SCREEN.wx;
  const cloud = `<g data-ext="inet"><path d="M${ix - 46},${iy + 16} a18,18 0 0,1 8,-30 a24,24 0 0,1 40,-12 a20,20 0 0,1 36,8 a16,16 0 0,1 4,34 z" fill="#fff" stroke="${COLOR.net}" stroke-width="2.4"/><text x="${ix}" y="${iy + 6}" class="sys-ext-t" fill="${COLOR.net}">인터넷</text></g>`;
  const db = `<g data-ext="db"><path d="M${dx - 30},${dy - 22} v40 a30,9 0 0,0 60,0 v-40" fill="#eafaf1" stroke="${COLOR.srv}" stroke-width="2.4"/><ellipse cx="${dx}" cy="${dy - 22}" rx="30" ry="9" fill="#d5f5e3" stroke="${COLOR.srv}" stroke-width="2.4"/><path d="M${dx - 30},${dy - 6} a30,9 0 0,0 60,0 M${dx - 30},${dy + 8} a30,9 0 0,0 60,0" fill="none" stroke="${COLOR.srv}" stroke-width="1.4" opacity=".7"/><text x="${dx}" y="${dy + 46}" class="sys-ext-n" fill="${COLOR.srv}">인터넷 데이터베이스</text><text x="${dx}" y="${dy + 63}" class="sys-ext-s2" fill="${COLOR.srv}">(Supabase)</text></g>`;
  const home = `<g data-ext="home"><path d="M${hx - 36},${hy - 4} L${hx},${hy - 34} L${hx + 36},${hy - 4}" fill="none" stroke="${COLOR.ai}" stroke-width="2.6" stroke-linejoin="round"/><rect x="${hx - 28}" y="${hy - 6}" width="56" height="40" rx="3" fill="#f4ecfb" stroke="${COLOR.ai}" stroke-width="2.4"/><rect x="${hx - 14}" y="${hy + 2}" width="28" height="17" rx="2" fill="${COLOR.ai}"/><text x="${hx}" y="${hy + 15}" class="sys-ext-s" fill="#fff">AI</text><path d="M${hx - 8},${hy + 26} h16" stroke="${COLOR.ai}" stroke-width="2.4"/><text x="${hx}" y="${hy + 56}" class="sys-ext-n" fill="${COLOR.ai}">우리 집</text><text x="${hx}" y="${hy + 74}" class="sys-ext-n" fill="${COLOR.ai}">로컬 AI 서버</text></g>`;
  const sun = `<g data-ext="wx"><circle cx="${wx - 8}" cy="${wy - 6}" r="11" fill="#fdecec" stroke="${COLOR.out}" stroke-width="2.2"/><path d="M${wx - 20},${wy + 14} a9,9 0 0,1 6,-14 a12,12 0 0,1 22,-2 a9,9 0 0,1 8,16 z" fill="#fff" stroke="${COLOR.out}" stroke-width="2.2"/><text x="${wx - 4}" y="${wy + 38}" class="sys-ext-n" fill="${COLOR.out}">날씨 서비스</text></g>`;
  return `<g class="sys-ext">${cloud}${db}${home}${sun}</g>`;
}
const radio = ["p", "pur", "yal", "yar"].map((n) => L(poly([N[n], N.rt]), { tone: "faint", dotted: true })).join("");

const svg = k.figureSvg({
  width: WIDTH,
  height: HEIGHT,
  label: "보잉 777 객실을 잘라 본 모형. 갤리와 사무장 폰, 장비 선반(기내 서버·기내 로컬 AI 서버·와이파이), 벽 위의 위성 안테나, 29~30열 좌석과 30C 승객의 폰, 통로의 승무원 YAL·YAR 폰. 색 있는 공이 주문이나 질문을 싣고 기기 사이를 오간다.",
  body: [
    ...items.map((i) => i.svg),
    `<g data-part="radio">${radio}</g>`,
    extSvg(),
    `<path data-part="trail" class="sys-trail" d=""/>`,
    `<g data-part="packet" style="opacity:0"><circle r="12" class="sys-halo"/><circle r="5.5" class="sys-dot"/></g>`,
  ],
});

// ── 단계: 발표 말투로 한두 문장. focus = 밝게 보일 기기 ─────────
const OVERVIEW = {
  path: [], kind: "srv", focus: ["p", "rt", "srv", "jet", "pur", "yal", "ant"], data: "",
  sayDemo: "이번 시연에서는 기내 서버 대신 인터넷의 데이터베이스(Supabase)가, 기내 로컬 AI 서버 대신 우리 집 로컬 AI 서버가 같은 일을 해요. 비행기 안 장비 선반은 쓰지 않아요.",
  say: "비행기 안을 잘라 본 모형이에요. [다음]을 누르면 승객 요청이 어떻게 처리 되는지 차례로 볼 수 있어요.",
};
const FLOWS = [
  {
    name: "① 그냥 주문할 때",
    steps: [
      OVERVIEW,
      { path: ["pur", "rt", "srv"], kind: "crew", table: { title: "운항편 표 (flights)", cols: ["편명", "날짜", "비행기", "상태"], rows: [["KE901", "11/27", "HL8250", "운항 중"]], hi: [[0,3]] }, shot: ["crew-start.jpg", "사무장 앱 설정 · [비행 시작]"], data: "비행 시작 · KE901 · 11월 27일", fx: { pur: 1, rt: 1, srv: 1 }, sayDemo: "사무장이 [비행 시작]을 눌러요. 폰이 인터넷을 거쳐, 인터넷에 있는 데이터베이스(Supabase)에 \"오늘 KE901 비행 시작\"을 적어요.", say: "사무장이 [비행 시작]을 누르면 오늘 KE901 비행이 시작됐다는 사실이 기내 서버에 전달돼요." },
      { path: ["srv", "rt", "p"], kind: "srv", table: { title: "운항편 표 (flights)", cols: ["편명", "날짜", "비행기", "상태"], rows: [["KE901", "11/27", "HL8250", "운항 중"]], hi: [] }, before: ["pass-off.jpg", "비행 시작 전 · '예정', 요청 버튼이 흐림"], shot: ["pass-on.jpg", "비행 시작 후 · '운항 중', 요청 버튼이 켜짐"], data: "기내 서비스 요청 버튼 활성화", fx: { p: 0.5 }, sayDemo: "인터넷 데이터베이스가 승객 폰에 바로 알려 줘요. 승객 화면의 [요청하기] 버튼이 켜져요.", say: "기내 데이터베이스 서버가 승객 폰에 비행이 시작됐다고 전달하면 탑승권의 [기내 서비스 요청] 버튼이 활성화돼요." },
      { path: ["qr", "p"], kind: "pax", shot: ["qr-30c.jpg", "30C 좌석 QR · 주소에 비행기 번호와 좌석만"], data: "비행기 HL8250 · 좌석 30C", fx: { qr: 1 }, say: "승객이 좌석의 QR을 찍으면 승객용 화면에 접속돼요. QR에는 비행기 번호와 좌석 번호, 이 두 가지 정보가 들어 있어요." },
      { path: ["p", "rt", "srv"], kind: "pax", table: { title: "요청 표 (requests)", cols: ["좌석", "주문", "운항편", "상태", "처리"], rows: [["30C", "커피 2 · 담요 1", "", "접수됨", ""]], hi: [[0,0],[0,1],[0,3]] }, shot: ["order.jpg", "승객 요청 화면 · 커피 ×2와 담요를 담음"], data: "30C · 커피 2잔 · 담요 1장", fx: { p: 1 }, sayDemo: "승객이 커피 두 잔과 담요 한 장을 골라 보내요. 주문은 휴대폰 인터넷을 타고 인터넷 데이터베이스(supabase)로 가서, 요청 표에 새 줄로 적혀요.", say: "승객이 커피 두 잔과 담요 한 장을 골라 보내요. 주문은 와이파이를 타고 기내 데이터베이스 서버로 가서, 요청 표에 새 줄로 적혀요." },
      { path: [], at: "srv", kind: "srv", focus: ["srv"], table: { title: "요청 표 (requests)", cols: ["좌석", "주문", "운항편", "상태", "처리"], rows: [["30C", "커피 2 · 담요 1", "KE901-11/27", "접수됨", ""]], hi: [[0,2]] }, data: "+ 운항편 KE901 · 11월 27일", fx: { srv: 1 }, sayDemo: "승객 폰은 비행기 번호와 좌석만 보냈어요. '운항편' 칸은 데이터베이스가 스스로 채워요. 양식에 안 맞는 주문(없는 좌석 등)은 아예 적히지 않아요.", say: "승객 폰은 비행기 번호와 좌석만 보냈어요. '운항편' 칸은 기내 서버가 스스로 채워요. 양식에 안 맞는 주문(없는 좌석 등)은 아예 적히지 않아요." },
      { path: ["srv", "rt", "yal"], kind: "srv", focus: ["yar"], table: { title: "요청 표 (requests)", cols: ["좌석", "주문", "운항편", "상태", "처리"], rows: [["30C", "커피 2 · 담요 1", "KE901-11/27", "접수됨", ""]], hi: [] }, shot: ["crew-new.jpg", "YAL 폰 요청 보드 · 30C 새 주문(NEW)"], data: "새 줄: 30C · 커피 2잔 · 담요 1장", fx: { yal: 1 }, shake: "yal", sayDemo: "표에 새 줄이 생기면 승무원 폰들이 인터넷으로 바로 알아채요. 그중 30C를 맡은 YAL의 폰만 울리고, YAR의 폰은 '내 구역이 아니네' 하고 조용해요.", say: "표에 새 줄이 생기면 승무원 폰들이 바로 알아채요. 그중 30C를 맡은 YAL의 폰만 울리고, YAR의 폰은 '내 구역이 아니네' 하고 조용해요." },
      { path: ["yal", "rt", "srv", "rt", "p"], kind: "crew", table: { title: "요청 표 (requests)", cols: ["좌석", "주문", "운항편", "상태", "처리"], rows: [["30C", "커피 2 · 담요 1", "KE901-11/27", "준비 중", "YAL"]], hi: [[0,3],[0,4]] }, shot: ["crew-prep.jpg", "YAL 폰 · '준비 중', 담당 윤서영"], data: "준비 중", fx: { p: 1 }, sayDemo: "YAL이 [준비 시작]을 누르면 데이터베이스의 '상태' 칸이 '준비 중'으로 바뀌고, 그걸 보고 있던 승객 화면에도 바로 '준비 중'이 떠요.", say: "YAL이 [준비 시작]을 누르면 표의 '상태' 칸이 '준비 중'으로 바뀌어요. 그걸 보고 있던 승객 화면에도 바로 '준비 중'이 떠요." },
      { path: ["yal", "rt", "srv", "rt", "p"], kind: "crew", table: { title: "요청 표 (requests)", cols: ["좌석", "주문", "운항편", "상태", "처리"], rows: [["30C", "커피 2 · 담요 1", "KE901-11/27", "완료", "YAL"]], hi: [[0,3]] }, shot: ["my-done.jpg", "승객 화면 MY REQUESTS · '완료'"], data: "완료", fx: { yal: 0.35 }, say: "[완료]를 누르면 승객 화면도 바로 '완료'로 바뀌어요. 새로고침할 필요가 없어요." },
    ],
  },
  {
    name: "② AI에게 말로 할 때",
    steps: [
      OVERVIEW,
      { path: ["p", "rt", "jet"], kind: "ai", shot: ["ai-card.jpg", "AI 기내 도우미 · 승객이 쓴 말과 답"], data: "\"커피 두 잔이랑 담요요\"", fx: { p: 1, rt: 1, jet: 1 }, sayDemo: "승객이 AI에게 \"커피 두 잔이랑 담요요\"라고 써요. 이 말은 인터넷을 거쳐 우리 집 로컬 AI 서버로 가요. 외부 AI 회사로는 가지 않아요.", say: "승객이 AI에게 \"커피 두 잔이랑 담요요\"라고 써요. 이 말은 기내 로컬 AI 서버로 가요. 비행기 밖으로는 나가지 않아요." },
      { path: [], at: "jet", kind: "ai", focus: ["jet"], data: "주문 초안: 커피 2잔 · 담요 1장", fx: { jet: 1 }, sayDemo: "우리 집 로컬 AI 서버가 주문서 초안을 만들어요. 메뉴에 있는지, 품절은 아닌지도 확인해요. 5초쯤 걸려요.", say: "AI가 주문서 초안을 만들어요. 메뉴에 있는지, 품절은 아닌지도 확인해요. 5초쯤 걸려요." },
      { path: ["jet", "rt", "p"], kind: "ai", shot: ["ai-card.jpg", "AI가 만든 요청 카드 · [이대로 요청하기]"], data: "주문 카드 · 아직 안 보냄", fx: { p: 1 }, sayDemo: "초안이 인터넷을 거쳐 승객 폰에 카드로 떠요. 아직 요청 표에도 적히지 않았고, 승무원에게도 아무것도 가지 않았어요.", say: "초안이 승객 폰에 카드로 떠요. 아직 요청 표에도 적히지 않았고, 승무원에게도 아무것도 가지 않았어요." },
      { path: ["p", "rt", "srv", "rt", "yal"], kind: "pax", table: { title: "요청 표 (requests)", cols: ["좌석", "주문", "운항편", "상태", "처리"], rows: [["30C", "커피 2 · 담요 1", "KE901-11/27", "접수됨", ""]], hi: [[0,0],[0,1],[0,2],[0,3]] }, shot: ["crew-new.jpg", "YAL 폰 요청 보드 · 30C 새 주문"], data: "30C · 커피 2잔 · 담요 1장", fx: { srv: 1, yal: 1 }, shake: "yal", sayDemo: "승객이 [이대로 요청하기]를 눌러야 주문이 인터넷 데이터베이스에 적히고 YAL에게 가요. AI가 마음대로 보내는 길은 없어요.", say: "승객이 [이대로 요청하기]를 눌러야 주문이 기내 서버를 거쳐 YAL에게 가요. AI가 마음대로 보내는 길은 없어요." },
      { path: ["p", "rt", "jet"], kind: "ai", shot: ["ai-weather.jpg", "파리 날씨 질문"], data: "\"파리 지금 날씨 어때요?\"", fx: { jet: 1 }, sayDemo: "이번엔 \"파리 지금 날씨 어때요?\"라고 물어요. 이 질문도 우리 집 로컬 AI 서버로 가요.", say: "이번엔 \"파리 지금 날씨 어때요?\"라고 물어요. 이 질문도 기내 로컬 AI 서버로 가요." },
      { path: ["jet", "rt", "ant", "sky"], kind: "out", data: "파리 날씨만 알려 줘", fx: { ant: 1 }, sayDemo: "우리 집 로컬 AI 서버가 인터넷의 날씨 서비스에 파리 날씨만 물어봐요. 승객이 쓴 말은 보내지 않아요.", say: "날씨는 비행기 안에 없는 정보예요. 그래서 위성 안테나로 날씨만 잠깐 받아 와요. 승객이 쓴 말은 밖으로 보내지 않아요." },
      { path: ["sky", "ant", "rt", "jet", "rt", "p"], kind: "out", shot: ["ai-weather.jpg", "실제 답 · 아래에 날씨 출처(Open-Meteo)"], data: "예) 파리 1°C, 맑음", fx: { ant: 0, p: 1 }, say: "받아 온 날씨로 AI가 답을 써서 승객 폰에 보내요. 승무원에게는 가지 않아요." },
      { path: ["p", "rt", "jet", "rt", "p"], kind: "out", focus: ["call"], shot: ["ai-sos.jpg", "실제 화면 · 몸이 안 좋다는 말에는 빨간 안내 카드"], data: "\"가슴이 아파요\" → 콜버튼 안내", fx: { call: 1 }, say: "\"가슴이 아파요\"처럼 몸이 안 좋다는 말에는 AI가 진단하지 않아요. \"바로 콜버튼을 누르세요\"라고만 안내해요." },
    ],
  },
];

// 실제 화면 사진은 html 안에 넣는다(파일 하나만 옮겨도 보이게)
// 페이지의 [✏️ 글자 고치기]로 저장한 글자(texts.json)를 덮어쓴다
const TEXTS_FILE = join(HERE, "texts.json");
const TEXTS = existsSync(TEXTS_FILE) ? JSON.parse(readFileSync(TEXTS_FILE, "utf8")) : { name: {}, steps: {} };
for (const [n, v] of Object.entries(TEXTS.name || {})) if (NAME[n]) NAME[n][0] = v;
FLOWS.forEach((f) => { f.steps[0] = { ...f.steps[0] }; });
for (const [key, o] of Object.entries(TEXTS.steps || {})) {
  const [fi, si] = key.split(".").map(Number);
  const st = FLOWS[fi] && FLOWS[fi].steps[si];
  if (!st) continue;
  for (const k of ["say", "sayDemo", "data"]) if (o[k] != null) st[k] = o[k];
  if (o.cap != null && st.shot) st.shot = [st.shot[0], o.cap];
  if (o.capBefore != null && st.before) st.before = [st.before[0], o.capBefore];
  if (o.table && st.table) st.table = { ...st.table, ...o.table };
}
const UI = {
  flow0: FLOWS[0].name, flow1: FLOWS[1].name, modeCabin: "기내에 설치한다면", modeDemo: "실제 시연 구성",
  title: "CABIN CARE · 기내에 설치한다면", hint: "[다음 ▶]이나 → 키로 한 단계씩",
  caption: "이 그림은 '실제 비행기에 설치한다면' 이렇게 된다는 모습이에요. 이번 시연에서는 기내 서버 대신 인터넷의 데이터베이스(Supabase)가, 기내 로컬 AI 서버 대신 우리 집 로컬 AI 서버가 같은 일을 해요.",
  ...(TEXTS.ui || {}),
};
FLOWS[0].name = UI.flow0; FLOWS[1].name = UI.flow1;
const esc = (t) => String(t).replace(/&/g, "&amp;").replace(/</g, "&lt;");

const SHOTS = Object.fromEntries(readdirSync(join(HERE, "screens")).filter((f) => f.endsWith(".jpg")).map((f) => [f, "data:image/jpeg;base64," + readFileSync(join(HERE, "screens", f)).toString("base64")]));

const live = `
const SHOTS = ${JSON.stringify(SHOTS)};
const FLOWS = ${JSON.stringify(FLOWS)};
const PT = ${JSON.stringify(SCREEN)};
const NAME = ${JSON.stringify(NAME)};
const COLOR = ${JSON.stringify(COLOR)};
const KC = { crew: COLOR.crew, srv: COLOR.srv, pax: COLOR.pax, ai: COLOR.ai, out: COLOR.out };
const W = ${WIDTH}, H = ${HEIGHT};
const wrap = document.querySelector(".sys-wrap");
const stage = document.querySelector(".iso-stage");
const svg = stage.querySelector("svg");
const ovl = wrap.querySelector(".sys-ovl");
const tagsEl = wrap.querySelector(".sys-tags");
const note = document.querySelector("[data-note]");
const tbl = document.querySelector("[data-table]");
const shotEl = document.querySelector("[data-shot]");
const packet = svg.querySelector('[data-part="packet"]');
const trail = svg.querySelector('[data-part="trail"]');
const readout = document.querySelector("[data-readout]");
const head = document.querySelector("[data-head]");
const say = document.querySelector("[data-say]");
const tabs = [...document.querySelectorAll("[data-flow]")];
const prevB = document.querySelector("[data-prev]"), nextB = document.querySelector("[data-next]"), autoB = document.querySelector("[data-auto]");
const fxEls = Object.fromEntries([...svg.querySelectorAll("[data-fx]")].map((e) => [e.dataset.fx, e]));
const devs = [...svg.querySelectorAll("[data-dev], [data-ext]")].map((g) => { if (g.dataset.ext) g.dataset.dev = g.dataset.ext; return g; });
const modeBs = [...document.querySelectorAll("[data-mode]")];
const still = matchMedia("(prefers-reduced-motion: reduce)");
let flow = 0, step = 0, seg = null, frame = 0, last = 0, auto = false, wait = 0;
let vb = [0, 0, W, H], vbFrom = vb.slice(), vbTo = vb.slice(), vbT = 1;

// 공중 아치 길: 구간마다 위로 휘는 곡선을 점으로 만든다
function arcPoints(pts) {
  const out = [pts[0]];
  for (let i = 1; i < pts.length; i++) {
    const a = pts[i - 1], b = pts[i];
    const d = Math.hypot(b[0] - a[0], b[1] - a[1]);
    const lift = Math.min(70, 16 + d * 0.28);
    const c = [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2 - lift];
    for (let t = 1; t <= 24; t++) {
      const u = t / 24, v = 1 - u;
      out.push([v * v * a[0] + 2 * v * u * c[0] + u * u * b[0], v * v * a[1] + 2 * v * u * c[1] + u * u * b[1]]);
    }
  }
  return out;
}
// 카메라: 관련 기기가 다 들어오게, 화면 비율은 그대로
function boxFor(names) {
  if (!names.length) return [0, 0, W, H];
  let x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9;
  for (const n of names) { const [x, y] = PT[n]; x0 = Math.min(x0, x); y0 = Math.min(y0, y - 70); x1 = Math.max(x1, x); y1 = Math.max(y1, y); }
  let w = Math.max(560, x1 - x0 + 260), h = Math.max(373, y1 - y0 + 190);
  if (w / h > W / H) h = w * H / W; else w = h * W / H;
  if (w > W) { w = W; h = H; }
  let cx = (x0 + x1) / 2, cy = (y0 + y1) / 2;
  let x = Math.min(Math.max(cx - w / 2, 0), W - w), y = Math.min(Math.max(cy - h / 2, 0), H - h);
  return [x, y, w, h];
}
function setFx(map) { for (const [n, v] of Object.entries(map || {})) if (fxEls[n]) fxEls[n].style.opacity = v; }
let mode = "cabin";
const EXT = ["inet", "db", "home", "wx"];
const MAP = { rt: "inet", srv: "db", jet: "home", ant: "inet", sky: "wx" };
const CABIN_ONLY = ["srv", "jet", "rt", "ant"];
function view(s) {
  if (mode === "cabin") return s;
  const m = (n) => MAP[n] || n;
  const path = s.path.map(m).filter((n, i, a) => i === 0 || a[i - 1] !== n);
  const fx = Object.fromEntries(Object.entries(s.fx || {}).filter(([k]) => !CABIN_ONLY.includes(k)));
  const focus = (s.focus || []).map(m).filter((n) => n !== "inet" || path.length === 0);
  return { ...s, path, at: s.at && m(s.at), focus: s === FLOWS[flow].steps[0] ? ["p", "pur", "yal", "db", "home"] : focus, fx, say: s.sayDemo || s.say };
}
function stateUpTo(i) { for (const e of Object.values(fxEls)) e.style.opacity = 0; FLOWS[flow].steps.slice(0, i).forEach((s) => setFx(view(s).fx)); }
function shake(name) {
  const g = svg.querySelector('[data-shake="' + name + '"]');
  if (!g || still.matches) return;
  g.animate([{ transform: "translate(0,0)" }, { transform: "translate(-1.6px,0.5px)" }, { transform: "translate(1.6px,-0.5px)" }, { transform: "translate(0,0)" }], { duration: 110, iterations: 8 });
}
// 화면(px) 좌표: 그림 좌표 → 바깥 틀 기준
function toPx([x, y]) {
  const r = stage.getBoundingClientRect(), wr = wrap.getBoundingClientRect();
  return [r.left - wr.left + (x - vb[0]) / vb[2] * r.width, r.top - wr.top + (y - vb[1]) / vb[3] * r.height];
}
let active = [];
function layoutTags() {
  const wr = wrap.getBoundingClientRect(), r = stage.getBoundingClientRect();
  const mid = r.left - wr.left + r.width / 2;
  const items = active.filter((n) => !EXT.includes(n)).map((n) => ({ n, p: toPx(PT[n]) }));
  const topL = tbl.style.opacity === "1" ? tbl.offsetHeight + 24 : 8;
  const sides = { L: items.filter((i) => i.p[0] < mid).sort((a, b) => a.p[1] - b.p[1]), R: items.filter((i) => i.p[0] >= mid).sort((a, b) => a.p[1] - b.p[1]) };
  let lines = "";
  for (const side of ["L", "R"]) {
    let y = -1e9;
    for (const it of sides[side]) {
      const el = tagsEl.querySelector('[data-tag="' + it.n + '"]');
      const h = 34;
      y = Math.max(it.p[1] - h / 2, y + h + 10, side === "L" ? topL : 8);
      y = Math.min(y, wr.height - h - 8);
      el.style.top = y + "px";
      el.classList.toggle("left", side === "L");
      const ex = side === "L" ? el.offsetWidth + 8 : wr.width - el.offsetWidth - 8;
      el.style.left = side === "L" ? "8px" : (wr.width - el.offsetWidth - 8) + "px";
      const c = COLOR[NAME[it.n][1]];
      lines += '<line x1="' + ex + '" y1="' + (y + h / 2) + '" x2="' + it.p[0] + '" y2="' + it.p[1] + '" stroke="' + c + '"/><circle cx="' + it.p[0] + '" cy="' + it.p[1] + '" r="5" fill="' + c + '" stroke="#fff" stroke-width="2"/>';
    }
  }
  ovl.setAttribute("viewBox", "0 0 " + wr.width + " " + wr.height);
  ovl.innerHTML = lines;
}
function begin() {
  const f = FLOWS[flow], s = view(f.steps[step]), color = KC[s.kind];
  svg.classList.toggle("demo", mode === "demo");
  wrap.classList.toggle("demo", mode === "demo");
  modeBs.forEach((b) => b.setAttribute("aria-pressed", String(b.dataset.mode === mode)));
  stateUpTo(step);
  const nodes = s.path.length ? s.path.filter((n, i, a) => a.indexOf(n) === i) : s.at ? [s.at] : [];
  active = [...new Set([...(s.path.length ? [s.path[0], s.path[s.path.length - 1]] : []), ...(s.at ? [s.at] : []), ...(s.focus || [])])];
  if (s.path.includes("ant")) active.push("ant");
  const lit = new Set([...nodes, ...active]);
  devs.forEach((g) => g.classList.toggle("act", lit.has(g.dataset.dev)));
  svg.classList.toggle("focus", step > 0);
  tagsEl.innerHTML = active.filter((n) => !EXT.includes(n)).map((n) => '<div class="sys-tag" data-tag="' + n + '" style="--c:' + COLOR[NAME[n][1]] + '">' + NAME[n][0] + "</div>").join("");
  vbFrom = vb.slice(); vbTo = step === 0 ? [0, 0, W, H] : boxFor([...lit].filter((n) => PT[n] && n !== "sky" || s.path.includes("sky"))); vbT = 0;
  const pts = s.path.length > 1 ? arcPoints(s.path.map((n) => PT[n])) : [];
  let total = 0; const cum = [0];
  for (let i = 1; i < pts.length; i++) { total += Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]); cum.push(total); }
  seg = { s, pts, cum, total, t: 0, dur: pts.length ? Math.max(1.6, total / 190) : 0.01, delay: 0.75 };
  svg.style.setProperty("--k", color);
  trail.setAttribute("d", pts.length ? "M" + pts.map((p) => p[0].toFixed(1) + "," + p[1].toFixed(1)).join("L") : "");
  trail.style.opacity = 0; packet.style.opacity = 0;
  note.style.setProperty("--c", color);
  note.innerHTML = s.data ? '<span class="lbl">' + (s.path.length ? NAME[s.path[0]][0] + " → " + NAME[s.path[s.path.length - 1]][0] : NAME[s.at][0] + " 안에서") + '</span><span class="txt">' + s.data + "</span>" : "";
  note.style.opacity = s.data ? 1 : 0;
  if (s.table) {
    const hi = new Set((s.table.hi || []).map((a) => a.join(",")));
    tbl.innerHTML = '<div class="t">' + (mode === "demo" ? "인터넷 데이터베이스" : "기내 서버") + ' · ' + s.table.title + '</div><table><tr>' + s.table.cols.map((c) => '<th>' + c + '</th>').join('') + '</tr>' + s.table.rows.map((r, i) => '<tr>' + r.map((v, j) => '<td' + (hi.has(i + ',' + j) ? ' class="hi"' : '') + '>' + (v || '<span class="empty">—</span>') + '</td>').join('') + '</tr>').join('') + '</table>';
  }
  tbl.style.opacity = s.table ? "1" : "0";
  const hasShot = s.shot && SHOTS[s.shot[0]];
  shotEl.classList.toggle("wide", !!(s.shot && s.shot[0].startsWith("qr")));
  const first = s.before && SHOTS[s.before[0]] ? s.before : s.shot;
  shotEl.querySelector(".k").textContent = s.before ? "실제 화면 · 전" : "실제 화면";
  shotEl.classList.toggle("swap", !!s.before);
  if (hasShot) { shotEl.querySelector("img").src = SHOTS[first[0]]; shotEl.querySelector("figcaption").textContent = first[1]; }
  shotEl.classList.toggle("off", !hasShot); shotEl.classList.remove("big");
  head.innerHTML = (step === 0 ? f.name : '<b style="color:' + color + '">' + step + " / " + (f.steps.length - 1) + "</b>  " + f.name) + '<span class="sys-mode">' + (mode === "demo" ? "실제 시연 구성" : "기내에 설치한다면") + '</span>';
  say.textContent = s.say;
  readout.textContent = s.data ? "옮기는 것: " + s.data : "";
  tabs.forEach((b, i) => b.setAttribute("aria-pressed", String(i === flow)));
  prevB.disabled = step === 0; nextB.textContent = step === f.steps.length - 1 ? "처음으로 ↺" : "다음 ▶";
  if (still.matches) { vb = vbTo.slice(); applyVb(); finish(); return; }
  run();
}
function applyVb() { svg.setAttribute("viewBox", vb.map((v) => v.toFixed(1)).join(" ")); layoutTags(); }
function place(d) {
  const { pts, cum } = seg; let i = 1;
  while (i < cum.length - 1 && cum[i] < d) i++;
  const a = pts[i - 1], b = pts[i], u = (d - cum[i - 1]) / ((cum[i] - cum[i - 1]) || 1);
  packet.setAttribute("transform", "translate(" + (a[0] + (b[0] - a[0]) * u).toFixed(2) + "," + (a[1] + (b[1] - a[1]) * u).toFixed(2) + ")");
}
function finish() {
  if (seg.pts.length) { place(seg.total); trail.style.opacity = 0.9; }
  setFx(seg.s.fx); if (seg.s.shake) shake(seg.s.shake);
  if (seg.s.before && SHOTS[seg.s.shot[0]]) { const im = shotEl.querySelector("img"), tok = seg; im.style.opacity = 0; setTimeout(() => { if (seg !== tok) { im.style.opacity = 1; return; } im.src = SHOTS[seg.s.shot[0]]; shotEl.querySelector("figcaption").textContent = seg.s.shot[1]; shotEl.querySelector(".k").textContent = "실제 화면 · 후"; im.style.opacity = 1; }, 250); }
  seg.done = true; wait = 0;
}
function tick(now) {
  const dt = last ? Math.min((now - last) / 1000, 1 / 20) : 1 / 60; last = now; frame = 0;
  if (vbT < 1) { vbT = Math.min(1, vbT + dt / 0.8); const e = 1 - Math.pow(1 - vbT, 3); vb = vbFrom.map((v, i) => v + (vbTo[i] - v) * e); applyVb(); }
  if (seg && !seg.done) {
    seg.t += dt;
    const t = seg.t - seg.delay;
    if (t > 0 && seg.pts.length) {
      trail.style.opacity = 0.9; packet.style.opacity = 1;
      if (t < seg.dur) { const u = t / seg.dur, e = u < 0.5 ? 2 * u * u : 1 - Math.pow(-2 * u + 2, 2) / 2; place(e * seg.total); }
      else finish();
    } else if (t > 0) finish();
  } else if (auto && seg && seg.done) { wait += dt; if (wait > 4.5) { next(); return; } }
  if (vbT < 1 || (seg && !seg.done) || auto) frame = requestAnimationFrame(tick);
}
function run() { if (!frame) { last = 0; frame = requestAnimationFrame(tick); } }
function next() { const n = FLOWS[flow].steps.length; step = (step + 1) % n; if (step === 0 && auto) flow = (flow + 1) % FLOWS.length; begin(); }
function prev() { if (step > 0) { step--; begin(); } }
nextB.addEventListener("click", () => { if (seg && !seg.done) { vb = vbTo.slice(); vbT = 1; applyVb(); finish(); return; } next(); });
prevB.addEventListener("click", prev);
autoB.addEventListener("click", () => { auto = !auto; autoB.setAttribute("aria-pressed", String(auto)); autoB.textContent = auto ? "자동 재생 ■" : "자동 재생 ▶"; wait = 2; run(); });
tabs.forEach((b, i) => b.addEventListener("click", () => { flow = i; step = 0; begin(); }));
modeBs.forEach((b) => b.addEventListener("click", () => { mode = b.dataset.mode; begin(); }));
document.addEventListener("keydown", (e) => { if (e.target.isContentEditable) return; if (e.key === "ArrowRight" || e.key === " ") { e.preventDefault(); nextB.click(); } if (e.key === "ArrowLeft") prev(); });
addEventListener("resize", layoutTags);
// ── ✏️ 글자 고치기 ───────────────────────────────
const editB = document.querySelector("[data-edit]"), saveB = document.querySelector("[data-save]"), msg = document.querySelector("[data-msg]");
let EDIT = false, dirty = false;
const EDITS = { name: {}, steps: {}, ui: {} };
const uiEls = () => [document.querySelector('[data-corner="title"]'), document.querySelector('[data-corner="hint"]'), document.querySelector(".iso-caption")];
const UIKEY = ["title", "hint", "caption"];
function uiDirty(k, t) { EDITS.ui[k] = t; dirty = true; saveB.disabled = false; msg.textContent = "저장 안 됨"; }
const keyOf = () => flow + "." + step;
function rec(field, val) { (EDITS.steps[keyOf()] = EDITS.steps[keyOf()] || {})[field] = val; dirty = true; saveB.disabled = false; msg.textContent = "저장 안 됨"; }
function markEditable() {
  uiEls().forEach((el, i) => { if (el) el.dataset.uikey = UIKEY[i]; });
  const els = [say, note.querySelector(".txt"), shotEl.querySelector("figcaption"), ...tagsEl.querySelectorAll(".sys-tag"), ...tbl.querySelectorAll("th, td"), ...uiEls()];
  document.querySelectorAll("[data-ui]").forEach((b) => b.classList.toggle("editable", EDIT));
  els.forEach((el) => { if (!el) return; el.contentEditable = EDIT ? "plaintext-only" : "false"; el.classList.toggle("editable", EDIT); });
  tagsEl.style.pointerEvents = EDIT ? "auto" : "none";
}
const _begin = begin;
begin = function () { _begin(); markEditable(); };
document.addEventListener("focusout", (e) => {
  if (!EDIT) return;
  const el = e.target, raw = FLOWS[flow].steps[step], t = el.textContent.trim();
  if (el === say) { const f = mode === "demo" ? "sayDemo" : "say"; if ((mode === "demo" ? (raw.sayDemo || raw.say) : raw.say) !== t) { raw[f] = t; rec(f, t); } }
  else if (el.classList.contains("txt") && raw.data !== t) { raw.data = t; rec("data", t); }
  else if (el.tagName === "FIGCAPTION") { const f = shotEl.querySelector(".k").textContent.endsWith("전") ? "capBefore" : "cap"; const arr = f === "cap" ? raw.shot : raw.before; if (arr && arr[1] !== t) { arr[1] = t; rec(f, t); } }
  else if (el.dataset && el.dataset.uikey) { uiDirty(el.dataset.uikey, t); }
  else if ((el.tagName === "TD" || el.tagName === "TH") && tbl.contains(el) && raw.table) {
    const tb = { cols: [...tbl.querySelectorAll("th")].map((x) => x.textContent.trim()), rows: [...tbl.querySelectorAll("tr")].slice(1).map((tr) => [...tr.querySelectorAll("td")].map((x) => (x.textContent.trim() === "—" ? "" : x.textContent.trim()))) };
    raw.table = { ...raw.table, ...tb }; rec("table", tb);
  }
  else if (el.classList.contains("sys-tag")) { const n = el.dataset.tag; if (NAME[n][0] !== t) { NAME[n][0] = t; EDITS.name[n] = t; dirty = true; saveB.disabled = false; msg.textContent = "저장 안 됨"; } }
});
document.addEventListener("keydown", (e) => { if (EDIT && e.target.isContentEditable && e.key === "Enter") { e.preventDefault(); e.target.blur(); } }, true);
document.addEventListener("click", (e) => {
  const b = EDIT && e.target.closest && e.target.closest("[data-ui]");
  if (!b) return;
  e.stopPropagation(); e.preventDefault();
  const t = prompt("버튼 이름", b.textContent.trim());
  if (t == null || !t.trim() || t.trim() === b.textContent.trim()) return;
  b.textContent = t.trim(); uiDirty(b.dataset.ui, t.trim());
  if (b.dataset.ui === "flow0" || b.dataset.ui === "flow1") { FLOWS[Number(b.dataset.ui.slice(-1))].name = t.trim(); }
}, true);
editB.addEventListener("click", () => { EDIT = !EDIT; editB.setAttribute("aria-pressed", String(EDIT)); document.body.classList.toggle("sys-editing", EDIT); saveB.hidden = !EDIT; msg.hidden = !EDIT; markEditable(); if (EDIT) msg.textContent = "점선 글자를 눌러 고치고 [저장] · 버튼 이름은 버튼을 누르면 바꿔요"; });
saveB.addEventListener("click", async () => {
  if (document.activeElement && document.activeElement.isContentEditable) document.activeElement.blur();
  saveB.disabled = true; msg.textContent = "저장하는 중…";
  try {
    const r = await fetch("/save", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(EDITS) });
    if (!r.ok) throw new Error(r.status);
    msg.textContent = "저장했어요 · 두 판 모두 다시 만들었어요"; dirty = false; EDITS.name = {}; EDITS.steps = {}; EDITS.ui = {};
  } catch (err) {
    // 저장 서버 없이 파일로 연 경우: texts-edit.json으로 내려받기
    const a = document.createElement("a"); a.href = URL.createObjectURL(new Blob([JSON.stringify(EDITS, null, 2)], { type: "application/json" })); a.download = "texts-edit.json"; a.click();
    msg.textContent = "저장 서버가 없어서 파일로 내려받았어요"; saveB.disabled = false;
  }
});
addEventListener("beforeunload", (e) => { if (dirty) { e.preventDefault(); e.returnValue = ""; } });
shotEl.addEventListener("click", (e) => { if (EDIT) return; shotEl.classList.toggle("big"); });
shotEl.addEventListener("keydown", (e) => { if (e.key === "Enter") shotEl.classList.toggle("big"); });
begin();
`;

const FONT = 'system-ui,-apple-system,"Apple SD Gothic Neo","Noto Sans KR",sans-serif';
const extraCss = `
.sys-wrap{position:relative}
.sys-wrap .iso-stage{overflow:hidden;border-radius:10px}.sys-wrap .iso-stage svg{display:block;overflow:hidden}
.sys-ovl{position:absolute;inset:0;width:100%;height:100%;pointer-events:none}
.sys-ovl line{stroke-width:2;opacity:.85}
.sys-tags{position:absolute;inset:0;pointer-events:none}
.sys-tag{position:absolute;padding:6px 14px;border-radius:999px;background:var(--c);color:#fff;font:700 15px ${FONT};white-space:nowrap;box-shadow:0 2px 6px rgba(0,0,0,.18);transition:top .5s ease,left .5s ease}
[data-note]{position:absolute;right:10px;top:8px;max-width:58%;display:flex;flex-direction:column;gap:2px;padding:10px 16px;border-radius:12px;border:2px solid var(--c);background:var(--anatomy-card);font:${FONT};transition:opacity .3s}
[data-note] .lbl{font:600 13px ${FONT};color:var(--c)}
[data-note] .txt{font:800 19px ${FONT};color:var(--anatomy-hi)}
.sys-row{display:flex;gap:16px;align-items:flex-start}
.sys-txt{flex:1;min-width:0}
.sys-main{display:grid;grid-template-columns:minmax(0,1fr) 230px;gap:14px;align-items:start}
@media (max-width:760px){.sys-main{grid-template-columns:1fr}}
[data-shot]{position:relative;margin:4px 0 0;text-align:center;cursor:zoom-in;transition:opacity .3s}
[data-shot].off{opacity:0;pointer-events:none}
[data-shot] img{transition:opacity .25s}
[data-shot].swap .k{background:#27AE60}
[data-shot].wide img{object-fit:contain;background:#fff}
[data-shot] img{width:100%;height:auto;display:block;border-radius:10px;border:2px solid var(--anatomy-lo);background:#fff}
[data-shot] figcaption{font:600 11.5px/1.35 ${FONT};color:var(--anatomy-mid);margin-top:4px}
[data-shot] .k{position:absolute;left:50%;transform:translateX(-50%);top:-10px;padding:2px 8px;border-radius:999px;background:#111;color:#fff;font:700 11px ${FONT}}
[data-shot].big{position:fixed;right:24px;top:24px;width:min(360px,40vw);z-index:9;cursor:zoom-out;background:var(--anatomy-card);padding:10px;border-radius:14px;box-shadow:0 10px 40px rgba(0,0,0,.35)}
[data-shot].big img{height:auto;max-height:80vh;object-fit:contain}
[data-table]{position:absolute;left:10px;top:8px;padding:10px 12px;border-radius:12px;border:2px solid ${COLOR.srv};background:var(--anatomy-card);transition:opacity .3s;pointer-events:none}
[data-table] .t{font:700 13px ${FONT};color:${COLOR.srv};margin-bottom:6px}
[data-table] table{border-collapse:collapse;font:600 14px ${FONT};color:var(--anatomy-hi)}
[data-table] th{font:600 12px ${FONT};color:var(--anatomy-mid);text-align:left;padding:4px 10px;border-bottom:1.5px solid var(--anatomy-lo)}
[data-table] td{padding:6px 10px;white-space:nowrap}
[data-table] td.hi{background:${COLOR.srv};color:#fff;border-radius:6px;animation:sysflash 1.2s ease 2}
[data-table] .empty{opacity:.35}
@keyframes sysflash{50%{filter:brightness(1.35)}}
.sys-trail{fill:none;stroke:var(--k,#fff);stroke-width:3.2;stroke-linecap:round;stroke-linejoin:round;stroke-dasharray:1 7;opacity:0;transition:opacity .3s}
.sys-dot{fill:var(--k,#fff);stroke:#fff;stroke-width:1.6}
.sys-halo{fill:var(--k,#fff);opacity:.3!important}
[data-fx]{transition:opacity .45s ease}
svg.focus path,svg.focus circle,svg.focus text{opacity:.2;transition:opacity .4s}
svg.focus .act path,svg.focus .act circle,svg.focus .act text{opacity:1}
svg.focus [data-part] path,svg.focus [data-part] .sys-dot{opacity:1}
svg.focus [data-part="radio"] path{opacity:.15}
.sys-ext{opacity:0;transition:opacity .5s;pointer-events:none}
svg.demo .sys-ext{opacity:1}
svg.demo [data-part="radio"]{display:none}
svg.focus .sys-ext [data-ext] path,svg.focus .sys-ext [data-ext] circle,svg.focus .sys-ext [data-ext] ellipse,svg.focus .sys-ext [data-ext] rect,svg.focus .sys-ext [data-ext] text{opacity:.3}
svg.focus .sys-ext .act path,svg.focus .sys-ext .act circle,svg.focus .sys-ext .act ellipse,svg.focus .sys-ext .act rect,svg.focus .sys-ext .act text{opacity:1}
svg.demo [data-dev="srv"] path,svg.demo [data-dev="jet"] path,svg.demo [data-dev="rt"] path,svg.demo [data-dev="ant"] path,svg.demo [data-dev="srv"] circle,svg.demo [data-dev="jet"] circle,svg.demo [data-dev="rt"] circle,svg.demo [data-dev="ant"] circle{opacity:.1!important}
.sys-ext-n{font:800 14px ${FONT};text-anchor:middle}
.sys-ext-s2{font:600 12px ${FONT};text-anchor:middle}
.sys-wrap.demo [data-note]{top:auto;bottom:10px;left:10px;right:auto}
.sys-ext-t{font:800 16px ${FONT};text-anchor:middle}
.sys-ext-s{font:800 11px ${FONT};text-anchor:middle}
.sys-editing .editable{outline:2px dashed #F2994A;outline-offset:3px;border-radius:6px;cursor:text;background:rgba(242,153,74,.07)}
.sys-tag.editable{pointer-events:auto}
[data-table].editable,[data-table] .editable{pointer-events:auto}
.sys-editing [data-table]{pointer-events:auto}
.sys-ctl button.editable{outline:2px dashed #F2994A;outline-offset:2px}
.sys-ctl button[data-edit][aria-pressed="true"]{border-color:#F2994A;background:#F2994A;color:#fff}
.sys-ctl button[data-save]{border-color:#F2994A;color:#F2994A}
[data-msg]{align-self:center;font:600 13px ${FONT};color:#F2994A}
.sys-sep{width:1px;background:var(--anatomy-lo);margin:0 6px}
.sys-ctl button.m[aria-pressed="true"]{border-color:${COLOR.ai};background:${COLOR.ai};color:#fff}
.sys-mode{margin-left:12px;padding:3px 10px;border-radius:999px;font:700 13px ${FONT};vertical-align:3px;background:var(--anatomy-lo);color:var(--anatomy-card)}
[data-fx="p"] .iso-solid,[data-fx="qr"] .iso-solid{fill:${COLOR.pax}!important}
[data-fx="srv"] .iso-solid,[data-fx="srv"] circle{fill:${COLOR.srv}!important}
[data-fx="jet"] .iso-solid,[data-fx="jet"] circle{fill:${COLOR.ai}!important}
[data-fx="pur"] .iso-solid,[data-fx="yal"] .iso-solid,[data-fx="yar"] .iso-solid{fill:${COLOR.crew}!important}
[data-fx="rt"] circle{fill:${COLOR.net}!important}
[data-fx="ant"] circle,[data-fx="call"] circle{fill:${COLOR.out}!important}
.sys-top{margin:2px 2px 10px;font:500 15px/1.5 ${FONT};color:var(--anatomy-hi)}
.sys-top [data-head]{font:800 20px ${FONT};margin-top:8px}
.sys-top [data-say]{margin-top:6px;min-height:3.2em;font:500 18px/1.55 ${FONT};color:var(--anatomy-hi)}
.sys-ctl{display:flex;flex-wrap:wrap;gap:8px}
.sys-ctl button{font:700 15px ${FONT};color:var(--anatomy-hi);background:transparent;border:1.5px solid var(--anatomy-lo);border-radius:999px;padding:8px 18px;cursor:pointer}
.sys-ctl button[aria-pressed="true"]{border-color:${COLOR.pax};background:${COLOR.pax};color:#fff}
.sys-ctl button[data-next]{border-color:${COLOR.srv};background:${COLOR.srv};color:#fff}
.sys-ctl button:disabled{opacity:.35;cursor:default}
.sys-ctl .gap{flex:1}
[data-readout]{white-space:normal!important;text-align:right}
`;

const plate = k.plateHtml({
  fig: "Fig 1",
  title: UI.title,
  hint: UI.hint,
  readout: "",
  keys: [],
  caption: UI.caption,
  body: `<div class="sys-top"><div class="sys-ctl"><button type="button" data-flow="0" data-ui="flow0" aria-pressed="true">${esc(UI.flow0)}</button><button type="button" data-flow="1" data-ui="flow1" aria-pressed="false">${esc(UI.flow1)}</button><span class="sys-sep"></span><button type="button" data-mode="cabin" data-ui="modeCabin" class="m" aria-pressed="true">${esc(UI.modeCabin)}</button><button type="button" data-mode="demo" data-ui="modeDemo" class="m" aria-pressed="false">${esc(UI.modeDemo)}</button><span class="gap"></span><button type="button" data-prev>◀ 이전</button><button type="button" data-next>다음 ▶</button><button type="button" data-auto aria-pressed="false">자동 재생 ▶</button><button type="button" data-edit aria-pressed="false" title="화면의 글자를 눌러 바로 고쳐요">✏️ 글자 고치기</button><button type="button" data-save hidden disabled>저장</button><span data-msg hidden></span></div>
<div class="sys-row"><div class="sys-txt"><div data-head></div><div data-say></div></div></div></div>
<div class="sys-main"><div class="sys-wrap"><div class="iso-stage" tabindex="0" role="img" aria-label="CABIN CARE 기내 구조와 주문이 오가는 길">${svg}</div><svg class="sys-ovl" aria-hidden="true"></svg><div class="sys-tags" aria-hidden="true"></div><div data-note style="opacity:0"></div><div data-table style="opacity:0"></div></div><figure data-shot class="off" tabindex="0" title="누르면 크게"><img alt="실제 앱 화면" src=""><figcaption></figcaption><span class="k">실제 화면</span></figure></div></div>`,
});

const out = theme === "light" ? "system-light.html" : "system.html";
const html = k.pageHtml({ title: "CABIN CARE 시스템 그림", theme, body: plate, script: kitScript() + live, width: 1100 }).replace("</style>", extraCss + "</style>");
writeFileSync(join(HERE, out), html);
console.log("wrote", out, items.length, "items");
