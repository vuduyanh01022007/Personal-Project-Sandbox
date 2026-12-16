#!/usr/bin/env node
/*
 * build-figma-decals.mjs - Saltpine Cove Figma decal & decoration kit.
 *
 * Generates a standalone vector design sheet plus individual SVG decals that
 * can be imported or pasted into Figma Desktop as editable vectors. No npm
 * dependencies are used. The same palette and motifs are mirrored by the
 * as an editable vector companion to the procedural in-game decorations.
 *
 * Regenerate with:  node scripts/build-figma-decals.mjs
 */
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const OUT_DIR = path.join(ROOT, "Figma");
const DECAL_DIR = path.join(OUT_DIR, "decals");

const C = {
  cream: "#F7F1E4",
  paper: "#FFFDF7",
  sand: "#E8DCC7",
  sage: "#799670",
  sageDark: "#526B4C",
  pine: "#2F5D46",
  pineLight: "#4F8060",
  teal: "#346E6C",
  tealLight: "#5E9A97",
  gold: "#C39E48",
  goldLight: "#E7C978",
  coral: "#D9624F",
  blush: "#EFA9B6",
  bark: "#654C36",
  barkDark: "#453224",
  charcoal: "#3A3832",
  sky: "#8FBFE0",
};

const FONT_DISPLAY = "Georgia, 'Times New Roman', serif";
const FONT_UI = "'Trebuchet MS', 'Segoe UI', Arial, sans-serif";

function pineTree(x, y, s, fill = C.pine) {
  return `<g transform="translate(${x} ${y}) scale(${s})">
    <rect x="-7" y="68" width="14" height="34" rx="6" fill="${C.bark}"/>
    <path d="M0 0 L-42 46 L-25 46 L-56 86 L-32 86 L-66 128 L66 128 L32 86 L56 86 L25 46 L42 46 Z" fill="${fill}"/>
    <path d="M0 10 L-28 43 L-11 43 L-38 78 L-18 78 L-44 112 L0 112 Z" fill="${C.pineLight}" opacity="0.55"/>
  </g>`;
}

function waveBand(x, y, w, color = C.teal, stroke = 7, rows = 3, opacity = 0.9) {
  let out = `<g fill="none" stroke="${color}" stroke-width="${stroke}" stroke-linecap="round" opacity="${opacity}">`;
  for (let row = 0; row < rows; row++) {
    let d = `M ${x} ${y + row * 20}`;
    const step = 34;
    for (let i = 0; i < Math.ceil(w / step); i++) {
      const sx = x + i * step;
      d += ` Q ${sx + step * 0.25} ${y + row * 20 - 11}, ${sx + step * 0.5} ${y + row * 20} T ${sx + step} ${y + row * 20}`;
    }
    out += `<path d="${d}"/>`;
  }
  return out + `</g>`;
}

function sunRays(cx, cy, r, color = C.gold) {
  let out = `<g stroke="${color}" stroke-width="7" stroke-linecap="round">`;
  for (let i = 0; i < 12; i++) {
    const a = (i / 12) * Math.PI * 2;
    out += `<line x1="${cx + Math.cos(a) * (r + 14).toFixed(1)}" y1="${cy + Math.sin(a) * (r + 14).toFixed(1)}" x2="${cx + Math.cos(a) * (r + 32).toFixed(1)}" y2="${cy + Math.sin(a) * (r + 32).toFixed(1)}"/>`;
  }
  return out + `</g>`;
}

function scallopTrim(x, y, w, h, stripe, base = C.cream) {
  const count = 10;
  const sw = w / count;
  let out = `<rect x="${x}" y="${y}" width="${w}" height="${h}" fill="${base}"/>`;
  for (let i = 0; i < count; i++) {
    out += `<rect x="${x + i * sw}" y="${y}" width="${sw}" height="${h * 0.58}" fill="${stripe}"/>`;
    out += `<path d="M ${x + i * sw} ${y + h * 0.58} A ${sw / 2} ${h * 0.5} 0 0 0 ${x + (i + 1) * sw} ${y + h * 0.58} Z" fill="${stripe}"/>`;
  }
  return out;
}

