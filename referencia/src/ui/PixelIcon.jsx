// Ícones em pixel art próprios, desenhados como grade de caracteres → SVG.
import { memo } from 'react';

const PALETTE = {
  k: '#2a1a12', // contorno
  o: '#e09a45', // borda da pizza
  O: '#a85a22',
  y: '#f6c94a', // queijo / ouro
  Y: '#fff1a8',
  d: '#c08a1e',
  r: '#d8402f', // tomate / calabresa
  h: '#ff8a74',
  g: '#5fb04a', // folha
  e: '#2f6626',
  w: '#ffffffaa', // vapor
  W: '#f7f2e6', // xícara
  b: '#6b3a1e', // café
  t: '#b5532d', // terracota
  S: '#d9cdb8', // pires
  p: '#c9a46a', // papel escuro
  P: '#f3e3c3', // papel
  l: '#8a6a4a', // linhas
  a: '#2a8ca0', // gema
  A: '#59d4e8',
  n: '#7a4a24', // madeira
  N: '#c98a4b',
  G: '#b9b2a6', // metal
  M: '#77706a',
};

export const ICONS = {
  pizza: [
    '.kkkkkkkkkk.',
    'kooooooooook',
    'kOOOOOOOOOOk',
    '.kyyrryyyyk.',
    '.kyrrryyrrk.',
    '..kyryyyrk..',
    '..kyyyrryk..',
    '...kyyrrk...',
    '...kyyyyk...',
    '....kyyk....',
    '....kyyk....',
    '.....kk.....',
  ],
  coffee: [
    '...w...w....',
    '....w...w...',
    '...w...w....',
    '.kkkkkkkkk..',
    '.kbbbbbbbkkk',
    '.kWWWWWWWk.k',
    '.kWtWWWtWk.k',
    '.kWWWWWWWkkk',
    '..kWWWWWk...',
    'kkkkkkkkkkk.',
    'kSSSSSSSSSk.',
    '.kkkkkkkkk..',
  ],
  tomato: [
    '....g.e.....',
    '...kgegk....',
    '..kkrgrkk...',
    '.krrrrrrrk..',
    'krhhrrrrrrk.',
    'krhrrrrrrrk.',
    'krrrrrrrrrk.',
    'krrrrrrrrtk.',
    '.krrrrrrtk..',
    '..kkkkkkk...',
  ],
  key: [
    '............',
    '............',
    '.kkkk.......',
    'kYyyYk......',
    'kyk.kykkkkkk',
    'kyk.kyyyyyyk',
    'kYyyYkkykyyk',
    '.kkkk..kkkk.',
    '............',
  ],
  scroll: [
    '.kkkkkkkkk..',
    'kpPPPPPPPpk.',
    'kpkkkkkkkpk.',
    '.kPPPPPPPk..',
    '.kPllllPPk..',
    '.kPPPPPPPk..',
    '.kPlllllPk..',
    '.kPPPPPPPk..',
    '.kPllPPPPk..',
    'kpkkkkkkkpk.',
    'kpPPPPPPPpk.',
    '.kkkkkkkkk..',
  ],
  coin: [
    '...kkkk...',
    '.kkyyyykk.',
    '.kyYYyyyk.',
    'kyYyyyyydk',
    'kyYyykyydk',
    'kyyyykyydk',
    'kyyyyyyddk',
    '.kyyyyddk.',
    '.kkddddkk.',
    '...kkkk...',
  ],
  gem: [
    '..kkkkkk..',
    '.kaAAAAak.',
    'kaAAWAAAak',
    'kkkkkkkkkk',
    '.kaAAAAak.',
    '..kaAAak..',
    '...kaak...',
    '....kk....',
  ],
  chest: [
    '..kkkkkkkk..',
    '.knnnnnnnnk.',
    'knNNNNNNNNnk',
    'kkkkkkkkkkkk',
    'knnnnyynnnnk',
    'knNNNkykNNnk',
    'knNNNNNNNNnk',
    'knnnnnnnnnnk',
    'kkkkkkkkkkkk',
  ],
  star: [
    '....k....',
    '...kyk...',
    'kkkkYkkkk',
    'kyyyYyyyk',
    '.kyyyyyk.',
    '..kyyyk..',
    '.kyykyyk.',
    '.kyk.kyk.',
    '.kk...kk.',
  ],
  lock: [
    '..kkkk..',
    '.kk..kk.',
    '.k....k.',
    'kkkkkkkk',
    'kyyyyyyk',
    'kyyykyyk',
    'kyyykyyk',
    'kyyyyyyk',
    'kkkkkkkk',
  ],
  gear: [
    '....kkkk....',
    '.kk.kGGk.kk.',
    '.kGkkGGkkGk.',
    '..kGGGGGGk..',
    'kkkGGkkGGkkk',
    'kGGGk..kGGGk',
    'kGGGk..kGGGk',
    'kkkGGkkGGkkk',
    '..kGGGGGGk..',
    '.kGkkGGkkGk.',
    '.kk.kGGk.kk.',
    '....kkkk....',
  ],
  play: [
    'kk........',
    'kgkk......',
    'kgggkk....',
    'kgggggkk..',
    'kgggggggkk',
    'kgggggggkk',
    'kgggggkk..',
    'kgggkk....',
    'kgkk......',
    'kk........',
  ],
  shop: [
    'kkkkkkkkkkkk',
    'krrWWrrWWrrk',
    'krrWWrrWWrrk',
    'kkkkkkkkkkkk',
    '.knNNNNNNnk.',
    '.kn.kkkk.nk.',
    '.kn.kAAk.nk.',
    '.kn.kAAk.nk.',
    '.knnnnnnnnk.',
    '.kkkkkkkkkk.',
  ],
  heroes: [
    '...kkkk.....',
    '..kNNNNk....',
    '.kNkNNkNk...',
    '.kNNNNNNk...',
    '.kNrrrrNk.k.',
    '..kNNNNk.kyk',
    '.kkttttkkkyk',
    'kttttttttkk.',
    'kttkttkttk..',
    'kttkttkttk..',
    '.kkkkkkkk...',
  ],
  paw: [
    '.kk..kk.',
    'kNNkkNNk',
    'kNNkkNNk',
    '.kk..kk.',
    '..kkkk..',
    '.kNNNNk.',
    'kNNNNNNk',
    '.kkkkkk.',
  ],
  flag: [
    'kkkkkkkkk.',
    'kgggWWWrrk',
    'kgggWWWrrk',
    'kgggWWWrrk',
    'kkkkkkkkk.',
    'kM........',
    'kM........',
    'kM........',
    'kM........',
    'kk........',
  ],
  swords: [
    'kk......kk',
    'kGk....kGk',
    '.kGk..kGk.',
    '..kGkkGk..',
    '...kGGk...',
    '...kGGk...',
    '..knkknk..',
    '.knk..knk.',
    'knk....knk',
    'kk......kk',
  ],
  slice: [
    '..........kk',
    '........kkok',
    '......kkyook',
    '....kkyrryok',
    '...kyyyrryok',
    '..kyrryyyyok',
    '.kyrrryyrrok',
    '.kyyryyyrrok',
    'kyyyyyyyyyok',
    'kkkkkkkkkkkk',
  ],
  mission: [
    '...kkkk...',
    'kkkGMMGkkk',
    'kPPkkkkPPk',
    'kPgPllllPk',
    'kgPPPPPPPk',
    'kPPPPPPPPk',
    'kPgPllllPk',
    'kgPPPPPPPk',
    'kPPPPPPPPk',
    'kPrPllllPk',
    'kPPPPPPPPk',
    'kkkkkkkkkk',
  ],
  robux: [
    '...kkkk...',
    '.kkggggkk.',
    'kggggggggk',
    'kggWWWWggk',
    'kggWkkWggk',
    'kggWkkWggk',
    'kggWWWWggk',
    'keggggggek',
    '.kkeeeekk.',
    '...kkkk...',
  ],
  brainCoin: [
    '...kkkk...',
    '.kkhhhhkk.',
    '.khWhhhhk.',
    'khWhkkhhrk',
    'khhkhhkhrk',
    'khhkhhkhrk',
    'khhhkkhrrk',
    '.khhhhrrk.',
    '.kkrrrrkk.',
    '...kkkk...',
  ],
};

