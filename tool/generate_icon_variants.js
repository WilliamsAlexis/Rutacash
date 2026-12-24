/*
 * Generador de los íconos alternativos de Rutacash (sin dependencias: solo Node.js).
 *
 *   node tool/generate_icon_variants.js
 *
 * Por cada variante crea:
 *   - android/app/src/main/res/mipmap-*dpi/ic_launcher_<id>.png      (Android antiguo)
 *   - android/app/src/main/res/drawable-nodpi/ic_bg_<id>.png / ic_fg_<id>.png  (ícono adaptativo)
 *   - android/app/src/main/res/mipmap-anydpi-v26/ic_launcher_<id>.xml
 *   - assets/icons/<id>.png                                          (vista previa dentro de la app)
 *   - tool/arte/iconos_manifest.xml                                  (bloques <activity-alias> para el manifest)
 *
 * Diseños 100% originales: moneda "S/", moto, ubicación y velocímetro; en colores oscuros y claros.
 */
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');

const RAIZ = path.join(__dirname, '..');
const RES = path.join(RAIZ, 'android', 'app', 'src', 'main', 'res');
const PREV = path.join(RAIZ, 'assets', 'icons');
fs.mkdirSync(PREV, { recursive: true });

// ── Paletas ────────────────────────────────────────────────
// a→b: degradado del dibujo. bg: degradado del fondo. claro: fondo claro.
const P = {
  neon: { a: [0, 229, 255], b: [139, 92, 246], bg: [[20, 30, 72], [4, 6, 15]] },
  fuego: { a: [255, 170, 40], b: [255, 52, 90], bg: [[70, 24, 20], [14, 5, 6]] },
  esmeralda: { a: [120, 255, 120], b: [0, 200, 160], bg: [[10, 58, 40], [3, 14, 10]] },
  oro: { a: [255, 226, 90], b: [255, 140, 20], bg: [[52, 38, 14], [10, 8, 4]] },
  fucsia: { a: [255, 80, 200], b: [140, 90, 255], bg: [[48, 16, 70], [9, 4, 18]] },
  lima: { a: [210, 255, 60], b: [40, 210, 120], bg: [[22, 44, 16], [5, 12, 5]] },
  rojo: { a: [255, 60, 80], b: [255, 140, 60], bg: [[255, 255, 255], [255, 232, 226]], claro: true },
  azul: { a: [90, 170, 255], b: [0, 229, 255], bg: [[16, 36, 90], [3, 7, 22]] },
  cianClaro: { a: [0, 150, 190], b: [90, 70, 220], bg: [[255, 255, 255], [220, 246, 255]], claro: true },
  rosa: { a: [255, 100, 210], b: [170, 90, 255], bg: [[58, 16, 60], [12, 4, 16]] },
  violeta: { a: [190, 140, 255], b: [100, 110, 255], bg: [[34, 18, 80], [7, 4, 20]] },
  turquesa: { a: [40, 240, 210], b: [0, 160, 255], bg: [[6, 50, 56], [2, 12, 16]] },
  verdeClaro: { a: [0, 170, 110], b: [0, 120, 200], bg: [[255, 255, 255], [224, 250, 238]], claro: true },
  rosaClaro: { a: [230, 40, 150], b: [130, 70, 230], bg: [[255, 255, 255], [255, 232, 246]], claro: true },
  naranjaClaro: { a: [255, 120, 20], b: [230, 40, 90], bg: [[255, 255, 255], [255, 238, 220]], claro: true },
};

// ── Geometría ──────────────────────────────────────────────
const rad = (g) => (g * Math.PI) / 180;
function arco(cx, cy, r, a0, a1, n = 60) {
  const pts = [];
  for (let i = 0; i <= n; i++) {
    const a = rad(a0 + ((a1 - a0) * i) / n);
    pts.push([cx + r * Math.cos(a), cy + r * Math.sin(a)]);
  }
  return pts;
}
function bezier(p0, p1, p2, p3, n = 60) {
  const pts = [];
  for (let i = 0; i <= n; i++) {
    const t = i / n, u = 1 - t;
    pts.push([
      u * u * u * p0[0] + 3 * u * u * t * p1[0] + 3 * u * t * t * p2[0] + t * t * t * p3[0],
      u * u * u * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t * t * t * p3[1],
    ]);
  }
  return pts;
}
const mover = (pts, f) => pts.map(([x, y]) => f(x, y));
function distSeg(px, py, a, b) {
  const vx = b[0] - a[0], vy = b[1] - a[1];
  const l2 = vx * vx + vy * vy || 1e-9;
  const t = Math.max(0, Math.min(1, ((px - a[0]) * vx + (py - a[1]) * vy) / l2));
  return Math.hypot(px - (a[0] + t * vx), py - (a[1] + t * vy));
}
function distPoly(px, py, pts) {
  let d = Infinity;
  for (let i = 0; i < pts.length - 1; i++) d = Math.min(d, distSeg(px, py, pts[i], pts[i + 1]));
  return d;
}