function compassHomeBadge(x, y, s) {
  return `<g transform="translate(${x} ${y}) scale(${s})">
    <circle cx="0" cy="0" r="190" fill="${C.paper}" stroke="${C.bark}" stroke-width="16"/>
    <circle cx="0" cy="0" r="158" fill="${C.sage}" opacity="0.22"/>
    <circle cx="0" cy="0" r="158" fill="none" stroke="${C.gold}" stroke-width="6" stroke-dasharray="10 12"/>
    ${sunRays(0, -60, 46, C.gold)}
    <circle cx="0" cy="-60" r="44" fill="${C.goldLight}"/>
    ${pineTree(0, -70, 1.2)}
    ${waveBand(-112, 102, 224, C.teal, 8, 2)}
    <path d="M -142 128 Q 0 188 142 128 L 128 180 Q 0 230 -128 180 Z" fill="${C.coral}"/>
    <text x="0" y="172" text-anchor="middle" font-family="${FONT_UI}" font-weight="700" font-size="28" letter-spacing="4" fill="${C.cream}">SALT PINE COVE</text>
    <text x="0" y="-148" text-anchor="middle" font-family="${FONT_DISPLAY}" font-style="italic" font-size="22" fill="${C.bark}">seaside homestead</text>
  </g>`;
}

function awningStripe(x, y, w, h) {
  const count = 14;
  const sw = w / count;
  let out = `<g transform="translate(${x} ${y})">
    <rect x="0" y="0" width="${w}" height="${h}" rx="16" fill="${C.cream}"/>
    <clipPath id="awnClip"><rect x="0" y="0" width="${w}" height="${h}" rx="16"/></clipPath>
    <g clip-path="url(#awnClip)">`;
  for (let i = 0; i < count; i += 2) {
    out += `<rect x="${i * sw}" y="0" width="${sw}" height="${h}" fill="${C.teal}"/>`;
  }
  out += `</g>${scallopTrim(0, h - 54, w, 54, C.teal, C.cream)}
    <line x1="0" y1="${h - 55}" x2="${w}" y2="${h - 55}" stroke="${C.gold}" stroke-width="5"/>
  </g>`;
  return out;
}

function bunting(x, y, w) {
  const colors = [C.teal, C.gold, C.coral, C.sage, C.blush, C.cream];
  let out = `<g transform="translate(${x} ${y})">
    <path d="M 0 34 Q ${w / 2} 100 ${w} 26" fill="none" stroke="${C.bark}" stroke-width="7" stroke-linecap="round"/>`;
  const count = 12;
  for (let i = 0; i < count; i++) {
    const t = (i + 0.5) / count;
    const px = w * t;
    const py = 34 * (1 - t) * (1 - t) + 2 * 100 * t * (1 - t) + 26 * t * t;
    const angle = ((i % 2 === 0 ? 1 : -1) * 6).toFixed(1);
    out += `<path d="M ${px - 26} ${py - 2} L ${px + 26} ${py - 2} L ${px} ${py + 56} Z" fill="${colors[i % colors.length]}" stroke="${C.cream}" stroke-width="3" transform="rotate(${angle} ${px} ${py})"/>`;
  }
  return out + `</g>`;
}

