// Ícones, barra de energia (pizza), retratos dos diálogos e névoa do mapa da web → imagens em roblox/build/images
// + Data/Icons.luau.
// Rode depois do slice_art.py (ele limpa a pasta).   node tools/roblox/icons.mjs
import { readFileSync, writeFileSync } from 'node:fs';
import { deflateSync } from 'node:zlib';
import { WEAPON_ICONS, WEAPON_PALETTE } from './weapon_icons.mjs';
import { createRng, int, next } from '../../referencia/src/core/rng.js';

const root = new URL('../../', import.meta.url);
const read = (p) => readFileSync(new URL(`referencia/${p}`, root), 'utf8');

// as grades e a paleta estão no próprio componente da web
const src = read('src/ui/PixelIcon.jsx');
const pick = (code, name) => {
  const m = code.match(new RegExp(`const ${name} = ([\\[{][\\s\\S]*?\\n[\\]}]);`));
  if (!m) throw new Error(`não achei ${name}`);
  return new Function(`return ${m[1]}`)();
};
const PALETTE = pick(src, 'PALETTE');
const ICONS = pick(src, 'ICONS');
const kit = read('src/ui/kit.jsx');
const pizzaCode = kit.slice(kit.indexOf('const PIZZA_N'), kit.indexOf('/** energy 0..100'));
const { pizzaPixel, PIZZA_N } = new Function(`${pizzaCode}; return { pizzaPixel, PIZZA_N };`)();
const RAINBOW = new Function(`return ${kit.match(/const RAINBOW = (\[.*?\]);/)[1]}`)();

const ICON = 128;
const rgba = (hex) => [1, 3, 5, 7].map((i) => (i < hex.length ? parseInt(hex.slice(i, i + 2), 16) : 255));

function sheet(cells, cols, CELL = ICON) {
  const w = cols * CELL;
  const h = Math.ceil(cells.length / cols) * CELL;
  const px = Buffer.alloc(w * h * 4);
  cells.forEach(({ side, at }, n) => {
    const x0 = (n % cols) * CELL;
    const y0 = Math.floor(n / cols) * CELL;
    const s = Math.floor((CELL - 4) / side); // cada "pixel" vira um bloco inteiro, com folga nas bordas
    const pad = Math.floor((CELL - s * side) / 2);
    for (let y = 0; y < s * side; y++)
      for (let x = 0; x < s * side; x++) {
        const c = at(Math.floor(x / s), Math.floor(y / s));
        if (c) px.set(rgba(c), ((y0 + pad + y) * w + x0 + pad + x) * 4);
      }
  });
  return png(px, w, h);
}

function png(px, w, h) {
  const crcT = Array.from({ length: 256 }, (_, n) => {
    for (let k = 0; k < 8; k++) n = n & 1 ? 0xedb88320 ^ (n >>> 1) : n >>> 1;
    return n >>> 0;
  });
  const chunk = (type, data) => {
    const b = Buffer.concat([Buffer.from(type), data]);
    let c = 0xffffffff;
    for (const v of b) c = crcT[(c ^ v) & 255] ^ (c >>> 8);
    const out = Buffer.alloc(b.length + 8);
    out.writeUInt32BE(data.length, 0);
    b.copy(out, 4);
    out.writeUInt32BE((c ^ 0xffffffff) >>> 0, b.length + 4);
    return out;
  };
  const head = Buffer.alloc(13);
  head.writeUInt32BE(w, 0);
  head.writeUInt32BE(h, 4);
  head.set([8, 6, 0, 0, 0], 8);
  const raw = Buffer.alloc((w * 4 + 1) * h);
  for (let y = 0; y < h; y++) px.copy(raw, y * (w * 4 + 1) + 1, y * w * 4, (y + 1) * w * 4);
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', head), chunk('IDAT', deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]);
}

function iconCell(grid, palette) {
  const w = Math.max(...grid.map((r) => r.length));
  const side = Math.max(w, grid.length);
  const ox = Math.floor((side - w) / 2);
  const oy = Math.floor((side - grid.length) / 2);
  return { side, at: (x, y) => palette[grid[y - oy]?.[x - ox]] };
}