/** Converte a grade em retângulos, juntando pixels iguais na mesma linha. */
function gridToRects(grid, palette) {
  const rects = [];
  grid.forEach((row, y) => {
    let x = 0;
    while (x < row.length) {
      const ch = row[x];
      let len = 1;
      while (x + len < row.length && row[x + len] === ch) len++;
      if (ch !== '.' && palette[ch]) rects.push({ x, y, w: len, c: palette[ch] });
      x += len;
    }
  });
  return rects;
}

export const PixelIcon = memo(function PixelIcon({ name, size = 24, title, palette, style, className }) {
  const grid = ICONS[name];
  if (!grid) return null;
  const w = Math.max(...grid.map((r) => r.length));
  const h = grid.length;
  const side = Math.max(w, h);
  const ox = (side - w) / 2;
  const oy = (side - h) / 2;
  const rects = gridToRects(grid, palette ? { ...PALETTE, ...palette } : PALETTE);
  return (
    <svg
      className={className}
      width={size}
      height={size}
      viewBox={`0 0 ${side} ${side}`}
      shapeRendering="crispEdges"
      role={title ? 'img' : 'presentation'}
      aria-label={title}
      style={style}
    >
      {rects.map((r, i) => (
        <rect key={i} x={r.x + ox} y={r.y + oy} width={r.w} height={1} fill={r.c} />
      ))}
    </svg>
  );
});
