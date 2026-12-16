#!/usr/bin/env node
/*
 * build-world-map.mjs — Saltpine Cove cartographic poster generator.
 *
 * Reads docs/world-map-data.js (window.WORLD_MAP_DATA), maps Roblox stud
 * XZ coordinates to SVG pixels, and writes a standalone static poster to
 * docs/world-map.svg. No npm dependencies (Node built-ins only).
 *
 * Regenerate with:  node scripts/build-world-map.mjs
 *
 * Feature geometry is never hardcoded here: every coordinate comes from the
 * data file. This script only defines layout, palette rules per
 * layer/kind/status, and small pixel label-placement offsets (by feature
 * id) so dense clusters (farm, market stalls, pier) stay readable.
 */
import fs from "node:fs";
import path from "node:path";
import vm from "node:vm";
import { fileURLToPath } from "node:url";

/* ------------------------------------------------------------------ *
 * Layout constants (poster canvas, SVG px). 1800x1200 landscape.
 * ------------------------------------------------------------------ */
const W = 1800, H = 1200;
const PLATE = { x: 36, y: 72, w: 1288, h: 1072, r: 20 };
const PLOT = { x: 196, y: 118, size: 976 }; // square, uniform scale
PLOT.x1 = PLOT.x + PLOT.size;
PLOT.y1 = PLOT.y + PLOT.size;
const SIDEBAR = { x: 1352, y: 72, w: 412, h: 1072 };

const INK = "#263a32";
const PAPER = "#f7f1e3";
const SANS = "'Segoe UI',Verdana,Geneva,system-ui,sans-serif";
const DISP = "Georgia,'Times New Roman',serif";
const MONO = "Consolas,'Lucida Console',monospace";

/* ------------------------------------------------------------------ *
 * Small helpers
 * ------------------------------------------------------------------ */
const fmt = (n) => String(Math.round(n * 100) / 100);
const esc = (s) =>
  String(s ?? "")
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/'/g, "&apos;");
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const lerp = (a, b, t) => a + (b - a) * t;