// "S/" (misma construcción del ícono principal)
const S_X = 0.465, S_R = 0.07;
const S0 = [...arco(S_X, 0.35, S_R, -30, -270), ...arco(S_X, 0.49, S_R, -90, 150).slice(1)];
const BARRA0 = [[0.552, 0.575], [0.628, 0.265]];

// ── Diseños: devuelven trazos {d(X,Y), w, glow} y rellenos ─
function disenoMoneda() {
  const COIN = { x: 0.5, y: 0.45, r: 0.27 };
  const dy = 0.03; // desplaza el dibujo original (centrado en y=.42) un poco hacia abajo
  const S = mover(S0, (x, y) => [x, y + dy]);
  const B = mover(BARRA0, (x, y) => [x, y + dy]);
  const ruta = bezier([0.2, 0.86], [0.36, 0.76], [0.58, 0.94], [0.8, 0.82]);
  return {
    relleno: { x: COIN.x, y: COIN.y, r: COIN.r },
    trazos: [
      { d: (X, Y) => Math.abs(Math.hypot(X - COIN.x, Y - COIN.y) - COIN.r), w: 0.034, glow: 0 },
      { d: (X, Y) => Math.min(distPoly(X, Y, S), distPoly(X, Y, B)), w: 0.048, glow: 0.55, nucleo: true },
      { d: (X, Y) => distPoly(X, Y, ruta), w: 0.022, glow: 0.5 },
    ],
    destello: { x: 0.8, y: 0.82, r: 0.06 },
  };
}
function disenoMoto() {
  const rr = { x: 0.27, y: 0.64 }, fr = { x: 0.73, y: 0.64 }, R = 0.14;
  const cuerpo = [[0.27, 0.64], [0.4, 0.46], [0.6, 0.46], [0.53, 0.64], [0.27, 0.64]];
  const horquilla = [[0.73, 0.64], [0.665, 0.31], [0.74, 0.28]];
  const union = [[0.6, 0.46], [0.69, 0.46]];
  const asiento = bezier([0.3, 0.435], [0.38, 0.4], [0.48, 0.4], [0.58, 0.435], 30);
  const piso = [[0.1, 0.8], [0.9, 0.8]];
  const vel = [[[0.06, 0.5], [0.15, 0.5]], [[0.04, 0.6], [0.14, 0.6]], [[0.07, 0.7], [0.15, 0.7]]];
  return {
    trazos: [
      { d: (X, Y) => Math.abs(Math.hypot(X - rr.x, Y - rr.y) - R), w: 0.04, glow: 0.5 },
      { d: (X, Y) => Math.abs(Math.hypot(X - fr.x, Y - fr.y) - R), w: 0.04, glow: 0.5 },
      { d: (X, Y) => Math.min(distPoly(X, Y, cuerpo), distPoly(X, Y, horquilla), distPoly(X, Y, union)), w: 0.04, glow: 0.55, nucleo: true },
      { d: (X, Y) => distPoly(X, Y, asiento), w: 0.05, glow: 0.4 },
      { d: (X, Y) => distPoly(X, Y, piso), w: 0.018, glow: 0.3 },
      { d: (X, Y) => Math.min(...vel.map((v) => distPoly(X, Y, v))), w: 0.02, glow: 0.3 },
    ],
    destello: { x: 0.84, y: 0.2, r: 0.05 },
  };
}
function disenoUbicacion() {
  const C = { x: 0.5, y: 0.4 }, r = 0.26, T = [0.5, 0.86];
  const alfa = (Math.acos(r / (T[1] - C.y)) * 180) / Math.PI; // ángulo de tangencia
  const gota = [...arco(C.x, C.y, r, 90 + alfa, 450 - alfa, 90), T, [C.x + r * Math.cos(rad(90 + alfa)), C.y + r * Math.sin(rad(90 + alfa))]];
  const k = 0.66;
  const tr = (x, y) => [C.x + (x - 0.5) * k, C.y + (y - 0.42) * k];
  const S = mover(S0, tr), B = mover(BARRA0, tr);
  return {
    relleno: { x: C.x, y: C.y, r: r - 0.005 },
    trazos: [
      { d: (X, Y) => distPoly(X, Y, gota), w: 0.045, glow: 0.55 },
      { d: (X, Y) => Math.min(distPoly(X, Y, S), distPoly(X, Y, B)), w: 0.04, glow: 0.5, nucleo: true },
      { d: (X, Y) => Math.abs(Math.hypot(X - 0.5, (Y - 0.9) * 2.4) - 0.17), w: 0.016, glow: 0.3 },
    ],
    destello: { x: 0.8, y: 0.17, r: 0.05 },
  };
}
function disenoVelocimetro() {
  const C = { x: 0.5, y: 0.56 }, R = 0.33;
  const marco = arco(C.x, C.y, R, 150, 390, 90);
  const marcas = [];
  for (let i = 0; i <= 8; i++) {
    const a = rad(150 + (240 * i) / 8);
    marcas.push([[C.x + (R - 0.07) * Math.cos(a), C.y + (R - 0.07) * Math.sin(a)], [C.x + (R - 0.02) * Math.cos(a), C.y + (R - 0.02) * Math.sin(a)]]);
  }
  const aguja = [[C.x, C.y], [C.x + 0.24 * Math.cos(rad(310)), C.y + 0.24 * Math.sin(rad(310))]];
  return {
    relleno: { x: C.x, y: C.y, r: R },
    trazos: [
      { d: (X, Y) => distPoly(X, Y, marco), w: 0.04, glow: 0.5 },
      { d: (X, Y) => Math.min(...marcas.map((m) => distPoly(X, Y, m))), w: 0.02, glow: 0.2 },
      { d: (X, Y) => distPoly(X, Y, aguja), w: 0.034, glow: 0.6, nucleo: true },
      { d: (X, Y) => Math.abs(Math.hypot(X - C.x, Y - C.y) - 0.045), w: 0.03, glow: 0.4 },
      { d: (X, Y) => distSeg(X, Y, [0.36, 0.84], [0.64, 0.84]), w: 0.03, glow: 0.4 },
    ],
    destello: { x: 0.82, y: 0.2, r: 0.05 },
  };
}