function signPanel({ w, h, title, subtitle, accent, icon }) {
  return `<g>
    <rect x="0" y="0" width="${w}" height="${h}" rx="28" fill="${C.barkDark}" opacity="0.35" transform="translate(0 12)"/>
    <rect x="0" y="0" width="${w}" height="${h}" rx="28" fill="${C.bark}"/>
    <rect x="14" y="14" width="${w - 28}" height="${h - 28}" rx="20" fill="${C.cream}"/>
    <rect x="14" y="14" width="${w - 28}" height="14" rx="7" fill="${accent}"/>
    <rect x="14" y="${h - 28}" width="${w - 28}" height="14" rx="7" fill="${accent}" opacity="0.9"/>
    <circle cx="${86}" cy="${h / 2}" r="48" fill="${accent}" opacity="0.18"/>
    ${icon(86, h / 2)}
    <text x="${w / 2 + 56}" y="${h * 0.5 - 12}" text-anchor="middle" font-family="${FONT_DISPLAY}" font-weight="700" font-size="${Math.round(h * 0.23)}" letter-spacing="3" fill="${C.charcoal}">${title}</text>
    <text x="${w / 2 + 56}" y="${h * 0.5 + 38}" text-anchor="middle" font-family="${FONT_UI}" font-weight="700" font-size="${Math.round(h * 0.105)}" letter-spacing="4" fill="${accent}">${subtitle}</text>
    <path d="M ${w - 72} ${h / 2 - 26} L ${w - 40} ${h / 2} L ${w - 72} ${h / 2 + 26}" fill="none" stroke="${C.bark}" stroke-width="9" stroke-linecap="round" stroke-linejoin="round"/>
  </g>`;
}

function pineIcon(cx, cy) {
  return `${pineTree(cx - 2, cy - 42, 0.33, C.pine)}`;
}

function bikeIcon(cx, cy) {
  return `<g transform="translate(${cx - 44} ${cy - 34})" fill="none" stroke="${C.teal}" stroke-width="8" stroke-linecap="round" stroke-linejoin="round">
    <circle cx="18" cy="50" r="25"/>
    <circle cx="72" cy="50" r="25"/>
    <path d="M 18 50 L 40 20 L 64 20 L 50 50 Z M 40 20 L 44 50 L 66 50 M 60 12 L 70 12"/>
    <circle cx="45" cy="50" r="6" fill="${C.teal}" stroke="none"/>
  </g>`;
}

function crateStamps() {
  const cells = [
    { x: 0, label: "APPLES", color: C.coral, draw: `<path d="M 0 18 C -34 0 -46 -36 -22 -52 C -8 -60 0 -46 0 -36 C 0 -46 8 -60 22 -52 C 46 -36 34 0 0 18 Z M 0 -36 C 0 -52 10 -62 18 -64" fill="${C.coral}" stroke="${C.coral}" stroke-width="4"/>` },
    { x: 1, label: "LEAF", color: C.sageDark, draw: `<path d="M -38 34 C -42 -22 6 -52 42 -44 C 42 -2 14 46 -38 34 Z M -32 28 Q 0 2 26 -28" fill="${C.sage}" stroke="${C.sageDark}" stroke-width="6" stroke-linecap="round"/>` },
    { x: 2, label: "FRESH FISH", color: C.teal, draw: `<path d="M -46 0 C -20 -30 18 -30 38 0 C 18 30 -20 30 -46 0 Z M 36 0 L 60 -26 L 58 0 L 62 26 Z" fill="${C.tealLight}" stroke="${C.teal}" stroke-width="6" stroke-linejoin="round"/><circle cx="-22" cy="-6" r="5" fill="${C.cream}"/>` },
    { x: 3, label: "SUNRISE", color: C.gold, draw: `${sunRays(0, 4, 26, C.gold)}<circle cx="0" cy="4" r="26" fill="${C.goldLight}"/>${waveBand(-46, 30, 92, C.teal, 6, 2)}` },
  ];
  let out = `<g>`;
  cells.forEach((cell, i) => {
    const cx = 100 + cell.x * 200;
    out += `<g transform="translate(${cx} 120)">
      <circle cx="0" cy="0" r="86" fill="${C.paper}" stroke="${cell.color}" stroke-width="9"/>
      <circle cx="0" cy="0" r="72" fill="none" stroke="${cell.color}" stroke-width="3" stroke-dasharray="8 9" opacity="0.7"/>
      <g transform="translate(0 -10) scale(0.85)">${cell.draw}</g>
      <text x="0" y="112" text-anchor="middle" font-family="${FONT_UI}" font-weight="700" font-size="20" letter-spacing="3" fill="${C.bark}">${cell.label}</text>
    </g>`;
  });
  return out + `</g>`;
}