function hexRgb(hex) {
  const m = /^#?([0-9a-f]{6})$/i.exec(hex || "");
  if (!m) return [140, 140, 140];
  const n = parseInt(m[1], 16);
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255];
}
function lerpColor(a, b, t) {
  const ca = hexRgb(a), cb = hexRgb(b);
  return (
    "#" +
    ca
      .map((v, i) => Math.round(lerp(v, cb[i], clamp(t, 0, 1))).toString(16).padStart(2, "0"))
      .join("")
  );
}
function mulberry32(seed) {
  let a = seed >>> 0;
  return function () {
    a |= 0; a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
function hashStr(s) {
  let h = 2166136261;
  for (let i = 0; i < s.length; i++) h = Math.imul(h ^ s.charCodeAt(i), 16777619);
  return h >>> 0;
}

/* Approximate proportional text width (px). Uppercase + letter-spacing
 * measured wider; good enough for fit/ellipsize/wrap decisions. */
function estWidth(str, fs, ls = 0) {
  let w = 0;
  for (const ch of String(str)) {
    let f;
    if (/[A-Z]/.test(ch)) f = 0.64;
    else if (/[0-9]/.test(ch)) f = 0.56;
    else if (ch === " ") f = 0.33;
    else if ("ilj.,:;!'|()[]".includes(ch)) f = 0.3;
    else if ("MW@".includes(ch)) f = 0.9;
    else if (ch === "…") f = 0.9;
    else if (ch === "-") f = 0.38;
    else if (/[a-z]/.test(ch)) f = 0.52;
    else f = 0.55;
    w += fs * f + ls;
  }
  return w;
}
function fitText(str, maxW, fs, ls = 0) {
  const s = String(str ?? "");
  if (maxW <= 0 || estWidth(s, fs, ls) <= maxW) return s;
  let t = s;
  while (t.length > 1 && estWidth(t + "…", fs, ls) > maxW) t = t.slice(0, -1);
  return t.trimEnd() + "…";
}
function wrapText(str, maxW, fs, ls = 0, maxLines = 3) {
  const words = String(str ?? "").split(/\s+/).filter(Boolean);
  const lines = [];
  let cur = "";
  for (const word of words) {
    const trial = cur ? cur + " " + word : word;
    if (cur && estWidth(trial, fs, ls) > maxW) {
      lines.push(cur);
      cur = word;
      if (lines.length >= maxLines) break;
    } else {
      cur = trial;
    }
  }
  if (lines.length >= maxLines) {
    const rest = lines.slice(maxLines - 1).join(" ") + (cur && lines.length ? " " + cur : "");
    /* Re-join remainder from the word stream offset for the last line. */
    const consumed = lines.slice(0, maxLines - 1).join(" ").split(/\s+/).filter(Boolean).length;
    lines[maxLines - 1] = fitText(words.slice(consumed).join(" "), maxW, fs, ls);
    return lines.slice(0, maxLines);
  }
  if (cur) lines.push(cur);
  return lines;
}

/* ------------------------------------------------------------------ *
 * Load + validate data
 * ------------------------------------------------------------------ */
const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const DATA_PATH = path.join(ROOT, "docs", "world-map-data.js");
const OUT_PATH = path.join(ROOT, "docs", "world-map.svg");

function loadData() {
  let src;
  try {
    src = fs.readFileSync(DATA_PATH, "utf8");
  } catch (e) {
    throw new Error(`Cannot read ${DATA_PATH}: ${e.message}`);
  }
  const ctx = { window: {} };
  try {
    vm.runInNewContext(src, ctx, { filename: "world-map-data.js" });
  } catch (e) {
    throw new Error(`Failed to evaluate world-map-data.js: ${e.message}`);
  }
  const data = ctx.window && ctx.window.WORLD_MAP_DATA;
  validate(data);
  return data;
}

function fail(msg) {
  throw new Error(`world-map-data.js is invalid: ${msg}`);
}
function validate(data) {
  if (!data || typeof data !== "object") fail("window.WORLD_MAP_DATA missing");
  if (!data.meta || typeof data.meta !== "object") fail("meta missing");
  const b = data.meta.bounds;
  if (!b || ![b.minX, b.maxX, b.minZ, b.maxZ].every((v) => Number.isFinite(v)) || b.maxX <= b.minX || b.maxZ <= b.minZ)
    fail("meta.bounds must have finite min<max on X/Z");
  for (const key of ["areas", "peaks", "paths", "markers", "layers"]) {
    if (!Array.isArray(data[key])) fail(`${key} must be an array`);
  }
  if (!data.build || !Array.isArray(data.build.phases)) fail("build.phases must be an array");
  data.areas.forEach((a, i) => {
    if (!a || !a.id) fail(`areas[${i}] missing id`);
    if (a.shape === "rect") {
      const r = a.rect;
      if (!r || ![r.minX, r.maxX, r.minZ, r.maxZ].every(Number.isFinite)) fail(`areas[${i}] (${a.id}) bad rect`);
    } else if (a.shape === "polygon") {
      if (!Array.isArray(a.points) || a.points.length < 3 || a.points.some((p) => !Array.isArray(p) || p.length < 2 || !p.slice(0, 2).every(Number.isFinite)))
        fail(`areas[${i}] (${a.id}) bad polygon points`);
    } else if (a.shape === "circle") {
      const c = a.circle;
      if (!c || ![c.cx, c.cz, c.r].every(Number.isFinite) || c.r <= 0) fail(`areas[${i}] (${a.id}) bad circle`);
    } else {
      fail(`areas[${i}] (${a.id}) unknown shape "${a.shape}"`);
    }
  });
  data.peaks.forEach((p, i) => {
    if (![p.x, p.z, p.width, p.depth].every(Number.isFinite) || p.width <= 0 || p.depth <= 0)
      fail(`peaks[${i}] (${p.id || "?"}) needs finite x/z and positive width/depth`);
  });
  data.paths.forEach((p, i) => {
    if (!Array.isArray(p.points) || p.points.length < 2 || p.points.some((pt) => !Array.isArray(pt) || pt.length < 2 || !pt.slice(0, 2).every(Number.isFinite)))
      fail(`paths[${i}] (${p.id || "?"}) needs >=2 finite [x,z] points`);
  });
  data.markers.forEach((m, i) => {
    if (!Number.isFinite(m.x) || !Number.isFinite(m.z)) fail(`markers[${i}] (${m.id || "?"}) needs finite x/z`);
    if (!m.layer || !m.kind) fail(`markers[${i}] (${m.id || "?"}) needs layer and kind`);
  });
}

/* ------------------------------------------------------------------ *
 * Geometry derived from data
 * ------------------------------------------------------------------ */
const data = loadData();
const BOUNDS = data.meta.bounds;
const SX = PLOT.size / (BOUNDS.maxX - BOUNDS.minX);
const SY = PLOT.size / (BOUNDS.maxZ - BOUNDS.minZ);
const S = (SX + SY) / 2;
const px = (x) => PLOT.x + (x - BOUNDS.minX) * SX;
const pz = (z) => PLOT.y + (z - BOUNDS.minZ) * SY;
const EXTENT = Number.isFinite(data.meta.extent) ? data.meta.extent : 680;
const BASE_HALF = Number.isFinite(data.meta.baseplate) ? data.meta.baseplate / 2 : 700;
const COAST_Z = Number.isFinite(data.meta.coastShoreZ) ? data.meta.coastShoreZ : -95;

const layerById = new Map((data.layers || []).map((l) => [l.id, l]));
const layerDefault = (id) => {
  const l = layerById.get(id);
  return l ? l.default !== false : true;
};
const statusColor = (st, fallback = INK) => {
  const s = data.statusColors && data.statusColors[st];
  return s && s.color ? s.color : fallback;
};

function bboxOf(a) {
  if (a.shape === "rect") return { minX: a.rect.minX, maxX: a.rect.maxX, minZ: a.rect.minZ, maxZ: a.rect.maxZ };
  if (a.shape === "circle") return { minX: a.circle.cx - a.circle.r, maxX: a.circle.cx + a.circle.r, minZ: a.circle.cz - a.circle.r, maxZ: a.circle.cz + a.circle.r };
  let minX = Infinity, maxX = -Infinity, minZ = Infinity, maxZ = -Infinity;
  for (const [x, z] of a.points) {
    minX = Math.min(minX, x); maxX = Math.max(maxX, x);
    minZ = Math.min(minZ, z); maxZ = Math.max(maxZ, z);
  }
  return { minX, maxX, minZ, maxZ };
}
function pointInPolygon(x, z, pts) {
  let inside = false;
  for (let i = 0, j = pts.length - 1; i < pts.length; j = i++) {
    const [xi, zi] = pts[i], [xj, zj] = pts[j];
    const crosses = zi > z !== zj > z && x < ((xj - xi) * (z - zi)) / (zj - zi) + xi;
    if (crosses) inside = !inside;
  }
  return inside;
}
function pointInShape(a, x, z, pad = 0) {
  if (a.shape === "rect")
    return x >= a.rect.minX - pad && x <= a.rect.maxX + pad && z >= a.rect.minZ - pad && z <= a.rect.maxZ + pad;
  if (a.shape === "circle") {
    const dx = x - a.circle.cx, dz = z - a.circle.cz, r = Math.max(0, a.circle.r + pad);
    return dx * dx + dz * dz <= r * r;
  }
  return pointInPolygon(x, z, a.points);
}
function areaCenter(a) {
  if (a.shape === "rect") return { x: (a.rect.minX + a.rect.maxX) / 2, z: (a.rect.minZ + a.rect.maxZ) / 2 };
  if (a.shape === "circle") return { x: a.circle.cx, z: a.circle.cz };
  let sx = 0, sz = 0;
  for (const [x, z] of a.points) { sx += x; sz += z; }
  return { x: sx / a.points.length, z: sz / a.points.length };
}
function segDist(x, z, ax, az, bx, bz) {
  const dx = bx - ax, dz = bz - az;
  const len2 = dx * dx + dz * dz || 1e-9;
  let t = ((x - ax) * dx + (z - az) * dz) / len2;
  t = clamp(t, 0, 1);
  const cx = ax + t * dx, cz = az + t * dz;
  return Math.hypot(x - cx, z - cz);
}
function nearPath(x, z, margin) {
  for (const p of data.paths) {
    for (let i = 0; i + 1 < p.points.length; i++) {
      if (segDist(x, z, p.points[i][0], p.points[i][1], p.points[i + 1][0], p.points[i + 1][1]) < margin) return true;
    }
  }
  return false;
}
function shapeEl(a, attrs) {
  const at = Object.entries(attrs).map(([k, v]) => `${k}="${esc(v)}"`).join(" ");
  if (a.shape === "rect")
    return `<rect x="${fmt(px(a.rect.minX))}" y="${fmt(pz(a.rect.minZ))}" width="${fmt((a.rect.maxX - a.rect.minX) * SX)}" height="${fmt((a.rect.maxZ - a.rect.minZ) * SY)}" rx="3" ${at}/>`;
  if (a.shape === "circle")
    return `<ellipse cx="${fmt(px(a.circle.cx))}" cy="${fmt(pz(a.circle.cz))}" rx="${fmt(a.circle.r * SX)}" ry="${fmt(a.circle.r * SY)}" ${at}/>`;
  const d = a.points.map(([x, z], i) => `${i ? "L" : "M"}${fmt(px(x))},${fmt(pz(z))}`).join(" ") + " Z";
  return `<path d="${d}" ${at}/>`;
}
const pathPoints = (pts) => pts.map(([x, z]) => `${fmt(px(x))},${fmt(pz(z))}`).join(" ");

/* ------------------------------------------------------------------ *
 * Label placement: per-id pixel offsets (poster style only, never world
 * coordinates) + a greedy collision resolver over estimated text boxes.
 * ------------------------------------------------------------------ */
const AREA_FX = {
  "farm": { dy: 80 },
  "zone-coastal": { dx: -60, dy: 2, maxW: 250 },
  "zone-cliffside": { dx: 20, dy: 22, maxW: 210 },
  "shelter-district": { dy: -12, maxW: 300 },
  "mountain-district": { dy: -2, maxW: 300, anchor: "end", dx: -85 },
  "orchard": { dy: 76, anchor: "end", dx: -70 },
  "beach": { anchor: "start", dx: 70, maxW: 300 },
  "pier": { anchor: "start", dx: 38, dy: -4, maxW: 200 },
  "market-plaza": { anchor: "start", dx: 40, dy: 18, maxW: 260 },
  "west-border-ridge": { rotate: true },
  "east-border-ridge": { rotate: true },
  "south-border-ridge": { dy: -4, maxW: 640 },
  "heartwood-forest": { dy: -8, maxW: 330 },
  "westwood-belt": { maxW: 230 },
};
const MARKER_FX = {
  "travel-farm": { dx: 2, dy: 14, anchor: "end", ldx: -16, ldy: 2 },
  "spawn-landing": { dx: -14, dy: -2, anchor: "start", ldx: 34, ldy: -16 },
  "cove-bike": { dx: 20, dy: -26, anchor: "start", ldx: 30, ldy: 30 },
  "travel-homestead": { dx: -22, dy: 34, anchor: "start", ldx: 16, ldy: 8 },
  "travel-market": { dx: -28, dy: -24, anchor: "end", ldx: -40, ldy: -64 },
  "seed-shop": { dx: -4, dy: -6, anchor: "end", ldx: -18, ldy: 30 },
  "selling-stand": { dx: 0, dy: 6, anchor: "middle", ldx: 0, ldy: 26 },
  "carpentry-stand": { dx: 10, dy: -6, anchor: "start", ldx: 18, ldy: -14 },
  "cascade-pond": { dx: -52, dy: -22, anchor: "end", ldx: -18, ldy: -18 },
  "travel-mountain": { dx: 16, dy: 16, anchor: "start", ldx: 18, ldy: 0 },
  "travel-coast": { dx: -52, dy: -14, anchor: "end", ldx: -18, ldy: 0 },
  "travel-ferry": { dx: -26, dy: -22, anchor: "end", ldx: -18, ldy: -10 },
  "traveling-ferryman": { dx: 28, dy: 10, anchor: "start", ldx: 18, ldy: 18 },
  "pier-fishing-spot": { dx: 20, dy: 22 },
  "market-gate-sign": { dx: 24, dy: -4 },
  "farm-sign": { dx: -10, dy: -16 },
  "shelter-gate-sign": { dx: 0, dy: -14 },
  "deed-cliffside": { dx: -24, dy: -14 },
  "deed-coastal": { dx: 30, dy: 18 },
  "sign-mountain-cliff": { dx: 12, dy: -12 },
  "sign-mountain-pass": { dx: -26, dy: 2 },
  "sign-south-crag": { dx: -22, dy: -10 },
  "heartwood-grove": { dx: 0, dy: 0, anchor: "start", ldx: 18, ldy: 8 },
  "travel-forest": { dx: 0, dy: 0, anchor: "start", ldx: 18, ldy: -2 },
};

const labelBoxes = [];
function boxFrom(anchorX, baseY, title, sub, tFs, sFs, ls, haloPad = 3) {
  const tw = estWidth(title, tFs, ls);
  const sw = sub ? estWidth(sub, sFs, ls * 0.6) : 0;
  const w = Math.max(tw, sw) + 6;
  const h = tFs + (sub ? sFs + 5 : 3) + haloPad * 2;
  // anchor passed via closure set by caller through _anchor
  return { x: anchorX, y: baseY - tFs - haloPad, w, h, _tw: tw };
}
function anchoredBox(cx, baseY, anchor, w, h) {
  const x = anchor === "middle" ? cx - w / 2 : anchor === "end" ? cx - w : cx;
  return { x, y: baseY, w, h };
}
function overlaps(a, b, pad = 2) {
  return a.x - pad < b.x + b.w && a.x + a.w + pad > b.x && a.y - pad < b.y + b.h && a.y + a.h + pad > b.y;
}
function resolveLabel(box, tries = [0, -8, 8, -14, 14, -20, 20]) {
  let best = 0, bestCount = Infinity;
  for (const dy of tries) {
    const cand = { ...box, y: box.y + dy };
    const n = labelBoxes.filter((b) => overlaps(cand, b)).length;
    if (n === 0) { labelBoxes.push(cand); return dy; }
    if (n < bestCount) { bestCount = n; best = dy; }
  }
  const chosen = { ...box, y: box.y + best };
  labelBoxes.push(chosen);
  return best;
}
function T(x, y, content, attrs = {}) {
  const at = Object.entries(attrs)
    .filter(([, v]) => v !== undefined && v !== null && v !== "")
    .map(([k, v]) => `${k}="${esc(v)}"`)
    .join(" ");
  return `<text x="${fmt(x)}" y="${fmt(y)}" ${at}>${esc(content)}</text>`;
}

/* ------------------------------------------------------------------ *
 * Forest scatter glyphs (defs) + deterministic seeded placement
 * ------------------------------------------------------------------ */
const TREE_DEFS = `
  <g id="tg-pine"><path d="M0,-10 L3.4,-2.8 L1.5,-2.8 L4.5,3.4 L-4.5,3.4 L-1.5,-2.8 L-3.4,-2.8 Z"/><path d="M-0.85,3.4 h1.7 v3.2 h-1.7 Z" fill="#6b4a33"/></g>
  <g id="tg-round"><path d="M-0.8,0.5 h1.6 v6 h-1.6 Z" fill="#6b4a33"/><circle cx="0" cy="-2.6" r="5.4"/><circle cx="-3" cy="-4.4" r="3" fill="#ffffff" opacity="0.28"/><circle cx="3.2" cy="-1.4" r="2.8" fill="#ffffff" opacity="0.16"/></g>
  <g id="tg-birch"><path d="M-0.75,-1 h1.5 v7.5 h-1.5 Z" fill="#efe9da"/><path d="M-0.75,1.2 h1.5" stroke="#8a8474" stroke-width="0.7"/><path d="M-0.75,3.4 h1.5" stroke="#8a8474" stroke-width="0.7"/><circle cx="0" cy="-3.6" r="4.7"/></g>
  <g id="tg-blossom"><path d="M-0.8,1 h1.6 v5.5 h-1.6 Z" fill="#6b4a33"/><circle cx="-3" cy="-1.4" r="3.5"/><circle cx="3" cy="-2.2" r="3.9"/><circle cx="0" cy="-4.8" r="3.7"/></g>
  <g id="tg-shrub"><path d="M-0.7,2.5 h1.4 v3.5 h-1.4 Z" fill="#6b4a33"/><ellipse cx="0" cy="0.4" rx="5.2" ry="3.7"/><circle cx="2.6" cy="-1.6" r="2.5" fill="#ffffff" opacity="0.2"/></g>
  <g id="tg-dead"><path d="M0,6.5 L0,-1 M0,-0.5 L-3.6,-3.8 M0,-1.6 L3.2,-5 M-3.6,-3.8 L-5,-3.2 M3.2,-5 L3,-7" fill="none" stroke-width="1.5" stroke-linecap="round"/></g>`;
const TREE_SPECIES = [
  { id: "pine", w: 0.34, colors: ["#3f6b4a", "#4f7d5b", "#355f43"] },
  { id: "round", w: 0.3, colors: ["#5d8a5f", "#6b9a5e", "#527a52"] },
  { id: "birch", w: 0.12, colors: ["#b9c99a", "#a9bd8b"] },
  { id: "blossom", w: 0.12, colors: ["#e3a1b4", "#d98aa5", "#edb9c9"] },
  { id: "shrub", w: 0.08, colors: ["#6f9a68", "#87a86b"] },
  { id: "dead", w: 0.04, colors: ["#8a7a63"] },
];
function pickSpecies(rand) {
  let r = rand();
  for (const sp of TREE_SPECIES) {
    if (r < sp.w) return sp;
    r -= sp.w;
  }
  return TREE_SPECIES[1];
}

const forestAreas = data.areas.filter((a) => a.layer === "forest" && a.kind === "forest" && layerDefault(a.layer));
const clearingAreas = data.areas.filter((a) => a.kind === "clearing");
const blockerAreas = data.areas.filter((a) => ["water", "districts", "mountains"].includes(a.layer));

function forestScatter(a) {
  const rand = mulberry32(hashStr(a.id) ^ 0x9e3779b9);
  const bb = bboxOf(a);
  let studArea = (bb.maxX - bb.minX) * (bb.maxZ - bb.minZ);
  if (a.shape === "circle") studArea = Math.PI * a.circle.r * a.circle.r;
  if (a.shape === "polygon") studArea *= 0.8;
  const target = clamp(Math.round(studArea / (21 * 21)), 30, 640);
  const uses = [];
  let attempts = 0;
  while (uses.length < target && attempts < target * 3) {
    attempts++;
    const x = lerp(bb.minX + 6, bb.maxX - 6, rand());
    const z = lerp(bb.minZ + 6, bb.maxZ - 6, rand());
    if (!pointInShape(a, x, z)) continue;
    // keep clearings + later layers (water/districts/mountains) tree-free
    if (clearingAreas.some((c) => c.shape === "circle" && Math.hypot(x - c.circle.cx, z - c.circle.cz) < c.circle.r + 9)) continue;
    if (blockerAreas.some((b) => pointInShape(b, x, z, 6))) continue;
    // keep peak bases clear
    let inPeak = false;
    for (const p of data.peaks) {
      const ex = (x - p.x) / (p.width / 2 + 7), ez = (z - p.z) / (p.depth / 2 + 7);
      if (ex * ex + ez * ez <= 1) { inPeak = true; break; }
    }
    if (inPeak) continue;
    if (nearPath(x, z, 7)) continue;
    const sp = pickSpecies(rand);
    const col = sp.colors[Math.floor(rand() * sp.colors.length)];
    const s = 0.62 + rand() * 0.78;
    const op = 0.82 + rand() * 0.17;
    uses.push(
      `<use href="#tg-${sp.id}" transform="translate(${fmt(px(x))} ${fmt(pz(z))}) scale(${fmt(s)})" fill="${col}" opacity="${fmt(op)}"/>`
    );
  }
  return `<g clip-path="url(#fc-live-${a.id})">${uses.join("")}</g>`;
}

/* ------------------------------------------------------------------ *
 * Ocean barriers: derive the pier gap from the shore segments.
 * ------------------------------------------------------------------ */
const barriers = Array.isArray(data.oceanBarriers) ? data.oceanBarriers : [];
const shoreSegs = barriers
  .filter((b) => Array.isArray(b.points) && b.points.length >= 2 && b.points.every((p) => Math.abs(p[1] - b.points[0][1]) < 0.01))
  .sort((a, b) => a.points[0][0] - b.points[0][0]);
let pierGap = null;
if (shoreSegs.length >= 2) {
  const west = shoreSegs[0], east = shoreSegs[shoreSegs.length - 1];
  const wx = Math.max(...west.points.map((p) => p[0]));
  const ex = Math.min(...east.points.map((p) => p[0]));
  if (ex > wx) pierGap = { minX: wx, maxX: ex, z: west.points[0][1], west, east };
}

/* ------------------------------------------------------------------ *
 * Build SVG sections
 * ------------------------------------------------------------------ */
const liveAreas = data.areas.filter((a) => layerDefault(a.layer));

// ---- defs (static + dynamic forest clips) ----
const forestClips = forestAreas
  .map((a) => `<clipPath id="fc-live-${a.id}">${shapeEl(a, {})}</clipPath>`)
  .join("");
const DEFS = `
<defs>
  <linearGradient id="oceanGrad" gradientUnits="userSpaceOnUse" x1="0" y1="${PLOT.y}" x2="0" y2="${fmt(pz(COAST_Z))}">
    <stop offset="0" stop-color="#3f8296"/><stop offset="0.42" stop-color="#6fb0bf"/>
    <stop offset="0.78" stop-color="#8fc3c9"/><stop offset="1" stop-color="#b9ddd6"/>
  </linearGradient>
  <linearGradient id="landGrad" gradientUnits="userSpaceOnUse" x1="0" y1="${fmt(pz(COAST_Z))}" x2="0" y2="${PLOT.y1}">
    <stop offset="0" stop-color="#d6dfbd"/><stop offset="0.55" stop-color="#c3d4a6"/><stop offset="1" stop-color="#b0c294"/>
  </linearGradient>
  <linearGradient id="paperGrad" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="#fbf5e8"/><stop offset="1" stop-color="#f3ead4"/>
  </linearGradient>
  <pattern id="ridgeHatch" width="15" height="15" patternUnits="userSpaceOnUse" patternTransform="rotate(45)">
    <rect width="15" height="15" fill="none"/>
    <line x1="0" y1="0" x2="0" y2="15" stroke="${INK}" stroke-width="1.5" stroke-opacity="0.28"/>
  </pattern>
  <pattern id="sandDots" width="17" height="17" patternUnits="userSpaceOnUse">
    <circle cx="3" cy="4" r="1.25" fill="#c8a56c" opacity="0.4"/>
    <circle cx="11" cy="12" r="1" fill="#d9bc85" opacity="0.45"/>
  </pattern>
  <filter id="soft6" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="6"/></filter>
  <clipPath id="plotClip"><rect x="${PLOT.x}" y="${PLOT.y}" width="${PLOT.size}" height="${PLOT.size}"/></clipPath>
  ${TREE_DEFS}
  ${forestClips}
</defs>`;

// ---- ocean waves (drawn before land so land covers the south) ----
function waveRows() {
  let out = "";
  let row = 0;
  for (let z = BOUNDS.minZ + 18; z < COAST_Z - 70; z += 38, row++) {
    let d = "";
    for (let x = BOUNDS.minX; x <= BOUNDS.maxX + 1; x += 34) {
      const zz = z + Math.sin((x / 190) + row * 1.7) * 3.2;
      d += `${d ? "L" : "M"}${fmt(px(x))},${fmt(pz(zz))} `;
    }
    out += `<path d="${d}" fill="none" stroke="#ffffff" stroke-width="1.5" opacity="${row % 2 ? 0.09 : 0.17}"/>`;
  }
  // three stronger swell contours following the coast
  for (const off of [52, 98, 152]) {
    let d = "";
    for (let x = BOUNDS.minX; x <= BOUNDS.maxX + 1; x += 30) {
      const zz = COAST_Z - off + Math.sin(x / 230 + off) * 5;
      d += `${d ? "L" : "M"}${fmt(px(x))},${fmt(pz(zz))} `;
    }
    out += `<path d="${d}" fill="none" stroke="#eaf6f3" stroke-width="2" opacity="0.28"/>`;
  }
  return out;
}

// ---- generic inner decoration for a few district kinds (derived from
//      each area's own bounds, never fixed world coordinates) ----
function areaDetail(a) {
  const bb = bboxOf(a);
  const X = (fx) => px(lerp(bb.minX, bb.maxX, fx));
  const Y = (fz) => pz(lerp(bb.minZ, bb.maxZ, fz));
  let s = "";
  if (a.kind === "orchard") {
    for (let r = 0; r < 3; r++)
      for (let c = 0; c < 4; c++) {
        const cx = X(0.14 + c * 0.24), cy = Y(0.18 + r * 0.32);
        s += `<circle cx="${fmt(cx)}" cy="${fmt(cy)}" r="4.4" fill="#7fa05c" stroke="#5d7d45" stroke-width="1"/><circle cx="${fmt(cx)}" cy="${fmt(cy)}" r="1.3" fill="#e8a7b8"/>`;
      }
  } else if (a.kind === "lot") {
    const w = (bb.maxX - bb.minX) * SX, h = (bb.maxZ - bb.minZ) * SY;
    s += `<rect x="${fmt(px(bb.minX) + w * 0.24)}" y="${fmt(pz(bb.minZ) + h * 0.24)}" width="${fmt(w * 0.52)}" height="${fmt(h * 0.52)}" fill="#efe6cd" stroke="#b8a888" stroke-width="1" stroke-dasharray="3 3" opacity="0.85"/>`;
  } else if (a.kind === "farm" || a.kind === "district") {
    s += `<rect x="${fmt(X(0.36))}" y="${fmt(Y(0.36))}" width="${fmt((bb.maxX - bb.minX) * SX * 0.28)}" height="${fmt((bb.maxZ - bb.minZ) * SY * 0.28)}" fill="none" stroke="${a.stroke || INK}" stroke-width="1" opacity="0.35"/>`;
  } else if (a.kind === "plaza") {
    for (let fx = 0.125; fx < 1; fx += 0.125)
      s += `<line x1="${fmt(X(fx))}" y1="${fmt(Y(0))}" x2="${fmt(X(fx))}" y2="${fmt(Y(1))}" stroke="#c8a56c" stroke-width="1" opacity="0.45"/>`;
    for (let fz = 0.2; fz < 1; fz += 0.2)
      s += `<line x1="${fmt(X(0))}" y1="${fmt(Y(fz))}" x2="${fmt(X(1))}" y2="${fmt(Y(fz))}" stroke="#c8a56c" stroke-width="1" opacity="0.45"/>`;
  } else if (a.kind === "pier") {
    for (let z = bb.minZ + 5; z < bb.maxZ; z += 6)
      s += `<line x1="${fmt(px(bb.minX))}" y1="${fmt(pz(z))}" x2="${fmt(px(bb.maxX))}" y2="${fmt(pz(z))}" stroke="#76533a" stroke-width="0.8" opacity="0.55"/>`;
  } else if (a.kind === "beach") {
    const wz = bb.minZ + 4.5;
    s += `<line x1="${fmt(px(bb.minX))}" y1="${fmt(pz(wz))}" x2="${fmt(px(bb.maxX))}" y2="${fmt(pz(wz))}" stroke="#ffffff" stroke-width="2" opacity="0.65"/>`;
    s += `<line x1="${fmt(px(bb.minX))}" y1="${fmt(pz(bb.minZ + 1.5))}" x2="${fmt(px(bb.maxX))}" y2="${fmt(pz(bb.minZ + 1.5))}" stroke="#c8a56c" stroke-width="1.6" opacity="0.7"/>`;
  }
  return s;
}

function drawAreaShape(a) {
  const fill = a.fill || "#d8e2c0";
  const stroke = a.stroke && a.stroke !== "none" ? a.stroke : "none";
  let s = shapeEl(a, {
    fill,
    stroke,
    "stroke-width": a.kind === "ridge" ? 1.6 : 1.3,
    opacity: a.status === "planned" ? 0.75 : 1,
  });
  if (a.kind === "beach") s += shapeEl(a, { fill: "url(#sandDots)", stroke: "none" });
  if (a.kind === "ridge") {
    s += shapeEl(a, { fill: "url(#ridgeHatch)", stroke: "none" });
    if (a.status === "wip") {
      const bb = bboxOf(a), inset = 4 / S;
      s += `<rect x="${fmt(px(bb.minX + inset))}" y="${fmt(pz(bb.minZ + inset))}" width="${fmt((bb.maxX - bb.minX - inset * 2) * SX)}" height="${fmt((bb.maxZ - bb.minZ - inset * 2) * SY)}" fill="none" stroke="#f2ead6" stroke-width="1.2" stroke-dasharray="7 5" opacity="0.65"/>`;
    }
  }
  s += areaDetail(a);
  return s;
}

// ---- map base ----
function mapBase() {
  let s = "";
  s += `<rect x="${PLOT.x}" y="${PLOT.y}" width="${PLOT.size}" height="${PLOT.size}" fill="url(#oceanGrad)"/>`;
  s += waveRows();
  // land: x -EXTENT..EXTENT, z COAST_Z..EXTENT (from meta)
  s += `<rect x="${fmt(px(-EXTENT))}" y="${fmt(pz(COAST_Z))}" width="${fmt(2 * EXTENT * SX)}" height="${fmt((EXTENT - COAST_Z) * SY)}" fill="url(#landGrad)" stroke="#6d8560" stroke-width="1.6"/>`;
  // faint southern contour hints under the forest
  for (const z of [405, 478, 552]) {
    let d = "";
    for (let x = -660; x <= 640; x += 55) {
      const zz = z + Math.sin(x / 260 + z) * 6;
      d += `${d ? "L" : "M"}${fmt(px(x))},${fmt(pz(zz))} `;
    }
    s += `<path d="${d}" fill="none" stroke="${INK}" stroke-width="1.2" opacity="0.06"/>`;
  }
  // baseplate + terrain extent frames
  s += `<rect x="${fmt(px(-BASE_HALF))}" y="${fmt(pz(-BASE_HALF))}" width="${fmt(2 * BASE_HALF * SX)}" height="${fmt(2 * BASE_HALF * SY)}" fill="none" stroke="${INK}" stroke-width="1.4" stroke-dasharray="9 6" opacity="0.38"/>`;
  s += `<rect x="${fmt(px(-EXTENT))}" y="${fmt(pz(-EXTENT))}" width="${fmt(2 * EXTENT * SX)}" height="${fmt(2 * EXTENT * SY)}" fill="none" stroke="${INK}" stroke-width="1.1" stroke-dasharray="3 5" opacity="0.2"/>`;
  // graticule every 100 studs
  for (let v = -600; v <= 600; v += 100) {
    s += `<line x1="${fmt(px(v))}" y1="${PLOT.y}" x2="${fmt(px(v))}" y2="${PLOT.y1}" stroke="${INK}" stroke-width="1" opacity="0.07"/>`;
    s += `<line x1="${PLOT.x}" y1="${fmt(pz(v))}" x2="${PLOT.x1}" y2="${fmt(pz(v))}" stroke="${INK}" stroke-width="1" opacity="0.07"/>`;
  }
  return s;
}

// ---- paths ----
function drawPaths() {
  let s = "";
  const ordered = [...data.paths].sort((a, b) => {
    const rank = (k) => (k === "guide" ? 3 : k === "trail" ? 2 : k === "farm" ? 1 : 0);
    return rank(a.kind) - rank(b.kind);
  });
  for (const p of ordered) {
    if (!layerDefault(p.layer)) continue;
    const pts = pathPoints(p.points);
    const wPx = Math.max(1.6, (p.width || 5) * S);
    const col = p.color || "#e6c98f";
    const dash = Array.isArray(p.dash) && p.dash.length ? "7 5" : "none";
    const op = p.status === "planned" ? 0.55 : 1;
    if (p.kind !== "guide")
      s += `<polyline points="${pts}" fill="none" stroke="#8a6f47" stroke-width="${fmt(wPx + 2.4)}" stroke-linecap="round" stroke-linejoin="round" opacity="${fmt(0.32 * op)}"/>`;
    else
      s += `<polyline points="${pts}" fill="none" stroke="#8a6f47" stroke-width="${fmt(wPx + 2)}" stroke-linecap="round" stroke-linejoin="round" opacity="0.25"/>`;
    s += `<polyline points="${pts}" fill="none" stroke="${col}" stroke-width="${fmt(wPx)}" stroke-linecap="round" stroke-linejoin="round" stroke-dasharray="${dash}" opacity="${fmt(op)}"/>`;
    if (["road", "lane", "farm"].includes(p.kind))
      s += `<polyline points="${pts}" fill="none" stroke="#fff8e6" stroke-width="${fmt(Math.max(0.8, wPx * 0.34))}" stroke-linecap="round" stroke-linejoin="round" opacity="${fmt(0.55 * op)}"/>`;
    if (p.kind === "guide")
      s += `<polyline points="${pts}" fill="none" stroke="#fff3cf" stroke-width="${fmt(Math.max(0.8, wPx * 0.3))}" stroke-linecap="round" stroke-linejoin="round" stroke-dasharray="7 5" opacity="0.5"/>`;
  }
  return s;
}

// ---- peaks ----
function drawPeak(p, idx) {
  const cx = px(p.x), cy = pz(p.z);
  const rx0 = (p.width / 2) * SX, ry0 = (p.depth / 2) * SY;
  const tiers = clamp(Math.round(p.tiers || 3), 1, 7);
  const isBorder = p.kind === "border";
  const cOuter = isBorder ? "#8593a2" : p.kind === "foothill" ? "#b3c096" : "#a9ba8a";
  const cInner = isBorder ? "#aebbc6" : "#cfc9b4";
  const edge = isBorder ? "#55626e" : "#68765f";
  let s = `<ellipse cx="${fmt(cx + 4)}" cy="${fmt(cy + 5)}" rx="${fmt(rx0)}" ry="${fmt(ry0)}" fill="${INK}" opacity="${isBorder ? 0.07 : 0.1}"/>`;
  for (let i = 0; i < tiers; i++) {
    const f = tiers === 1 ? 1 : 1 - i * (0.68 / (tiers - 1));
    const fill = lerpColor(cOuter, cInner, tiers === 1 ? 0 : i / (tiers - 1));
    const dash = isBorder && i === 0 ? ` stroke-dasharray="7 5"` : "";
    s += `<ellipse cx="${fmt(cx)}" cy="${fmt(cy)}" rx="${fmt(rx0 * f)}" ry="${fmt(ry0 * f)}" fill="${fill}" stroke="${edge}" stroke-width="1.1" stroke-opacity="0.75" opacity="${isBorder ? 0.95 : 1}"${dash}/>`;
    if (!isBorder && i > 0) {
      const fPrev = 1 - (i - 1) * (0.68 / (tiers - 1));
      const fm = (f + fPrev) / 2;
      s += `<ellipse cx="${fmt(cx)}" cy="${fmt(cy)}" rx="${fmt(rx0 * fm)}" ry="${fmt(ry0 * fm)}" fill="none" stroke="${INK}" stroke-width="0.9" stroke-dasharray="2 4" opacity="0.22"/>`;
    }
  }
  if (!isBorder && (p.height || 0) >= 40) {
    s += `<ellipse cx="${fmt(cx)}" cy="${fmt(cy)}" rx="${fmt(rx0 * 0.19)}" ry="${fmt(ry0 * 0.19)}" fill="#f5f2e6" opacity="0.95"/>`;
    s += `<ellipse cx="${fmt(cx)}" cy="${fmt(cy)}" rx="${fmt(rx0 * 0.1)}" ry="${fmt(ry0 * 0.1)}" fill="#fffdf6"/>`;
  }
  // tiny stylized pines on the lower ring
  const pineAt = (ang, f, scale, col, op) => {
    const gx = cx + Math.cos(ang) * rx0 * f, gy = cy + Math.sin(ang) * ry0 * f;
    return `<use href="#tg-pine" transform="translate(${fmt(gx)} ${fmt(gy)}) scale(${scale})" fill="${col}" opacity="${op}"/>`;
  };
  if (!isBorder) {
    s += pineAt(0.7 + idx * 0.41, 0.84, 0.52, "#4f7d5b", 0.9);
    s += pineAt(2.9 + idx * 0.27, 0.8, 0.44, "#5d8a5f", 0.85);
  } else {
    s += pineAt(1.2 + idx * 0.53, 0.82, 0.42, "#5d7d74", 0.55);
  }
  return s;
}
function drawPeaks() {
  const border = data.peaks.filter((p) => p.kind === "border");
  const live = data.peaks.filter((p) => p.kind !== "border").sort((a, b) => (a.height || 0) - (b.height || 0));
  let s = "";
  border.forEach((p, i) => { s += drawPeak(p, i); });
  live.forEach((p, i) => { s += drawPeak(p, i + 20); });
  return s;
}

// ---- ocean barriers ----
function drawBarriers() {
  let s = "";
  for (const b of barriers) {
    if (!layerDefault("expansion")) break;
    s += `<polyline points="${pathPoints(b.points)}" fill="none" stroke="#c96f4a" stroke-width="2" stroke-dasharray="8 5" stroke-linecap="round" opacity="0.9"/>`;
  }
  if (pierGap) {
    for (const gx of [pierGap.minX, pierGap.maxX]) {
      s += `<line x1="${fmt(px(gx))}" y1="${fmt(pz(pierGap.z - 9))}" x2="${fmt(px(gx))}" y2="${fmt(pz(pierGap.z + 9))}" stroke="#c96f4a" stroke-width="2.6" stroke-linecap="round"/>`;
    }
    // open-lock glyph at the gap's west tick
    const lx = px(pierGap.minX), ly = pz(pierGap.z);
    s += `<g transform="translate(${fmt(lx)} ${fmt(ly)})" stroke="#c96f4a" stroke-width="1.6" fill="none" stroke-linecap="round"><path d="M-3.4,0 A3.4,3.4 0 0 1 3.4,0"/><rect x="-4.6" y="0" width="9.2" height="7" rx="1.6" fill="#f9ecd9"/></g>`;
  }
  return s;
}

/* ---- area / peak / marker labels ---- */
const AREA_SIZES = {
  lg: { t: 18, s: 11, ls: 1.8 },
  md: { t: 14.5, s: 10.5, ls: 1.4 },
  sm: { t: 11.5, s: 9.5, ls: 1.2 },
};
function twoLineLabel(cx, baseY, anchor, title, sub, tFs, sFs, ls, titleWeight = 700) {
  const tw = estWidth(title, tFs, ls);
  const sw = sub ? estWidth(sub, sFs, ls * 0.6) : 0;
  const w = Math.max(tw, sw) + 8;
  const h = tFs + (sub ? sFs + 6 : 3) + 6;
  const box = anchoredBox(cx, baseY - tFs - 3, anchor, w, h);
  const dy = resolveLabel(box);
  const y = baseY + dy;
  let s = T(cx, y, title, {
    class: "f-sans lbl h3", "font-size": tFs, "font-weight": titleWeight,
    fill: INK, "text-anchor": anchor, "letter-spacing": ls,
  });
  if (sub)
    s += T(cx, y + tFs * 0.95 + 4, sub, {
      class: "f-sans lbl h2", "font-size": sFs, "font-weight": 600,
      fill: "#5c6d60", "text-anchor": anchor, "letter-spacing": ls * 0.6,
    });
  return s;
}
function areaLabels() {
  let s = "";
  for (const a of liveAreas) {
    const lab = a.label;
    if (!lab || !lab.text) continue;
    const fx = AREA_FX[a.id] || {};
    const isLot = a.kind === "lot";
    const dims = isLot ? { t: 10.5, s: 7.6, ls: 0.3 } : AREA_SIZES[lab.size] || AREA_SIZES.md;
    const bb = bboxOf(a);
    const maxW = isLot
      ? (bb.maxX - bb.minX) * SX - 8
      : fx.maxW || (lab.size === "lg" ? 330 : lab.size === "sm" ? 200 : 275);
    const title = fitText(lab.text, maxW, dims.t, dims.ls);
    const sub = lab.sub ? fitText(lab.sub, maxW, dims.s, dims.ls * 0.6) : "";
    let cx, baseY;
    if (lab.x != null && lab.z != null) {
      cx = px(lab.x) + (fx.dx || 0);
      baseY = pz(lab.z) + (fx.dy || 0);
    } else {
      const c = areaCenter(a);
      cx = px(c.x) + (fx.dx || 0);
      baseY = pz(c.z) + (fx.dy || 0) - 3;
      // two lot labels sit on busy rows; nudge them within their cells
      const lotDy = { "lot-3": -18, "lot-9": 8 }[a.id] || 0;
      baseY += lotDy;
    }
    if (fx.rotate) {
      // west/east ridge titles run along the ridge
      const len = Math.max(estWidth(title, dims.t, dims.ls), sub ? estWidth(sub, dims.s, dims.ls * 0.6) : 0) + 10;
      labelBoxes.push({ x: cx - 17, y: baseY - len / 2, w: 34, h: len });
      s += `<g transform="translate(${fmt(cx)} ${fmt(baseY)}) rotate(-90)">`;
      s += T(0, 0, title, {
        class: "f-sans lbl h3", "font-size": dims.t, "font-weight": 700,
        fill: INK, "text-anchor": "middle", "letter-spacing": dims.ls,
      });
      if (sub)
        s += T(0, dims.t + 3, sub, {
          class: "f-sans lbl h2", "font-size": dims.s, "font-weight": 600,
          fill: "#5c6d60", "text-anchor": "middle", "letter-spacing": dims.ls * 0.6,
        });
      s += `</g>`;
      continue;
    }
    s += twoLineLabel(cx, baseY, fx.anchor || "middle", title, sub, dims.t, dims.s, dims.ls);
  }
  return s;
}
/* Per-peak label placement (px offsets; summit labels in the mountain
 * basin sit close together, so a few are nudged off-center). */
const PEAK_FX = {
  "main-cliff": { dx: -22, dy: -16 },
  "north-peak": { dx: -28, dy: -26 },
  "south-peak": { dx: -96, dy: -20 },
  "south-east-peak": { dy: 18 },
  "entrance-foothill": { anchor: "end", dx: -14, dy: 6 },
  "east-peak": { dx: 36, dy: -68 },
};
function peakLabels() {
  let s = "";
  for (const p of data.peaks) {
    if (!p.label || !p.label.text) continue;
    const fx = PEAK_FX[p.id] || {};
    const tFs = p.kind === "main" ? 15 : p.kind === "foothill" ? 10.5 : 12;
    const sFs = tFs - 2.2;
    const title = fitText(p.label.text, 150, tFs, 0.2);
    const sub = p.label.sub ? fitText(p.label.sub, 150, sFs, 0.2) : (p.height ? `${p.height} studs` : "");
    s += twoLineLabel(px(p.x) + (fx.dx || 0), pz(p.z) - 1 + (fx.dy || 0), fx.anchor || "middle", title, sub, tFs, sFs, 0.2);
  }
  return s;
}
function oceanLabels() {
  let s = "";
  const seaCx = (PLOT.x + PLOT.x1) / 2;
  const seaY = pz(BOUNDS.minZ + 95);
  const seaTitle = "OPEN SEA · FISHING ZONES";
  const seaFs = 15;
  s += T(seaCx, seaY, seaTitle, {
    class: "f-sans lbl hsea", "font-size": seaFs, "font-weight": 700,
    fill: "#f2faf7", "text-anchor": "middle", "letter-spacing": 4,
  });
  labelBoxes.push(anchoredBox(seaCx - estWidth(seaTitle, seaFs, 4) / 2, seaY - seaFs - 3, "start", estWidth(seaTitle, seaFs, 4) + 8, seaFs + 8));
  // fisher shelf note, over the open sea west of the pier (kept clear of
  // the homestead-district title, which sits further east on this row)
  const shelfZ = COAST_Z - 165;
  const shelfX = px(-430);
  const shelfY = pz(shelfZ);
  s += T(shelfX, shelfY, "fisher zone shelves", {
    class: "f-sans lbl hsea", "font-style": "italic", "font-size": 11,
    fill: "#eef7f2", "text-anchor": "middle",
  });
  // barrier callout along the west shore segment (data-derived midpoint)
  if (pierGap) {
    const west = pierGap.west;
    const midX = west.points[0][0] + (pierGap.minX - west.points[0][0]) * 0.32;
    const bx = px(midX), by = pz(pierGap.z) - 11;
    const txt = "invisible ocean barrier (in progress)";
    const tw = estWidth(txt, 10.5, 0.4);
    const dy = resolveLabel(anchoredBox(bx - tw / 2, by - 13, "start", tw + 8, 20));
    s += T(bx, by + dy, txt, {
      class: "f-sans lbl hsea", "font-style": "italic", "font-size": 10.5,
      fill: "#ffe9d9", "text-anchor": "middle", "letter-spacing": 0.4,
    });
    // pier gap callout, just south of the line west of the gap (over wet sand)
    const gx = px(pierGap.minX) - 62, gy = pz(pierGap.z) + 16;
    const gtxt = "pier gap";
    const gw = estWidth(gtxt, 10, 0.4);
    const gdy = resolveLabel(anchoredBox(gx - gw / 2, gy - 12, "start", gw + 8, 18));
    s += T(gx, gy + gdy, gtxt, {
      class: "f-sans lbl hsea", "font-style": "italic", "font-size": 10,
      fill: "#ffe9d9", "text-anchor": "middle", "letter-spacing": 0.4,
    });
  }
  // small north rose inside the open sea (top-right)
  const nx = px(588), ny = pz(-606);
  s += `<g transform="translate(${fmt(nx)} ${fmt(ny)})">
    <circle r="23" fill="#fffdf6" fill-opacity="0.92" stroke="${INK}" stroke-width="1.4"/>
    <path d="M0,11 L0,-3 M-4.5,1.5 L0,-4 L4.5,1.5" fill="none" stroke="${INK}" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>
    ${T(0, -9, "N", { class: "f-disp", "font-size": 12, "font-weight": 700, fill: INK, "text-anchor": "middle" })}
  </g>`;
  return s;
}

/* ---- markers ---- */
function glyphTravel(icon) {
  switch (icon) {
    case "sprout":
      return `<g stroke-linecap="round" stroke-linejoin="round"><path d="M0,6.5 L0,-1" stroke="${INK}" stroke-width="1.6" fill="none"/><path d="M0,-1 C-4,-5 -7.5,-5 -7.5,-1 C-4,1.2 -1,1.2 0,-1 Z" fill="#6f9a5b" stroke="${INK}" stroke-width="1.2"/><path d="M0,-1 C4,-5 7.5,-5 7.5,-1 C4,1.2 1,1.2 0,-1 Z" fill="#8ab573" stroke="${INK}" stroke-width="1.2"/><path d="M-5,6.5 H5" stroke="${INK}" stroke-width="1.4"/></g>`;
    case "cottage":
      return `<g stroke-linecap="round" stroke-linejoin="round"><path d="M-6.5,0.5 L0,-5.5 L6.5,0.5 Z" fill="#b98a5a" stroke="${INK}" stroke-width="1.2"/><rect x="-4.3" y="0.5" width="8.6" height="5.5" fill="#f3e5bf" stroke="${INK}" stroke-width="1.2"/><rect x="-1.3" y="2.6" width="2.6" height="3.4" fill="#8b5e3c" stroke="${INK}" stroke-width="0.9"/></g>`;
    case "market":
      return `<g stroke-linecap="round" stroke-linejoin="round"><path d="M-6.5,-2.8 H6.5 L5.2,1.2 H-5.2 Z" fill="#c1903e" stroke="${INK}" stroke-width="1.1"/><path d="M-2.2,-2.8 L-1.7,1.2 M2.2,-2.8 L1.7,1.2" stroke="#fff6e0" stroke-width="1.1"/><path d="M-5.2,1.2 V6 M5.2,1.2 V6" stroke="${INK}" stroke-width="1.3"/><rect x="-5.6" y="3.9" width="11.2" height="2" fill="#8b5e3c" stroke="${INK}" stroke-width="1"/></g>`;
    case "mountain":
      return `<g stroke-linecap="round" stroke-linejoin="round"><path d="M-7,5.5 L-2.6,-4 L0.4,0.6 L2.4,-2.6 L7,5.5 Z" fill="#8d9a84" stroke="${INK}" stroke-width="1.2"/><path d="M-3.4,-2.6 L-2.6,-4 L-1.7,-2.7 L-2.3,-2.1 L-2.9,-2.5 Z" fill="#f4f1e4"/><path d="M1.7,-1.6 L2.4,-2.6 L3.1,-1.7 L2.6,-1.2 Z" fill="#f4f1e4"/></g>`;
    case "wave":
      return `<g stroke-linecap="round"><path d="M-7,-1 C-4.5,-3.8 -1.5,1.8 1,-1 C3,-2.8 5,-2.2 7,-1" fill="none" stroke="#3f8296" stroke-width="1.8"/><path d="M-7,2.6 C-4.5,-0.2 -1.5,5.4 1,2.6 C3,0.8 5,1.4 7,2.6" fill="none" stroke="#3f8296" stroke-width="1.8"/></g>`;
    case "ferry":
      return `<g stroke-linecap="round" stroke-linejoin="round"><path d="M-6.5,2.4 H6.5 L4.8,6 H-4.8 Z" fill="#b98a5a" stroke="${INK}" stroke-width="1.2"/><path d="M0,2.4 V-5" stroke="${INK}" stroke-width="1.3"/><path d="M0,-5 L4.6,0.6 H0 Z" fill="#f3e5bf" stroke="${INK}" stroke-width="1.1"/><path d="M-6,7.6 C-3,6.2 3,9 6,7.6" fill="none" stroke="#3f8296" stroke-width="1.2"/></g>`;
    case "pine":
      return `<use href="#tg-pine" transform="translate(0 1.5) scale(0.82)" fill="#4f7d5b"/>`;
    default:
      return `<g stroke-linejoin="round"><path d="M0,-6.2 L1.6,-1.6 L6.2,0 L1.6,1.6 L0,6.2 L-1.6,1.6 L-6.2,0 L-1.6,-1.6 Z" fill="#c1903e" stroke="${INK}" stroke-width="1.1"/><circle r="1.4" fill="${INK}"/></g>`;
  }
}
function glyphFor(m) {
  switch (m.kind) {
    case "travel":
      return glyphTravel(m.destination && m.destination.Icon);
    case "shop":
      return glyphTravel("market");
    case "sign":
      return `<g stroke-linecap="round"><rect x="-7.5" y="-5" width="15" height="9" rx="1.6" fill="#c49a68" stroke="${INK}" stroke-width="1.2"/><path d="M-4.6,-2 H4.6 M-4.6,1.2 H4.6" stroke="#8b5e3c" stroke-width="1.1"/><rect x="-1" y="4" width="2" height="5" fill="#6b4a33"/><circle cx="-5" cy="-3.2" r="0.7" fill="${INK}"/><circle cx="5" cy="-3.2" r="0.7" fill="${INK}"/></g>`;
    case "landmark":
      if (m.id === "cascade-pond")
        return `<g stroke-linecap="round"><path d="M0,-6.2 C1.6,-3.6 2.2,-2.2 2.2,-0.8 A2.2,2.2 0 1 1 -2.2,-0.8 C-2.2,-2.2 -1.6,-3.6 0,-6.2 Z" fill="#8fc3c9" stroke="#3f8296" stroke-width="1.1"/><ellipse cx="0" cy="4" rx="6.4" ry="3.4" fill="#a9d4d2" stroke="#3f8296" stroke-width="1.1"/><path d="M-3.6,4 C-1.8,2.8 1.8,5.2 3.6,4" fill="none" stroke="#3f8296" stroke-width="0.9"/></g>`;
      return `<g stroke-linejoin="round"><path d="M0,-6.6 L1.8,-1.8 L6.6,0 L1.8,1.8 L0,6.6 L-1.8,1.8 L-6.6,0 L-1.8,-1.8 Z" fill="#d9a441" stroke="${INK}" stroke-width="1.1"/><circle r="1.5" fill="#fff6e0" stroke="${INK}" stroke-width="0.8"/></g>`;
    case "service":
      return glyphTravel("ferry");
    case "dock":
      return `<g stroke-linecap="round" stroke-linejoin="round"><circle cx="0" cy="-5" r="2" fill="none" stroke="${INK}" stroke-width="1.4"/><path d="M0,-3 V6.4 M-3.6,-0.8 H3.6" stroke="${INK}" stroke-width="1.5" fill="none"/><path d="M-5.2,2.4 C-5.2,5.2 -2.6,6.8 0,6.8 C2.6,6.8 5.2,5.2 5.2,2.4" fill="none" stroke="${INK}" stroke-width="1.5"/><path d="M-5.2,2.4 L-6.4,4.6 M5.2,2.4 L6.4,4.6" stroke="${INK}" stroke-width="1.4"/></g>`;
    case "grove":
      return `<g stroke-linecap="round"><rect x="-1" y="1" width="2" height="5.4" fill="#6b4a33"/><circle cx="-3.6" cy="-2" r="3.7" fill="#7fb069"/><circle cx="3.6" cy="-2.6" r="3.3" fill="#6fa05c"/><circle cx="0" cy="-5.2" r="4" fill="#93bd7a"/><circle cx="-2" cy="-3.4" r="1" fill="#f2d492"/><circle cx="2.4" cy="-4.6" r="0.9" fill="#f2d492"/><circle cx="0.6" cy="-1.4" r="0.8" fill="#f2d492"/><path d="M-6.4,-5.4 L-7.8,-6.8 M6.6,-6 L8,-7.2 M0,-8.6 V-10.4" stroke="#c1903e" stroke-width="1.3"/></g>`;
    case "bike":
      return `<g stroke-linecap="round" stroke-linejoin="round" fill="none"><circle cx="-4.6" cy="2.9" r="3" stroke="${INK}" stroke-width="1.4"/><circle cx="4.6" cy="2.9" r="3" stroke="${INK}" stroke-width="1.4"/><path d="M-4.6,2.9 L-0.4,2.9 L1.7,-1.4 L-3.1,-1.2 Z" stroke="#8b5e3c" stroke-width="1.4"/><path d="M-3.9,-1.9 H-2.1 M1.7,-1.4 L2.9,-3.1 M2.1,-3.5 H3.9" stroke="${INK}" stroke-width="1.3"/></g>`;
    default:
      return glyphTravel("compass");
  }
}
function drawMarkers() {
  const rank = { sign: 0, dock: 1, shop: 2, landmark: 3, service: 4, travel: 5, grove: 6, bike: 7 };
  const list = data.markers
    .filter((m) => layerDefault(m.layer) && m.kind !== "forage")
    .slice()
    .sort((a, b) => (rank[a.kind] ?? 9) - (rank[b.kind] ?? 9));
  let s = "";
  for (const m of list) {
    const fx = MARKER_FX[m.id] || {};
    const tx = px(m.x), ty = pz(m.z);
    const bx = tx + (fx.dx || 0), by = ty + (fx.dy || 0);
    const col = statusColor(m.status, "#8b5e3c");
    const isSign = m.kind === "sign";
    const R = m.kind === "dock" ? 11 : 12;
    const nudged = Math.hypot(fx.dx || 0, fx.dy || 0);
    if (nudged > 7) {
      s += `<line x1="${fmt(tx)}" y1="${fmt(ty)}" x2="${fmt(bx)}" y2="${fmt(by)}" stroke="${INK}" stroke-width="1.2" opacity="0.45" ${nudged > 18 ? 'stroke-dasharray="3 2"' : ""}/>`;
      s += `<circle cx="${fmt(tx)}" cy="${fmt(ty)}" r="1.8" fill="${INK}" opacity="0.6"/>`;
    }
    if (m.approx)
      s += `<circle cx="${fmt(bx)}" cy="${fmt(by)}" r="${R + 4}" fill="none" stroke="${col}" stroke-width="1.6" stroke-dasharray="4 3" opacity="0.85"/>`;
    if (!isSign)
      s += `<circle cx="${fmt(bx)}" cy="${fmt(by)}" r="${R}" fill="#fffdf6" stroke="${col}" stroke-width="2.4"/>`;
    s += `<g transform="translate(${fmt(bx)} ${fmt(by)})">${glyphFor(m)}</g>`;
    // NEW pill for in-progress travel landings
    if (m.kind === "travel" && m.status === "wip") {
      s += `<g transform="translate(${fmt(bx - R - 12)} ${fmt(by - R - 4)})"><rect width="26" height="11" rx="5.5" fill="${col}" stroke="#fffdf6" stroke-width="1"/>${T(13, 8.6, "NEW", { class: "f-sans", "font-size": 7.5, "font-weight": 700, fill: "#fffdf6", "text-anchor": "middle", "letter-spacing": 0.8 })}</g>`;
    }
    if (m.showLabel && m.label && m.label.text) {
      const anchor = fx.anchor || (m.kind === "travel" || m.kind === "shop" ? "middle" : "start");
      const defLdy = m.kind === "travel" || m.kind === "shop" ? R + 16 : 4;
      const lx = bx + (fx.ldx ?? 0);
      const ly = by + (fx.ldy ?? defLdy);
      const maxW = anchor === "middle" ? 180 : 165;
      const title = fitText(m.label.text, maxW, 12.5, 0.2);
      const sub = m.label.sub ? fitText(m.label.sub, maxW, 9.8, 0.1) : "";
      s += twoLineLabel(lx, ly, anchor, title, sub, 12.5, 9.8, 0.2);
    }
  }
  return s;
}

// ---- coordinate ticks (in plate margins, outside the clipped plot) ----
function ticks() {
  let s = "";
  for (let v = -600; v <= 600; v += 100) {
    s += `<line x1="${fmt(px(v))}" y1="${PLOT.y1}" x2="${fmt(px(v))}" y2="${PLOT.y1 + 6}" stroke="${INK}" stroke-width="1.2" opacity="0.55"/>`;
    s += `<line x1="${fmt(px(v))}" y1="${PLOT.y}" x2="${fmt(px(v))}" y2="${PLOT.y - 6}" stroke="${INK}" stroke-width="1.2" opacity="0.55"/>`;
    s += T(px(v), PLOT.y1 + 22, String(v).replace("-", "−"), {
      class: "f-mono", "font-size": 11, "font-weight": 600, fill: "#5c6d60", "text-anchor": "middle",
    });
    s += `<line x1="${PLOT.x - 6}" y1="${fmt(pz(v))}" x2="${PLOT.x}" y2="${fmt(pz(v))}" stroke="${INK}" stroke-width="1.2" opacity="0.55"/>`;
    s += T(PLOT.x - 12, pz(v) + 4, String(v).replace("-", "−"), {
      class: "f-mono", "font-size": 11, "font-weight": 600, fill: "#5c6d60", "text-anchor": "end",
    });
  }
  s += T(PLOT.x1 - 4, PLOT.y1 + 40, "x → east (studs)", {
    class: "f-sans", "font-size": 10.5, "font-style": "italic", fill: "#7a8474", "text-anchor": "end",
  });
  s += `<g transform="translate(${PLOT.x - 128} ${(PLOT.y + PLOT.y1) / 2}) rotate(-90)">${T(0, 0, "z ↓ south (studs)", {
    class: "f-sans", "font-size": 10.5, "font-style": "italic", fill: "#7a8474", "text-anchor": "middle",
  })}</g>`;
  return s;
}

/* ------------------------------------------------------------------ *
 * Sidebar
 * ------------------------------------------------------------------ */
function card(x, y, w, h) {
  return (
    `<rect x="${fmt(x + 3)}" y="${fmt(y + 4)}" width="${w}" height="${h}" rx="14" fill="${INK}" opacity="0.07"/>` +
    `<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="14" fill="#fffdf6" stroke="#d9c7a3" stroke-width="1.2"/>`
  );
}
function sideHeader(x, y, text, right = "") {
  let s = T(x, y, text, {
    class: "f-sans", "font-size": 11, "font-weight": 700, fill: "#8a6f47", "letter-spacing": 2.2,
  });
  s += `<line x1="${x}" y1="${y + 7}" x2="${x + 30}" y2="${y + 7}" stroke="#c1903e" stroke-width="2.4" stroke-linecap="round"/>`;
  if (right)
    s += T(x + SIDEBAR.w - 24, y, right, {
      class: "f-mono", "font-size": 10.5, fill: "#8a927f", "text-anchor": "end",
    });
  return s;
}
function layerCounts() {
  const counts = new Map();
  const add = (id, n = 1) => counts.set(id, (counts.get(id) || 0) + n);
  for (const a of data.areas) add(a.layer);
  for (const p of data.paths) add(p.layer);
  for (const m of data.markers) if (layerDefault(m.layer)) add(m.layer);
  add("mountains", data.peaks.length);
  return counts;
}
function sidebar() {
  const meta = data.meta;
  const X = SIDEBAR.x, Wd = SIDEBAR.w;
  let s = "";
  const sc = data.statusColors || {};
  const wip = sc.wip || { label: "In progress", color: "#c07a36", soft: "#f9ecd9" };

  /* ---- title card ---- */
  const ty = SIDEBAR.y, th = 262;
  s += card(X, ty, Wd, th);
  const ix = X + 24, iw = Wd - 48;
  s += T(ix, ty + 28, fitText(String(meta.kicker || "").toUpperCase(), iw, 10.5, 2.2), {
    class: "f-sans", "font-size": 10.5, "font-weight": 700, fill: "#a9743a", "letter-spacing": 2.2,
  });
  s += T(ix, ty + 70, fitText(String(meta.title || "Saltpine Cove").toUpperCase(), iw, 39, 1), {
    class: "f-disp", "font-size": 39, "font-weight": 700, fill: INK, "letter-spacing": 1,
  });
  s += T(ix, ty + 96, fitText(String(meta.subtitle || "World Build Map").toUpperCase(), iw, 15, 5), {
    class: "f-sans", "font-size": 15, "font-weight": 700, fill: "#5f7d6b", "letter-spacing": 5,
  });
  const pillTxt = String(meta.version || "Expansion pass · in progress");
  const pillW = Math.min(250, estWidth(pillTxt, 11.5, 0.3) + 34);
  s += `<rect x="${ix}" y="${ty + 110}" width="${fmt(pillW)}" height="24" rx="12" fill="${wip.soft || "#f9ecd9"}" stroke="${wip.color}" stroke-width="1.1" stroke-opacity="0.65"/>`;
  s += `<circle cx="${ix + 13}" cy="${ty + 122}" r="4" fill="${wip.color}"/>`;
  s += T(ix + 23, ty + 126, fitText(pillTxt, pillW - 30, 11.5, 0.3), {
    class: "f-sans", "font-size": 11.5, "font-weight": 700, fill: "#8a5a28",
  });
  s += T(X + Wd - 24, ty + 126, fitText("Updated " + String(meta.updated || ""), 120, 11, 0), {
    class: "f-mono", "font-size": 11, fill: "#7a8474", "text-anchor": "end",
  });
  s += `<line x1="${ix}" y1="${ty + 148}" x2="${ix + iw}" y2="${ty + 148}" stroke="#e3d5b8" stroke-width="1.2"/>`;
  let cy = ty + 170;
  for (const line of wrapText(meta.headline || "", iw, 15.5, 0, 2)) {
    s += T(ix, cy, line, { class: "f-disp", "font-style": "italic", "font-size": 15.5, fill: "#3c4f44" });
    cy += 20;
  }
  cy += 4;
  for (const line of wrapText(meta.sourceNote || "", iw, 11.5, 0, 3)) {
    s += T(ix, cy, line, { class: "f-sans", "font-size": 11.5, fill: "#6a7668" });
    cy += 16;
  }

  /* ---- scale / north / status card ---- */
  const sy = ty + th + 12, sh = 128;
  s += card(X, sy, Wd, sh);
  s += sideHeader(ix, sy + 26, "SCALE · ORIENTATION · STATUS");
  const barX = ix, barY = sy + 48, seg = 100 * SX;
  s += `<rect x="${barX}" y="${barY}" width="${fmt(seg)}" height="10" fill="${INK}" stroke="${INK}" stroke-width="1"/>`;
  s += `<rect x="${fmt(barX + seg)}" y="${barY}" width="${fmt(seg)}" height="10" fill="#f7f1e3" stroke="${INK}" stroke-width="1"/>`;
  for (const [dx, label, anch] of [[0, "0", "middle"], [seg, "100", "middle"], [seg * 2, "200 studs", "middle"]]) {
    s += `<line x1="${fmt(barX + dx)}" y1="${barY + 10}" x2="${fmt(barX + dx)}" y2="${barY + 14}" stroke="${INK}" stroke-width="1.1"/>`;
    s += T(barX + dx, barY + 27, label, { class: "f-mono", "font-size": 9.5, fill: "#6a7668", "text-anchor": anch });
  }
  // north arrow (sidebar)
  const ncx = X + Wd - 54, ncy = sy + 54;
  s += `<g transform="translate(${ncx} ${ncy})"><circle r="24" fill="#f7f1e3" stroke="${INK}" stroke-width="1.4"/><path d="M0,13 L0,-4 M-5,1 L0,-5 L5,1" fill="none" stroke="${INK}" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/>${T(0, -10, "N", { class: "f-disp", "font-size": 12, "font-weight": 700, fill: INK, "text-anchor": "middle" })}</g>`;
  s += T(ncx, ncy + 38, "NORTH", { class: "f-sans", "font-size": 9, "font-weight": 700, fill: "#8a927f", "text-anchor": "middle", "letter-spacing": 2 });
  s += `<line x1="${ix}" y1="${sy + 88}" x2="${ix + iw}" y2="${sy + 88}" stroke="#e3d5b8" stroke-width="1.2"/>`;
  const statusKeys = ["live", "wip", "planned"].filter((k) => sc[k]);
  const colW = iw / Math.max(1, statusKeys.length);
  statusKeys.forEach((k, i) => {
    const sx = ix + i * colW;
    s += `<circle cx="${sx + 6}" cy="${sy + 108}" r="5.5" fill="${sc[k].color}"/>`;
    s += T(sx + 17, sy + 112, fitText(sc[k].label, colW - 20, 11.5, 0), {
      class: "f-sans", "font-size": 11.5, "font-weight": 650, fill: INK,
    });
  });

  /* ---- layer legend card ---- */
  const ly = sy + sh + 12, lh = 224;
  s += card(X, ly, Wd, lh);
  s += sideHeader(ix, ly + 26, "MAP LAYERS");
  const counts = layerCounts();
  const legendLayers = (data.layers || []).filter((l) => l.default);
  let rowY = ly + 50;
  for (const l of legendLayers) {
    s += `<rect x="${ix}" y="${rowY - 11}" width="26" height="13" rx="4" fill="${l.color || "#999"}" stroke="${INK}" stroke-width="1" stroke-opacity="0.35"/>`;
    if (l.id === "routes")
      s += `<line x1="${ix + 3}" y1="${rowY - 4.5}" x2="${ix + 23}" y2="${rowY - 4.5}" stroke="#fff8e6" stroke-width="2" stroke-linecap="round" opacity="0.8"/>`;
    s += T(ix + 38, rowY, fitText(l.label, 200, 12.5, 0), {
      class: "f-sans", "font-size": 12.5, "font-weight": 650, fill: INK,
    });
    const n = counts.get(l.id);
    if (n != null)
      s += T(X + Wd - 24, rowY, String(n), {
        class: "f-mono", "font-size": 10.5, fill: "#8a927f", "text-anchor": "end",
      });
    rowY += 19;
  }
  s += T(ix, rowY + 6, fitText("Forage nodes & terrain exclusions — interactive map only", iw, 10.5, 0), {
    class: "f-sans", "font-style": "italic", "font-size": 10.5, fill: "#7a6a4f",
  });

  /* ---- build tracker card ---- */
  const by = ly + lh + 12, bh = SIDEBAR.y + SIDEBAR.h - by;
  s += card(X, by, Wd, bh);
  const phases = data.build.phases || [];
  const totalItems = phases.reduce((n, p) => n + (p.items ? p.items.length : 0), 0);
  s += sideHeader(ix, by + 26, "BUILD TRACKER", `${totalItems} items`);
  let cursor = by + 44;
  for (const phase of phases) {
    const pcol = phase.tone === "done" ? statusColor("live") : statusColor("wip");
    const items = phase.items || [];
    // phase header: dot + title + ref + count
    s += `<circle cx="${ix + 8}" cy="${cursor - 4}" r="5" fill="${pcol}"/>`;
    const phTitle = fitText(String(phase.title || ""), 150, 13, 0.2);
    s += T(ix + 20, cursor, phTitle, {
      class: "f-sans", "font-size": 13, "font-weight": 700, fill: INK,
    });
    const refX = ix + 20 + estWidth(phTitle, 13, 0.2) + 10;
    const countTxt = `${items.length} items`;
    const refMax = Math.max(40, X + Wd - 24 - estWidth(countTxt, 10.5, 0) - 12 - refX);
    if (phase.ref)
      s += T(refX, cursor, fitText(String(phase.ref), refMax, 10, 0), {
        class: "f-mono", "font-size": 10, fill: "#8a927f",
      });
    s += T(X + Wd - 24, cursor, countTxt, {
      class: "f-mono", "font-size": 10.5, fill: "#8a927f", "text-anchor": "end",
    });
    cursor += 20;
    for (const item of items) {
      const icol = statusColor(item.status, "#888");
      s += `<circle cx="${ix + 12}" cy="${cursor - 4}" r="7" fill="${icol}"/>`;
      if (item.status === "live")
        s += `<path d="M${fmt(ix + 9)} ${fmt(cursor - 4)} L${fmt(ix + 11.2)} ${fmt(cursor - 1.6)} L${fmt(ix + 15.4)} ${fmt(cursor - 6.4)}" fill="none" stroke="#fffdf6" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"/>`;
      else if (item.status === "wip")
        s += `<circle cx="${ix + 12}" cy="${cursor - 4}" r="2.4" fill="#fffdf6"/>`;
      else
        s += `<circle cx="${ix + 12}" cy="${cursor - 4}" r="3.4" fill="none" stroke="#fffdf6" stroke-width="1.4"/>`;
      s += T(ix + 27, cursor, fitText(String(item.title || item.id || ""), iw - 32, 11.5, 0), {
        class: "f-sans", "font-size": 11.5, fill: "#3c4f44",
      });
      cursor += 17;
    }
    cursor += 10;
  }
  return s;
}

/* ---- footer ---- */
function footer() {
  const y1 = PLATE.y + PLATE.h + 24;
  let s = "";
  s += T(PLATE.x, y1, "Generated from docs/world-map-data.js · in-progress shapes are the agreed expansion contract.", {
    class: "f-sans", "font-size": 11, fill: "#7a6a50",
  });
  s += T((PLATE.x + PLATE.x + PLATE.w) / 2 + 90, y1, "Coast ↑ north · border ridge ↓ south", {
    class: "f-sans", "font-style": "italic", "font-size": 11, fill: "#7a8474", "text-anchor": "middle",
  });
  s += T(X_END, y1, "See docs/world-map.html for the interactive version", {
    class: "f-sans", "font-size": 11, "font-weight": 650, fill: "#5f7d6b", "text-anchor": "end",
  });
  s += T(PLATE.x, y1 + 17, "Generator: scripts/build-world-map.mjs — re-run with node scripts/build-world-map.mjs", {
    class: "f-mono", "font-size": 9.5, fill: "#9aa08d",
  });
  s += T(X_END, y1 + 17, `100 studs ≈ ${fmt(100 * S)} px on this poster · coordinates in Roblox studs`, {
    class: "f-mono", "font-size": 9.5, fill: "#9aa08d", "text-anchor": "end",
  });
  return s;
}
const X_END = SIDEBAR.x + SIDEBAR.w;

/* ------------------------------------------------------------------ *
 * Assemble. Draw order: base -> forest (+scatter) -> clearings ->
 * water -> districts -> paths -> ridges -> peaks -> barriers ->
 * labels (areas, peaks, ocean) -> markers -> frame/ticks -> sidebar.
 * ------------------------------------------------------------------ */
function build() {
  const forestFill = forestAreas.map((a) => drawAreaShape(a)).join("");
  const scatter = forestAreas.map((a) => forestScatter(a)).join("");
  const clearingDraw = liveAreas
    .filter((a) => a.kind === "clearing")
    .map((a) => {
      let s = drawAreaShape(a);
      if (a.shape === "circle")
        s += `<ellipse cx="${fmt(px(a.circle.cx))}" cy="${fmt(pz(a.circle.cz))}" rx="${fmt(a.circle.r * SX * 0.7)}" ry="${fmt(a.circle.r * SY * 0.7)}" fill="none" stroke="#c1903e" stroke-width="1.2" stroke-dasharray="4 4" opacity="0.55"/>`;
      return s;
    })
    .join("");
  const waterDraw = liveAreas.filter((a) => a.layer === "water").map(drawAreaShape).join("");
  const districtDraw = liveAreas
    .filter((a) => a.layer === "districts")
    .map(drawAreaShape)
    .join("");
  const ridgeDraw = liveAreas.filter((a) => a.layer === "mountains").map(drawAreaShape).join("");

  // labels must be generated after shapes but boxes registered in a
  // stable order: areas, then peaks, then ocean callouts, then markers.
  const labAreas = areaLabels();
  const labPeaks = peakLabels();
  const labOcean = oceanLabels();
  const marks = drawMarkers();
  // Report (but do not fail on) any label boxes that still collide after
  // greedy shifting, so a human can review the densest clusters.
  let collisions = 0;
  for (let i = 0; i < labelBoxes.length; i++)
    for (let j = i + 1; j < labelBoxes.length; j++)
      if (overlaps(labelBoxes[i], labelBoxes[j], 0)) collisions++;
  if (collisions > 0)
    console.warn(`build-world-map: warning — ${collisions} label pair(s) still overlap (estimated boxes); check dense clusters on the poster.`);

  const svgParts = [];
  svgParts.push(
    `<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}" role="img" aria-label="Saltpine Cove world build map poster">`
  );
  svgParts.push(
    `<title>Saltpine Cove — World Build Map (poster)</title><desc>Static cartographic poster generated from docs/world-map-data.js. Top-down, Roblox studs, +X east, +Z south; coast at top, Heartwood Forest and border ridge at bottom.</desc>`
  );
  svgParts.push(DEFS);
  svgParts.push(`<style><![CDATA[
    .f-disp{font-family:${DISP}}
    .f-sans{font-family:${SANS}}
    .f-mono{font-family:${MONO}}
    .lbl{paint-order:stroke;stroke-linejoin:round}
    .h2{stroke:#fbf6e9;stroke-width:2.6px}
    .h3{stroke:#fbf6e9;stroke-width:3.4px}
    .hsea{stroke:#2c6b7d;stroke-width:4px;stroke-opacity:0.45}
  ]]></style>`);
  // paper + poster frame
  svgParts.push(
    `<rect x="0" y="0" width="${W}" height="${H}" fill="url(#paperGrad)"/>` +
    `<rect x="16" y="16" width="${W - 32}" height="${H - 32}" rx="10" fill="none" stroke="${INK}" stroke-width="1.4" stroke-opacity="0.22"/>` +
    `<rect x="23" y="23" width="${W - 46}" height="${H - 46}" rx="8" fill="none" stroke="${INK}" stroke-width="0.8" stroke-opacity="0.1"/>`
  );
  // plate shadow + plate
  svgParts.push(
    `<rect x="${PLATE.x + 6}" y="${PLATE.y + 9}" width="${PLATE.w}" height="${PLATE.h}" rx="${PLATE.r}" fill="${INK}" opacity="0.16" filter="url(#soft6)"/>` +
    `<rect x="${PLATE.x}" y="${PLATE.y}" width="${PLATE.w}" height="${PLATE.h}" rx="${PLATE.r}" fill="#fbf6e9" stroke="${INK}" stroke-width="1.6" stroke-opacity="0.75"/>`
  );
  // clipped map content
  svgParts.push(
    `<g clip-path="url(#plotClip)">` +
    mapBase() +
    forestFill +
    scatter +
    clearingDraw +
    waterDraw +
    districtDraw +
    drawPaths() +
    ridgeDraw +
    drawPeaks() +
    drawBarriers() +
    `</g>`
  );
  // labels over the plate (unclipped so long titles are never cut)
  svgParts.push(labAreas + labPeaks + labOcean + marks);
  // plot frame + ticks
  svgParts.push(
    `<rect x="${PLOT.x}" y="${PLOT.y}" width="${PLOT.size}" height="${PLOT.size}" fill="none" stroke="${INK}" stroke-width="1.8" stroke-opacity="0.8"/>` +
    ticks()
  );
  // sidebar + footer
  svgParts.push(sidebar());
  svgParts.push(footer());
  svgParts.push(`</svg>`);
  return svgParts.join("\n");
}

/* ------------------------------------------------------------------ */
try {
  const svg = build().replace(/[ \t]+$/gm, "");
  fs.writeFileSync(OUT_PATH, svg, "utf8");
  const bytes = Buffer.byteLength(svg, "utf8");
  console.log(
    `Wrote ${path.relative(ROOT, OUT_PATH)} (${(bytes / 1024).toFixed(1)} KiB, ${data.areas.length} areas, ${data.peaks.length} peaks, ${data.paths.length} paths, ${data.markers.filter((m) => layerDefault(m.layer) && m.kind !== "forage").length} markers drawn)`
  );
} catch (e) {
  console.error(`build-world-map: ${e.message}`);
  process.exit(1);
}