function disenoRayo() {
  const C = { x: 0.5, y: 0.5, r: 0.34 };
  const rayo = [[0.56, 0.2], [0.34, 0.54], [0.49, 0.54], [0.43, 0.8], [0.68, 0.45], [0.52, 0.45], [0.56, 0.2]];
  return {
    relleno: { x: C.x, y: C.y, r: C.r },
    trazos: [
      { d: (X, Y) => Math.abs(Math.hypot(X - C.x, Y - C.y) - C.r), w: 0.034, glow: 0.45 },
      { d: (X, Y) => distPoly(X, Y, rayo), w: 0.046, glow: 0.6, nucleo: true },
    ],
    destello: { x: 0.8, y: 0.2, r: 0.05 },
  };
}
function disenoEstrella() {
  const C = { x: 0.5, y: 0.52 }, R = 0.31, r = 0.13;
  const est = [];
  for (let i = 0; i <= 10; i++) {
    const rr = i % 2 === 0 ? R : r, a = rad(-90 + 36 * i);
    est.push([C.x + rr * Math.cos(a), C.y + rr * Math.sin(a)]);
  }
  const aro = 0.38;
  return {
    relleno: { x: C.x, y: C.y, r: aro },
    trazos: [
      { d: (X, Y) => Math.abs(Math.hypot(X - C.x, Y - C.y) - aro), w: 0.03, glow: 0.4 },
      { d: (X, Y) => distPoly(X, Y, est), w: 0.046, glow: 0.6, nucleo: true },
      { d: (X, Y) => Math.hypot(X - C.x, Y - C.y), w: 0.03, glow: 0.4 },
    ],
    destello: { x: 0.82, y: 0.18, r: 0.05 },
  };
}

