// Mapa-múndi da História: usa public/assets/bg/worldmap.webp se existir; senão, desenha em código
// (320×180 ampliado ×4): mar, 5 ilhas (uma por bioma) e névoa por cima das bloqueadas.
import { loadOptionalImage } from './assets.js';
import { LOW_H, LOW_W, lowCanvas, rect } from './biomes.js';
import { createRng, int, next } from '../core/rng.js';

const PX = 4;

function blob(ctx, rng, cx, cy, rx, ry, color, rough = 2) {
  ctx.fillStyle = color;
  for (let y = -ry; y <= ry; y++) {
    const k = 1 - (y / ry) ** 2;
    const w = Math.round(rx * Math.sqrt(Math.max(0, k))) + int(rng, -rough, rough);
    if (w > 0) ctx.fillRect(cx - w, cy + y, w * 2, 1);
  }
}

function islandBase(ctx, rng, cx, cy, rx, ry, top, shore = '#f0d9a0') {
  blob(ctx, createRng(cx * 7 + cy), cx, cy + 3, rx + 3, ry + 2, '#7fc6dd', 1); // água rasa
  blob(ctx, createRng(cx * 3 + cy), cx, cy + 1, rx + 1, ry + 1, shore, 1);
  blob(ctx, createRng(cx + cy * 5), cx, cy, rx - 1, ry - 1, top, 1);
}

function tree(ctx, x, y, c = '#2f6626') {
  rect(ctx, x, y, 1, 3, '#6b4426');
  rect(ctx, x - 2, y - 3, 5, 3, c);
  rect(ctx, x - 1, y - 4, 3, 1, c);
}

function drawIslands(ctx, nodes) {
  const rng = createRng(5);
  const [beach, forest, piazza, desert, sky] = nodes.map(([x, y]) => [Math.round(x / PX), Math.round(y / PX)]);

  // 1. praia: ilha de areia com guarda-sóis
  islandBase(ctx, rng, beach[0], beach[1], 26, 14, '#f0d9a0', '#f7e7bd');
  for (const [dx, c] of [[-10, '#d8402f'], [2, '#4e9a3f'], [12, '#3f8fb5']]) {
    rect(ctx, beach[0] + dx, beach[1] - 4, 1, 6, '#6b4a2c');
    rect(ctx, beach[0] + dx - 3, beach[1] - 6, 7, 2, c);
    rect(ctx, beach[0] + dx - 1, beach[1] - 6, 1, 2, '#f7f2e6');
  }
  tree(ctx, beach[0] - 18, beach[1] - 2, '#3f8a3a');

  // 2. floresta: ilha verde-escura com árvores e lua
  islandBase(ctx, rng, forest[0], forest[1], 28, 16, '#2e5a2a');
  for (let i = 0; i < 16; i++) tree(ctx, forest[0] - 20 + int(rng, 0, 40), forest[1] - 8 + int(rng, 0, 14), next(rng) < 0.5 ? '#1f4a2e' : '#2f6626');
  blob(ctx, rng, forest[0] + 22, forest[1] - 20, 4, 4, '#f4eccb', 0);

  // 3. piazza: casinhas e a xícara
  islandBase(ctx, rng, piazza[0], piazza[1], 30, 16, '#c9b79a', '#e2ddd2');
  const houses = ['#e3a35b', '#d9785a', '#e9c47a', '#e8a3a0', '#cf8f55'];
  for (let i = 0; i < 7; i++) {
    const hx = piazza[0] - 22 + i * 7;
    const hy = piazza[1] - 6 + ((i * 5) % 7);
    rect(ctx, hx, hy, 6, 6, houses[i % houses.length]);
    rect(ctx, hx - 1, hy - 1, 8, 1, '#9c4426');
    rect(ctx, hx + 2, hy + 3, 2, 3, '#3b2a22');
  }
  rect(ctx, piazza[0] - 3, piazza[1] - 14, 7, 5, '#f7f2e6');
  rect(ctx, piazza[0] + 4, piazza[1] - 13, 2, 3, '#f7f2e6');
  rect(ctx, piazza[0] - 2, piazza[1] - 13, 5, 1, '#6b3e1e');

  // 4. deserto: dunas e cactos
  islandBase(ctx, rng, desert[0], desert[1], 30, 15, '#e9b26a', '#f5cc8e');
  for (let i = 0; i < 3; i++) blob(ctx, rng, desert[0] - 14 + i * 14, desert[1] - 2, 8, 4, '#d48f48', 0);
  for (const dx of [-18, 4, 20]) {
    rect(ctx, desert[0] + dx, desert[1] - 8, 2, 8, '#3f8a3a');
    rect(ctx, desert[0] + dx - 2, desert[1] - 5, 2, 1, '#3f8a3a');
    rect(ctx, desert[0] + dx - 2, desert[1] - 7, 1, 2, '#3f8a3a');
  }

  // 5. céu: ilha flutuante com nuvens
  for (let i = 0; i < 30; i++) {
    const d = Math.round(Math.sin((i / 30) * Math.PI) * 12);
    rect(ctx, sky[0] - 15 + i, sky[1] + 2, 1, d, i % 3 ? '#8a5a34' : '#6b4426');
  }
  rect(ctx, sky[0] - 16, sky[1] - 1, 32, 4, '#5aa846');
  rect(ctx, sky[0] - 16, sky[1] - 1, 32, 1, '#8fd16a');
  tree(ctx, sky[0] + 6, sky[1] - 4, '#3f8a3a');
  for (const [dx, dy] of [[-26, 10], [22, 6], [-8, 18]]) {
    rect(ctx, sky[0] + dx, sky[1] + dy, 14, 3, '#ffffff');
    rect(ctx, sky[0] + dx + 3, sky[1] + dy - 2, 8, 2, '#ffffff');
  }
  // aviãozinho
  rect(ctx, sky[0] - 4, sky[1] - 14, 8, 2, '#c9ccd2');
  rect(ctx, sky[0] - 1, sky[1] - 16, 2, 6, '#9aa0aa');
}

