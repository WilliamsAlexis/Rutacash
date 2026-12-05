/*
 * Generador del ícono de Rutacash (sin dependencias: solo Node.js).
 *
 *   node tool/generate_icons.js
 *
 * Produce:
 *   assets/icon/icon.png  (se usa dentro de la app)
 *   tool/arte/ (solo para generar íconos; no va en el APK):
 *   icon.png             1024x1024  ícono completo (fondo azul oscuro + moneda neón "S/" + ruta con destello)
 *   icon_foreground.png  1024x1024  fondo transparente, dibujo dentro de la zona segura (66%) del ícono adaptativo
 *   icon.svg                         versión vectorial del mismo diseño
 *   icon_background.txt              color de fondo del ícono adaptativo (hex)
 *
 * Diseño 100% original. Coordenadas normalizadas 0..1.
 */
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');

const OUT = path.join(__dirname, '..', 'assets', 'icon');
fs.mkdirSync(OUT, { recursive: true });
const ARTE = path.join(__dirname, 'arte'); // fuentes del ícono (no se empaquetan en la app)
fs.mkdirSync(ARTE, { recursive: true });

const FONDO_ADAPTATIVO = '#0A0E24';
const CIAN = [0, 229, 255];
const VIOLETA = [139, 92, 246];
const COIN = { x: 0.5, y: 0.42, r: 0.27 };
const CENTRO_CONTENIDO = { x: 0.5, y: 0.52 };

// ── Geometría ──────────────────────────────────────────────
const grados = (g) => (g * Math.PI) / 180;

function arco(cx, cy, r, a0, a1, n = 40) {
  const pts = [];
  for (let i = 0; i <= n; i++) {
    const a = grados(a0 + ((a1 - a0) * i) / n);
    pts.push([cx + r * Math.cos(a), cy + r * Math.sin(a)]);
  }
  return pts;
}

// "S" hecha con dos arcos de circunferencia unidos con tangente continua.
const S_X = 0.465, S_R = 0.07;
const S = [
  ...arco(S_X, 0.35, S_R, -30, -270),
  ...arco(S_X, 0.49, S_R, -90, 150).slice(1),
];
const BARRA = [[0.552, 0.575], [0.628, 0.265]]; // la "/" de "S/"

function bezier(p0, p1, p2, p3, n = 80) {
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
const RUTA_P = [[0.2, 0.84], [0.36, 0.74], [0.58, 0.92], [0.8, 0.8]];
const RUTA = bezier(...RUTA_P);
const DESTELLO = { x: 0.8, y: 0.8, r: 0.06 };

function distSeg(px, py, a, b) {
  const vx = b[0] - a[0], vy = b[1] - a[1];
  const t = Math.max(0, Math.min(1, ((px - a[0]) * vx + (py - a[1]) * vy) / (vx * vx + vy * vy)));
  return Math.hypot(px - (a[0] + t * vx), py - (a[1] + t * vy));
}
function distPoly(px, py, pts) {
  let d = Infinity;
  for (let i = 0; i < pts.length - 1; i++) d = Math.min(d, distSeg(px, py, pts[i], pts[i + 1]));
  return d;
}

// ── Color ──────────────────────────────────────────────────
const mix = (a, b, t) => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t];
const clamp01 = (v) => Math.max(0, Math.min(1, v));
const degradado = (px, py) => mix(CIAN, VIOLETA, clamp01((px - 0.2 + (py - 0.15)) / 1.0));

/** Mezcla "over" de un color con alfa sobre el píxel acumulado (RGB no premultiplicado + alfa). */
function sobre(px, col, a) {
  if (a <= 0) return;
  const oa = px.a + a * (1 - px.a);
  for (let i = 0; i < 3; i++) px.c[i] = (col[i] * a + px.c[i] * px.a * (1 - a)) / oa;
  px.a = oa;
}

/** Trazo con borde suave (antialias) y resplandor exterior. */
function trazo(px, d, grosor, pxs, col, glow, glowAncho) {
  const dd = d - grosor / 2;
  if (glow > 0) sobre(px, col, glow * Math.exp(-Math.max(dd, 0) / glowAncho));
  sobre(px, col, clamp01(0.5 - dd / pxs));
}