// ── Variantes: id, nombre, diseño, paleta ──────────────────
const VARIANTES = [
  ['neon', 'Neón clásico', disenoMoneda, P.neon],
  ['fuego', 'Fuego', disenoMoneda, P.fuego],
  ['esmeralda', 'Esmeralda', disenoMoneda, P.esmeralda],
  ['oro', 'Oro', disenoMoneda, P.oro],
  ['moto_cian', 'Moto neón', disenoMoto, P.neon],
  ['moto_fucsia', 'Moto fucsia', disenoMoto, P.fucsia],
  ['ubicacion_lima', 'Ubicación lima', disenoUbicacion, P.lima],
  ['ubicacion_roja', 'Ubicación roja', disenoUbicacion, P.rojo],
  ['velocimetro_azul', 'Velocímetro azul', disenoVelocimetro, P.azul],
  ['velocimetro_dorado', 'Velocímetro dorado', disenoVelocimetro, P.oro],
  ['moneda_clara', 'Moneda clara', disenoMoneda, P.cianClaro],
  ['moto_clara', 'Moto clara', disenoMoto, P.naranjaClaro],
  ['moneda_rosa', 'Moneda rosa', disenoMoneda, P.rosa],
  ['moneda_violeta', 'Moneda violeta', disenoMoneda, P.violeta],
  ['moto_turquesa', 'Moto turquesa', disenoMoto, P.turquesa],
  ['moto_dorada', 'Moto dorada', disenoMoto, P.oro],
  ['ubicacion_violeta', 'Ubicación violeta', disenoUbicacion, P.violeta],
  ['ubicacion_turquesa', 'Ubicación turquesa', disenoUbicacion, P.turquesa],
  ['velocimetro_verde', 'Velocímetro verde', disenoVelocimetro, P.esmeralda],
  ['velocimetro_fucsia', 'Velocímetro fucsia', disenoVelocimetro, P.fucsia],
  ['rayo_cian', 'Rayo neón', disenoRayo, P.neon],
  ['rayo_dorado', 'Rayo dorado', disenoRayo, P.oro],
  ['rayo_fucsia', 'Rayo fucsia', disenoRayo, P.fucsia],
  ['estrella_dorada', 'Estrella dorada', disenoEstrella, P.oro],
  ['estrella_neon', 'Estrella neón', disenoEstrella, P.neon],
  ['estrella_fuego', 'Estrella fuego', disenoEstrella, P.fuego],
  ['moneda_verde_clara', 'Moneda verde clara', disenoMoneda, P.verdeClaro],
  ['rayo_rosa_claro', 'Rayo rosa claro', disenoRayo, P.rosaClaro],
];

// ── Color y mezcla ─────────────────────────────────────────
const mix = (a, b, t) => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t];
const clamp01 = (v) => Math.max(0, Math.min(1, v));
function sobre(px, col, a) {
  if (a <= 0) return;
  const oa = px.a + a * (1 - px.a);
  for (let i = 0; i < 3; i++) px.c[i] = (col[i] * a + px.c[i] * px.a * (1 - a)) / oa;
  px.a = oa;
}
function trazo(px, d, grosor, pxs, col, glow, glowAncho) {
  const dd = d - grosor / 2;
  if (glow > 0) sobre(px, col, glow * Math.exp(-Math.max(dd, 0) / glowAncho));
  sobre(px, col, clamp01(0.5 - dd / pxs));
}

/** Renderiza un diseño. modo: 'completo' (con fondo), 'fg' (transparente), 'bg' (solo fondo). */
function render(size, dis, pal, { escala, modo }) {
  const buf = Buffer.alloc(size * size * 4);
  const pxs = 1 / (size * escala);
  const claro = !!pal.claro;
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      const qx = (x + 0.5) / size, qy = (y + 0.5) / size;
      const px = { c: [0, 0, 0], a: 0 };
      if (modo !== 'fg') {
        px.c = mix(pal.bg[0], pal.bg[1], clamp01((qx * 0.4 + qy * 0.9) / 1.3));
        px.a = 1;
      }
      if (modo !== 'bg') {
        const X = (qx - 0.5) / escala + 0.5, Y = (qy - 0.5) / escala + 0.5;
        const col = mix(pal.a, pal.b, clamp01((X - 0.2 + (Y - 0.15)) / 1.0));
        const f = dis.relleno;
        if (f) {
          const dc = Math.hypot(X - f.x, Y - f.y);
          if (dc <= f.r) {
            if (claro) sobre(px, [255, 255, 255], 0.9);
            else sobre(px, [10, 16, 44], 0.88);
            sobre(px, col, (claro ? 0.12 : 0.10) * (1 - dc / f.r));
          }
        }
        const gl = claro ? 0.35 : 1;
        for (const t of dis.trazos) {
          const d = t.d(X, Y);
          trazo(px, d, t.w, pxs, col, t.glow * gl, 0.014);
          if (t.nucleo && !claro && d < 0.012) sobre(px, [255, 255, 255], 0.22 * clamp01(1 - d / 0.012));
        }
        const s = dis.destello;
        if (s) {
          const dx = Math.abs(X - s.x), dy = Math.abs(Y - s.y);
          const k = (Math.sqrt(dx) + Math.sqrt(dy)) / Math.sqrt(s.r);
          const brillo = claro ? mix(pal.a, pal.b, 0.5) : [255, 255, 255];
          sobre(px, brillo, (claro ? 0.25 : 0.5) * Math.exp(-Math.hypot(dx, dy) / 0.03));
          if (k < 1) sobre(px, brillo, clamp01((1 - k) * 6));
        }
      }
      const o = (y * size + x) * 4;
      buf[o] = Math.round(px.c[0]);
      buf[o + 1] = Math.round(px.c[1]);
      buf[o + 2] = Math.round(px.c[2]);
      buf[o + 3] = Math.round(px.a * 255);
    }
  }
  return buf;
}