function tilePatterns() {
  let out = `<g>
    <rect x="0" y="0" width="380" height="160" rx="18" fill="${C.paper}" stroke="${C.sand}" stroke-width="4"/>
    ${waveBand(26, 52, 328, C.teal, 7, 3, 0.85)}
    <text x="190" y="140" text-anchor="middle" font-family="${FONT_UI}" font-size="17" letter-spacing="3" fill="${C.bark}">WAVE BORDER TRIM</text>
    <g transform="translate(430 0)">
      <rect x="0" y="0" width="380" height="160" rx="18" fill="${C.paper}" stroke="${C.sand}" stroke-width="4"/>
      ${Array.from({ length: 12 }).map((_, i) => `<g transform="translate(${28 + (i % 6) * 64} ${46 + Math.floor(i / 6) * 50}) scale(0.24)">${pineTree(0, 0)}</g>`).join("")}
      <text x="190" y="140" text-anchor="middle" font-family="${FONT_UI}" font-size="17" letter-spacing="3" fill="${C.bark}">HEARTWOOD GROVE REPEAT</text>
    </g>
  </g>`;
  return out;
}

function flowerBox() {
  let out = `<g>
    <rect x="20" y="180" width="440" height="86" rx="14" fill="${C.bark}"/>
    <rect x="20" y="180" width="440" height="20" rx="10" fill="${C.barkDark}" opacity="0.5"/>
    <rect x="46" y="202" width="388" height="48" rx="10" fill="${C.gold}" opacity="0.28"/>
    ${[0, 1, 2, 3, 4].map((i) => {
      const fx = 70 + i * 84;
      const col = [C.coral, C.gold, C.blush, C.sage, C.teal][i];
      return `<path d="M ${fx} 180 Q ${fx - 10} 120 ${fx - 4} 78" fill="none" stroke="${C.sageDark}" stroke-width="8" stroke-linecap="round"/>
        <ellipse cx="${fx - 22}" cy="132" rx="22" ry="10" transform="rotate(-28 ${fx - 22} 132)" fill="${C.sage}"/>
        <ellipse cx="${fx + 22}" cy="112" rx="22" ry="10" transform="rotate(28 ${fx + 22} 112)" fill="${C.pineLight}"/>
        <g transform="translate(${fx} 72)">
          ${[0, 60, 120, 180, 240, 300].map((a) => `<ellipse cx="0" cy="-20" rx="13" ry="22" fill="${col}" transform="rotate(${a})"/>`).join("")}
          <circle cx="0" cy="0" r="12" fill="${C.goldLight}"/>
        </g>`;
    }).join("")}
    <text x="240" y="308" text-anchor="middle" font-family="${FONT_UI}" font-weight="700" font-size="20" letter-spacing="4" fill="${C.bark}">MARKET FLOWER BOX MOTIF</text>
  </g>`;
  return out;
}

function panelFrame(x, y, w, h, num, title, note) {
  return `<g transform="translate(${x} ${y})">
    <rect x="0" y="0" width="${w}" height="${h}" rx="24" fill="${C.paper}" stroke="${C.sand}" stroke-width="5"/>
    <rect x="0" y="0" width="${w}" height="58" rx="24" fill="${C.cream}"/>
    <rect x="0" y="42" width="${w}" height="16" fill="${C.cream}"/>
    <circle cx="36" cy="29" r="18" fill="${C.pine}"/>
    <text x="36" y="35" text-anchor="middle" font-family="${FONT_UI}" font-weight="700" font-size="18" fill="${C.cream}">${num}</text>
    <text x="66" y="35" font-family="${FONT_UI}" font-weight="700" font-size="22" letter-spacing="2" fill="${C.charcoal}">${title}</text>
    <text x="${w - 22}" y="${h - 18}" text-anchor="end" font-family="${FONT_UI}" font-size="15" fill="${C.muted || "#847C6E"}">${note}</text>
  </g>`;
}