// ── Render ─────────────────────────────────────────────────
function render(size, { escala, conFondo }) {
  const buf = Buffer.alloc(size * size * 4);
  const pxs = 1 / (size * escala);
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      const qx = (x + 0.5) / size, qy = (y + 0.5) / size;
      const px = { c: [0, 0, 0], a: 0 };
      if (conFondo) {
        // Fondo azul oscuro casi negro con degradado sutil (en coordenadas de pantalla).
        const t = clamp01((qx * 0.4 + qy * 0.9) / 1.3);
        px.c = mix([20, 30, 72], [4, 6, 15], t);
        px.a = 1;
      }
      const X = (qx - 0.5) / escala + CENTRO_CONTENIDO.x;
      const Y = (qy - 0.5) / escala + CENTRO_CONTENIDO.y;
      const col = degradado(X, Y);

      // Moneda: resplandor + cuerpo translúcido + aro neón.
      const dc = Math.hypot(X - COIN.x, Y - COIN.y);
      if (dc > COIN.r) sobre(px, col, 0.35 * Math.exp(-(dc - COIN.r) / 0.045));
      else {
        sobre(px, [10, 16, 44], 0.88);
        sobre(px, col, 0.10 * (1 - dc / COIN.r)); // tinte interior
      }
      trazo(px, Math.abs(dc - COIN.r), 0.034, pxs, col, 0, 1);

      // "S/" con resplandor.
      const dS = Math.min(distPoly(X, Y, S), distPoly(X, Y, BARRA));
      trazo(px, dS, 0.048, pxs, col, 0.55, 0.014);
      if (dS < 0.012) sobre(px, [255, 255, 255], 0.22 * clamp01(1 - dS / 0.012)); // núcleo brillante

      // Línea de ruta curva.
      const dR = distPoly(X, Y, RUTA);
      trazo(px, dR, 0.022, pxs, col, 0.5, 0.016);

      // Destello (estrella de 4 puntas) al final de la ruta.
      const dx = Math.abs(X - DESTELLO.x), dy = Math.abs(Y - DESTELLO.y);
      const f = (Math.sqrt(dx) + Math.sqrt(dy)) / Math.sqrt(DESTELLO.r);
      const halo = Math.exp(-Math.hypot(dx, dy) / 0.03);
      sobre(px, [255, 255, 255], 0.5 * halo);
      if (f < 1) sobre(px, [255, 255, 255], clamp01((1 - f) * 6));

      const o = (y * size + x) * 4;
      buf[o] = Math.round(px.c[0]);
      buf[o + 1] = Math.round(px.c[1]);
      buf[o + 2] = Math.round(px.c[2]);
      buf[o + 3] = Math.round(px.a * 255);
    }
  }
  return buf;
}

// ── Codificador PNG mínimo (RGBA 8 bits) ───────────────────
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
  ihdr[8] = 8; ihdr[9] = 6; // 8 bits, RGBA
  const raw = Buffer.alloc((size * 4 + 1) * size);
  for (let y = 0; y < size; y++) {
    raw[y * (size * 4 + 1)] = 0;
    rgba.copy(raw, y * (size * 4 + 1) + 1, y * size * 4, (y + 1) * size * 4);
  }
  return Buffer.concat([
    Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
    chunk('IHDR', ihdr),
    chunk('IDAT', zlib.deflateSync(raw, { level: 9 })),
    chunk('IEND', Buffer.alloc(0)),
  ]);
}

// ── SVG (misma geometría) ──────────────────────────────────
function svg() {
  const k = 1024;
  const pts = (a) => a.map(([x, y]) => `${(x * k).toFixed(1)},${(y * k).toFixed(1)}`).join(' ');
  const [p0, p1, p2, p3] = RUTA_P.map(([x, y]) => [x * k, y * k]);
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="0.5" y2="1"><stop offset="0" stop-color="#141E48"/><stop offset="1" stop-color="#04060F"/></linearGradient>
    <linearGradient id="neon" x1="0.2" y1="0.15" x2="0.8" y2="0.85" gradientUnits="objectBoundingBox"><stop offset="0" stop-color="#00E5FF"/><stop offset="1" stop-color="#8B5CF6"/></linearGradient>
    <filter id="glow" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur stdDeviation="14" result="b"/><feMerge><feMergeNode in="b"/><feMergeNode in="SourceGraphic"/></feMerge></filter>
  </defs>
  <rect width="1024" height="1024" fill="url(#bg)"/>
  <g filter="url(#glow)" fill="none" stroke="url(#neon)" stroke-linecap="round" stroke-linejoin="round">
    <circle cx="${COIN.x * k}" cy="${COIN.y * k}" r="${COIN.r * k}" fill="#0A102C" fill-opacity="0.88" stroke-width="35"/>
    <polyline points="${pts(S)}" stroke-width="49"/>
    <line x1="${BARRA[0][0] * k}" y1="${BARRA[0][1] * k}" x2="${BARRA[1][0] * k}" y2="${BARRA[1][1] * k}" stroke-width="49"/>
    <path d="M${p0[0]},${p0[1]} C${p1[0]},${p1[1]} ${p2[0]},${p2[1]} ${p3[0]},${p3[1]}" stroke-width="23"/>
  </g>
  <path fill="#fff" filter="url(#glow)" d="M${DESTELLO.x * k},${(DESTELLO.y - DESTELLO.r * 1.6) * k} Q${DESTELLO.x * k},${DESTELLO.y * k} ${(DESTELLO.x + DESTELLO.r * 1.6) * k},${DESTELLO.y * k} Q${DESTELLO.x * k},${DESTELLO.y * k} ${DESTELLO.x * k},${(DESTELLO.y + DESTELLO.r * 1.6) * k} Q${DESTELLO.x * k},${DESTELLO.y * k} ${(DESTELLO.x - DESTELLO.r * 1.6) * k},${DESTELLO.y * k} Q${DESTELLO.x * k},${DESTELLO.y * k} ${DESTELLO.x * k},${(DESTELLO.y - DESTELLO.r * 1.6) * k}Z"/>
</svg>
`;
}

const N = 1024;
// Ícono completo (con un pequeño margen para que respire).
fs.writeFileSync(path.join(OUT, 'icon.png'), png(N, render(N, { escala: 0.95, conFondo: true })));
// Primer plano del ícono adaptativo: contenido dentro de la zona segura (66%) del lienzo.
fs.writeFileSync(path.join(ARTE, 'icon_foreground.png'), png(N, render(N, { escala: 0.6, conFondo: false })));
fs.writeFileSync(path.join(ARTE, 'icon.svg'), svg());
fs.writeFileSync(path.join(ARTE, 'icon_background.txt'), FONDO_ADAPTATIVO + '\n');
console.log('Íconos generados en', OUT, '| fondo adaptativo:', FONDO_ADAPTATIVO);