// ── PNG mínimo ─────────────────────────────────────────────
const crcTabla = (() => {
  const t = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    t[n] = c >>> 0;
  }
  return t;
})();
const crc32 = (b) => {
  let c = 0xffffffff;
  for (const v of b) c = crcTabla[(c ^ v) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
};
function chunk(tipo, datos) {
  const len = Buffer.alloc(4); len.writeUInt32BE(datos.length);
  const td = Buffer.concat([Buffer.from(tipo), datos]);
  const crc = Buffer.alloc(4); crc.writeUInt32BE(crc32(td));
  return Buffer.concat([len, td, crc]);
}
function png(size, rgba) {
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(size, 0); ihdr.writeUInt32BE(size, 4);
  ihdr[8] = 8; ihdr[9] = 6;
  const raw = Buffer.alloc((size * 4 + 1) * size);
  for (let y = 0; y < size; y++) {
    raw[y * (size * 4 + 1)] = 0;
    rgba.copy(raw, y * (size * 4 + 1) + 1, y * size * 4, (y + 1) * size * 4);
  }
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', ihdr), chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]);
}

// ── Salida ─────────────────────────────────────────────────
const DENS = { mdpi: 48, hdpi: 72, xhdpi: 96, xxhdpi: 144, xxxhdpi: 192 };
const w = (ruta, datos) => { fs.mkdirSync(path.dirname(ruta), { recursive: true }); fs.writeFileSync(ruta, datos); };
let manifest = '';
const ids = [];
for (const [id, nombre, fn, pal] of VARIANTES) {
  const dis = fn();
  for (const [d, px] of Object.entries(DENS)) {
    w(path.join(RES, `mipmap-${d}`, `ic_launcher_${id}.png`), png(px, render(px, dis, pal, { escala: 0.95, modo: 'completo' })));
  }
  w(path.join(RES, 'drawable-nodpi', `ic_bg_${id}.png`), png(108, render(108, dis, pal, { escala: 1, modo: 'bg' })));
  w(path.join(RES, 'drawable-nodpi', `ic_fg_${id}.png`), png(432, render(432, dis, pal, { escala: 0.62, modo: 'fg' })));
  w(path.join(RES, 'mipmap-anydpi-v26', `ic_launcher_${id}.xml`),
    `<?xml version="1.0" encoding="utf-8"?>\n<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n  <background android:drawable="@drawable/ic_bg_${id}"/>\n  <foreground android:drawable="@drawable/ic_fg_${id}"/>\n</adaptive-icon>\n`);
  w(path.join(PREV, `${id}.png`), png(256, render(256, dis, pal, { escala: 0.95, modo: 'completo' })));
  manifest += `        <activity-alias\n            android:name=".Icono_${id}"\n            android:targetActivity=".MainActivity"\n            android:enabled="${id === 'neon' ? 'true' : 'false'}"\n            android:exported="true"\n            android:icon="@mipmap/ic_launcher_${id}"\n            android:roundIcon="@mipmap/ic_launcher_${id}"\n            android:label="Rutacash">\n            <intent-filter>\n                <action android:name="android.intent.action.MAIN" />\n                <category android:name="android.intent.category.LAUNCHER" />\n            </intent-filter>\n        </activity-alias>\n`;
  ids.push([id, nombre]);
  console.log('listo', id);
}
w(path.join(__dirname, 'arte', 'iconos_manifest.xml'), manifest);
w(path.join(__dirname, 'arte', 'iconos_ids.txt'), ids.map(([i, n]) => `${i}|${n}`).join('\n') + '\n');