// itens que usam o mesmo desenho com outras cores (pergaminhos)
const painted = JSON.parse(read('src/core/data/items.json')).items.filter((it) => Object.keys(it.palette).length);
const names = [...Object.keys(ICONS), ...RAINBOW.map((_, i) => `star${i + 1}`), ...painted.map((it) => it.id), ...Object.keys(WEAPON_ICONS).map((id) => `w_${id}`)];
const cells = [
  ...Object.values(ICONS).map((g) => iconCell(g, PALETTE)),
  ...RAINBOW.map((c) => iconCell(ICONS.star, { ...PALETTE, y: c, Y: '#ffffff' })),
  ...painted.map((it) => iconCell(ICONS[it.icon], { ...PALETTE, ...it.palette })),
  ...Object.values(WEAPON_ICONS).map((g) => iconCell(g, { ...PALETTE, ...WEAPON_PALETTE })),
];
const pizza = Array.from({ length: 51 }, (_, i) => ({ side: PIZZA_N, at: (x, y) => pizzaPixel(x, y, i * 2) }));

// quem fala nos diálogos e não é herói
const SPEAKERS = pick(read('src/ui/story/StoryScreens.jsx'), 'PORTRAITS');
const speakers = Object.values(SPEAKERS).map((p) => iconCell(p.rows, p.palette));

// névoa dos capítulos bloqueados: roda o próprio desenho da web (worldmap.js) numa tela de mentira de 90×60
const worldmap = read('src/render/worldmap.js');
const part = (from, to) => worldmap.slice(worldmap.indexOf(from), worldmap.indexOf(to));
const FOG = { w: 90, h: 60, scale: 4, count: 5 };
const lowCanvas = (w, h) => {
  const px = Array(w * h);
  const ctx = {
    fillRect(x, y, rw, rh) {
      for (let j = Math.max(0, y); j < Math.min(h, y + rh); j++)
        for (let i = Math.max(0, x); i < Math.min(w, x + rw); i++) px[j * w + i] = ctx.fillStyle;
    },
  };
  return { c: px, ctx };
};
const fogCanvas = new Function(
  'createRng', 'int', 'next', 'lowCanvas',
  `${part('function blob', 'function islandBase')}${part('function fogCanvas', '/**\n * @param')}return fogCanvas;`,
)(createRng, int, next, lowCanvas);

function fogSheet() {
  const [fw, fh] = [FOG.w * FOG.scale, FOG.h * FOG.scale];
  const [w, h] = [fw * 2, fh * 3];
  const px = Buffer.alloc(w * h * 4);
  for (let n = 0; n < FOG.count; n++) {
    const grid = fogCanvas(40 + n);
    for (let y = 0; y < fh; y++)
      for (let x = 0; x < fw; x++) {
        const c = grid[Math.floor(y / FOG.scale) * FOG.w + Math.floor(x / FOG.scale)];
        if (c) px.set(rgba(c), ((Math.floor(n / 2) * fh + y) * w + (n % 2) * fw + x) * 4);
      }
  }
  return png(px, w, h);
}

writeFileSync(new URL('roblox/build/images/ui_icons.png', root), sheet(cells, 8));
writeFileSync(new URL('roblox/build/images/ui_speakers.png', root), sheet(speakers, 3, 260));
writeFileSync(new URL('roblox/build/images/ui_fog.png', root), fogSheet());
writeFileSync(new URL('roblox/build/images/ui_pizza.png', root), sheet(pizza, 8));
writeFileSync(
  new URL('roblox/src/shared/Data/Icons.luau', root),
  `-- Gerado por tools/roblox/icons.mjs. Não edite à mão.
-- Células de ${ICON} px, 8 por linha. names = posição (a partir de 0) em ui_icons; ui_pizza tem um quadro a cada 2% de energia.
local Icons = {
\tcell = ${ICON},
\tcols = 8,
\tnames = {
${names.map((n, i) => `\t\t${n} = ${i},`).join('\n')}
\t} :: { [string]: number },
\tspeakers = { ${Object.keys(SPEAKERS).map((n, i) => `${n} = ${i}`).join(', ')} } :: { [string]: number }, -- células de 260 px em ui_speakers
}

return Icons
`,
);
console.log(`${names.length} ícones, ${pizza.length} pizzas, ${speakers.length} retratos, ${FOG.count} névoas`);