function header(w) {
  return `<g transform="translate(56 46)">
    <rect x="0" y="0" width="10" height="74" rx="5" fill="${C.teal}"/>
    <text x="30" y="34" font-family="${FONT_DISPLAY}" font-weight="700" font-size="42" letter-spacing="2" fill="${C.charcoal}">SALT PINE COVE</text>
    <text x="32" y="68" font-family="${FONT_UI}" font-weight="700" font-size="19" letter-spacing="5" fill="${C.teal}">DECAL &amp; DECORATION KIT · VOL. 01</text>
    <text x="${w - 112}" y="34" text-anchor="end" font-family="${FONT_UI}" font-size="17" letter-spacing="2" fill="${C.charcoal}">Timber · Pine · Market · Coast</text>
    <text x="${w - 112}" y="64" text-anchor="end" font-family="${FONT_UI}" font-size="15" fill="#847C6E">Editable vector source for Figma - decals, signage and decor</text>
  </g>`;
}

function poster() {
  const W = 1800, H = 1200;
  const parts = [];
  parts.push(`<svg xmlns="http://www.w3.org/2000/svg" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}" role="img" aria-label="Saltpine Cove decal and decoration kit">`);
  parts.push(`<rect width="${W}" height="${H}" fill="${C.cream}"/>`);
  parts.push(`<rect x="22" y="22" width="${W - 44}" height="${H - 44}" rx="30" fill="none" stroke="${C.sand}" stroke-width="3" stroke-dasharray="14 12"/>`);
  parts.push(header(W));

  // Panel 1: Cove crest
  parts.push(panelFrame(56, 142, 520, 520, "01", "COVE CREST", "saltpine-cove-crest.svg"));
  parts.push(compassHomeBadge(316, 396, 1.08));

  // Panel 2: Awning
  parts.push(panelFrame(604, 142, 620, 300, "02", "MARKET AWNING", "market-awning-stripe.svg"));
  parts.push(awningStripe(628, 220, 572, 178));
  parts.push(`<text x="914" y="418" text-anchor="middle" font-family="${FONT_UI}" font-size="15" fill="#847C6E">teal + cream stripes · gold piping · scalloped valance</text>`);

  // Panel 3: Bunting
  parts.push(panelFrame(1252, 142, 492, 300, "03", "GATE BUNTING", "bunting-flags.svg"));
  parts.push(bunting(1272, 218, 452));

  // Panel 4: Sign templates
  parts.push(panelFrame(56, 690, 810, 432, "04", "WAYFINDING BOARDS", "sign-heartwood-forest.svg · sign-cove-bike.svg"));
  parts.push(`<g transform="translate(84 760)">${signPanel({ w: 752, h: 146, title: "HEARTWOOD FOREST", subtitle: "CHOP · CRAFT · EXPLORE", accent: C.pine, icon: pineIcon })}</g>`);
  parts.push(`<g transform="translate(84 932)">${signPanel({ w: 752, h: 146, title: "COVE BIKE", subtitle: "RIDE THE TRAILS", accent: C.teal, icon: bikeIcon })}</g>`);

  // Panel 5: Stamps
  parts.push(panelFrame(894, 690, 850, 432, "05", "CRATE &amp; BASKET STAMPS", "crate-stamps.svg"));
  parts.push(`<g transform="translate(914 742) scale(0.95)">${crateStamps()}</g>`);

  // Panel 6: Patterns + flower box
  parts.push(panelFrame(56, 1150 - 10, 1688, 52, "06", "FLOWER BOX MOTIF · WAVE BORDER · GROVE REPEAT", "flower-box-motif.svg")); // footer strip intentionally out of panel flow
  parts.pop(); // keep canvas tidy: patterns are shown in the lower note strip instead
  parts.push(`<g transform="translate(56 1138)">
    <text x="0" y="26" font-family="${FONT_UI}" font-weight="700" font-size="16" letter-spacing="3" fill="${C.bark}">PALETTE</text>`);
  const swatches = [C.cream, C.sage, C.pine, C.teal, C.gold, C.coral, C.bark, C.charcoal];
  swatches.forEach((col, i) => {
    parts.push(`<rect x="${110 + i * 150}" y="4" width="132" height="30" rx="15" fill="${col}" stroke="${C.sand}" stroke-width="2"/><text x="${176 + i * 150}" y="52" text-anchor="middle" font-family="${FONT_UI}" font-size="13" fill="#847C6E">${col}</text>`);
  });
  parts.push(`<text x="1688" y="26" text-anchor="end" font-family="${FONT_UI}" font-size="15" fill="#847C6E">Also in decals/: flower-box-motif.svg · wave-border.svg · heartwood-repeat.svg</text>
  </g>`);
  parts.push(`</svg>`);
  return parts.join("\n").replace(/[ \t]+$/gm, "");
}