function drawSea(ctx) {
  const rng = createRng(2);
  const bandsC = ['#2a6f9c', '#2c76a4', '#2f7dac', '#3283b2', '#2f7dac', '#2c76a4'];
  const h = LOW_H / bandsC.length;
  bandsC.forEach((c, i) => rect(ctx, 0, i * h, LOW_W, h + 1, c));
  for (let i = 0; i < 90; i++) rect(ctx, int(rng, 0, LOW_W), int(rng, 0, LOW_H), int(rng, 2, 4), 1, 'rgba(255,255,255,0.25)');
  // rosa dos ventos
  const cx = 290;
  const cy = 150;
  rect(ctx, cx - 1, cy - 10, 2, 20, '#f3e3c3');
  rect(ctx, cx - 10, cy - 1, 20, 2, '#f3e3c3');
  rect(ctx, cx - 1, cy - 10, 2, 4, '#d8402f');
  rect(ctx, cx - 3, cy - 3, 6, 6, '#f3e3c3');
  rect(ctx, cx - 1, cy - 1, 2, 2, '#b5532d');
}

function drawRoute(ctx, nodes) {
  // trilha pontilhada ligando as ilhas em ordem
  for (let i = 0; i < nodes.length - 1; i++) {
    const [x0, y0] = nodes[i].map((v) => v / PX);
    const [x1, y1] = nodes[i + 1].map((v) => v / PX);
    const steps = Math.round(Math.hypot(x1 - x0, y1 - y0) / 4);
    for (let k = 1; k < steps; k++) {
      const x = x0 + ((x1 - x0) * k) / steps;
      const y = y0 + ((y1 - y0) * k) / steps + Math.sin((k / steps) * Math.PI) * -8;
      rect(ctx, x, y, 2, 1, 'rgba(243,227,195,0.85)');
    }
  }
}

function fogCanvas(seed) {
  const rng = createRng(seed);
  const { c, ctx } = lowCanvas(90, 60);
  for (let i = 0; i < 26; i++) blob(ctx, rng, int(rng, 14, 76), int(rng, 12, 48), int(rng, 8, 16), int(rng, 5, 9), next(rng) < 0.5 ? '#d9d4e6' : '#c3bcd6', 1);
  return c;
}

/**
 * @param {number[][]} nodes posições das 5 ilhas (coordenadas 1280×720)
 * @returns {Promise<{art:HTMLImageElement|null, draw(ctx, t:number, locked:boolean[]):void}>}
 */
export async function createWorldMap(nodes) {
  const art = await loadOptionalImage('bg/worldmap.webp');
  const base = lowCanvas();
  if (!art) {
    drawSea(base.ctx);
    drawRoute(base.ctx, nodes);
    drawIslands(base.ctx, nodes);
  }
  const fogs = nodes.map((_, i) => fogCanvas(40 + i));
  return {
    art,
    draw(ctx, t, locked = []) {
      ctx.imageSmoothingEnabled = false;
      if (!art) ctx.drawImage(base.c, 0, 0, LOW_W * PX, LOW_H * PX);
      // brilho de onda andando
      ctx.fillStyle = 'rgba(255,255,255,0.22)';
      for (let i = 0; i < 12; i++) {
        const x = (i * 83 + Math.floor(t * 6)) % LOW_W;
        ctx.fillRect(x * PX, ((i * 37) % LOW_H) * PX, 3 * PX, PX);
      }
      // névoa nas regiões bloqueadas
      nodes.forEach(([x, y], i) => {
        if (!locked[i]) return;
        const dx = Math.round(Math.sin(t * 0.4 + i) * 2);
        ctx.globalAlpha = 0.93;
        ctx.drawImage(fogs[i], (Math.round(x / PX) - 45 + dx) * PX, (Math.round(y / PX) - 32) * PX, 90 * PX, 60 * PX);
        ctx.globalAlpha = 1;
      });
    },
  };
}