function individualDecals() {
  const svgWrap = (w, h, label, body) =>
    `<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}" role="img" aria-label="${label}">\n${body}\n</svg>\n`;

  const decals = {
    "saltpine-cove-crest.svg": svgWrap(512, 512, "Saltpine Cove crest", compassHomeBadge(256, 250, 1.0)),
    "market-awning-stripe.svg": svgWrap(1024, 512, "Market awning stripe", `<g transform="translate(24 92)">${awningStripe(0, 0, 976, 300)}</g>`),
    "sign-heartwood-forest.svg": svgWrap(1024, 320, "Heartwood Forest signboard", `<g transform="translate(18 32)">${signPanel({ w: 988, h: 256, title: "HEARTWOOD FOREST", subtitle: "CHOP · CRAFT · EXPLORE", accent: C.pine, icon: pineIcon })}</g>`),
    "sign-cove-bike.svg": svgWrap(1024, 320, "Cove Bike signboard", `<g transform="translate(18 32)">${signPanel({ w: 988, h: 256, title: "COVE BIKE", subtitle: "RIDE THE TRAILS", accent: C.teal, icon: bikeIcon })}</g>`),
    "bunting-flags.svg": svgWrap(1024, 512, "Bunting flags", `<g transform="translate(24 120)">${bunting(0, 0, 976)}</g>`),
    "crate-stamps.svg": svgWrap(1024, 512, "Crate and basket stamps", `<g transform="translate(16 90) scale(1.25)">${crateStamps()}</g>`),
    "flower-box-motif.svg": svgWrap(512, 384, "Market flower box motif", flowerBox()),
    "wave-border.svg": svgWrap(512, 256, "Wave border trim", `${waveBand(28, 86, 456, C.teal, 9, 4, 0.9)}`),
    "heartwood-repeat.svg": svgWrap(512, 256, "Heartwood Grove repeat pattern", `${Array.from({ length: 12 }).map((_, i) => `<g transform="translate(${46 + (i % 6) * 78} ${70 + Math.floor(i / 6) * 98}) scale(0.55)">${pineTree(0, 0)}</g>`).join("")}`),
  };
  return decals;
}

fs.mkdirSync(DECAL_DIR, { recursive: true });
const sheet = poster();
fs.writeFileSync(path.join(OUT_DIR, "saltpine-cove-decal-kit.svg"), sheet, "utf8");
let count = 0;
for (const [name, content] of Object.entries(individualDecals())) {
  fs.writeFileSync(path.join(DECAL_DIR, name), content.replace(/[ \t]+$/gm, ""), "utf8");
  count++;
}
console.log(`Wrote Figma/saltpine-cove-decal-kit.svg (${(Buffer.byteLength(sheet) / 1024).toFixed(1)} KiB) and ${count} decals in Figma/decals/`);
