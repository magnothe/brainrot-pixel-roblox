"""Corta as artes originais (art/) em imagens de até 1024 px para o Roblox, sem reduzir nada.

Saída: roblox/build/images/*.png (não vai para o git) e roblox/src/shared/Data/Atlas.luau, que diz onde está cada quadro.
Uso:  python tools/roblox/slice_art.py
"""
import hashlib
import json
import math
import shutil
import sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools'))
from cenario import scene  # noqa: E402

ART = ROOT / 'art'
OUT = ROOT / 'roblox' / 'build' / 'images'
DATA = ROOT / 'roblox' / 'src' / 'shared' / 'Data'
MANIFEST = json.loads((ROOT / 'referencia/public/assets/manifest.json').read_text(encoding='utf8'))['characters']
SKINS = ART / 'skins' / 'manifest.json'  # skins prontas, no mesmo formato (art/skins/LEIA-ME.md)
if SKINS.exists():
    MANIFEST.update(json.loads(SKINS.read_text(encoding='utf8')))
MAX = 1024  # acima disso o Roblox pode reduzir a imagem
PAD = 2  # respiro entre quadros, para um não vazar no outro
BLEED = 1  # sobra em volta de cada pedaço de fundo, contra emendas
# Versão leve para celular: os mesmos quadros em 60% do tamanho. Cabe em 1 ou 2 páginas por herói (a cheia usa 4 a 8),
# e o celular não precisa jogar imagens fora da memória no meio da luta (era o que fazia o herói piscar e borrar).
LITE = 0.6


def bleed_alpha(im, steps=3):
    """Espalha a cor da borda para os pixels transparentes vizinhos: sem isso aparece contorno preto ao escalar."""
    a = np.asarray(im).copy()
    known = a[..., 3] > 0
    for _ in range(steps):
        new, hits = np.zeros(a.shape[:2] + (3,), float), np.zeros(a.shape[:2], float)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            k = np.roll(known, (dy, dx), (0, 1))
            new += np.roll(a[..., :3], (dy, dx), (0, 1)) * k[..., None]
            hits += k
        fill = ~known & (hits > 0)
        a[fill, :3] = (new[fill] / hits[fill][:, None]).astype('uint8')
        known |= fill
    return Image.fromarray(a, 'RGBA')


class Page:
    """Encaixe por retângulos livres (MaxRects, menor sobra do lado curto)."""

    def __init__(self):
        self.free = [(0, 0, MAX, MAX)]
        self.used = []

    def score(self, w, h):
        fits = [(min(fw - w, fh - h), max(fw - w, fh - h), x, y) for x, y, fw, fh in self.free if fw >= w and fh >= h]
        return min(fits) if fits else None

    def place(self, x, y, w, h):
        nxt = []
        for fx, fy, fw, fh in self.free:
            if x >= fx + fw or x + w <= fx or y >= fy + fh or y + h <= fy:
                nxt.append((fx, fy, fw, fh))
                continue
            if x > fx:
                nxt.append((fx, fy, x - fx, fh))
            if x + w < fx + fw:
                nxt.append((x + w, fy, fx + fw - x - w, fh))
            if y > fy:
                nxt.append((fx, fy, fw, y - fy))
            if y + h < fy + fh:
                nxt.append((fx, y + h, fw, fy + fh - y - h))
        inside = lambda a, b: a != b and a[0] >= b[0] and a[1] >= b[1] and a[0] + a[2] <= b[0] + b[2] and a[1] + a[3] <= b[1] + b[3]
        nxt = list(set(nxt))
        self.free = [r for r in nxt if not any(inside(r, o) for o in nxt)]
        self.used.append((x, y, w, h))


def pack(sizes):
    """[(w, h)] → [(página, x, y)] e as páginas, dos maiores para os menores."""
    pages, where = [], [None] * len(sizes)
    for i in sorted(range(len(sizes)), key=lambda i: -max(sizes[i]) * 4096 - min(sizes[i])):
        w, h = sizes[i][0] + PAD, sizes[i][1] + PAD
        options = [(s, n) for n, p in enumerate(pages) if (s := p.score(w, h))]
        if options:
            (_, _, x, y), n = min(options)
        else:
            pages.append(Page())
            n, x, y = len(pages) - 1, 0, 0
        pages[n].place(x, y, w, h)
        where[i] = (n, x, y)
    return where, pages


def save_pages(crops, where, pages, name):
    for n, page in enumerate(pages):
        w = max(x + pw for x, _, pw, _ in page.used)
        h = max(y + ph for _, y, _, ph in page.used)
        im = Image.new('RGBA', (w, h))
        for c, (pn, x, y) in zip(crops, where):
            if pn == n:
                im.paste(c, (x, y))
        bleed_alpha(im).save(OUT / f'{name}_{n + 1}.png')


def lite_pages(sid, crops):
    """Páginas leves (lite_<id>_N). Cada quadro: [página, x, y, largura, altura] na página leve; a posição no
    herói continua a da versão cheia, o jogo só estica o quadro de volta."""
    small = [c.resize((max(1, round(c.width * LITE)), max(1, round(c.height * LITE))), Image.LANCZOS) for c in crops]
    where, pages = pack([c.size for c in small])
    save_pages(small, where, pages, f'lite_{sid}')
    return {'pages': len(pages), 'where': [[n + 1, x, y, *c.size] for (n, x, y), c in zip(where, small)]}


def hero(sid):
    d = MANIFEST[sid]
    sheet = Image.open(ART / 'sprites' / f'{sid}.png').convert('RGBA')
    cw, ch = d['cellW'], d['cellH']
    crops, seen, anims = [], {}, {}
    for name, a in sorted(d['anims'].items(), key=lambda kv: kv[1]['row']):
        frames = []
        for f in range(a['frames']):
            cell = sheet.crop((f * cw, a['row'] * ch, (f + 1) * cw, (a['row'] + 1) * ch))
            box = cell.getchannel('A').getbbox()
            if not box:
                frames.append(None)
                continue
            crop = cell.crop(box)
            key = (crop.size, hashlib.sha1(crop.tobytes()).digest())
            if key not in seen:  # quadro repetido usa a mesma imagem
                seen[key] = len(crops)
                crops.append(crop)
            frames.append((seen[key], box[0], box[1]))
        anims[name] = {'fps': a['fps'], 'loop': a['loop'], 'frames': frames}
    where, pages = pack([c.size for c in crops])
    save_pages(crops, where, pages, f'hero_{sid}')
    lite = lite_pages(sid, crops)
    for a in anims.values():
        a['lite'] = [None if f is None else lite['where'][f[0]] for f in a['frames']]
        a['frames'] = [None if f is None else [where[f[0]][0] + 1, where[f[0]][1], where[f[0]][2], *crops[f[0]].size, f[1], f[2]]
                       for f in a['frames']]
    # conferência: remonta cada quadro a partir das páginas e compara com o original
    saved = [Image.open(OUT / f'hero_{sid}_{n + 1}.png').convert('RGBA') for n in range(len(pages))]
    for name, a in d['anims'].items():
        for f, q in enumerate(anims[name]['frames']):
            cell = sheet.crop((f * cw, a['row'] * ch, (f + 1) * cw, (a['row'] + 1) * ch))
            back = Image.new('RGBA', (cw, ch))
            if q:
                back.paste(saved[q[0] - 1].crop((q[1], q[2], q[1] + q[3], q[2] + q[4])), (q[5], q[6]))
            x, y = np.asarray(cell).astype(int), np.asarray(back).astype(int)
            on = x[..., 3] > 0
            assert (x[..., 3] == y[..., 3]).all() and (x[on] == y[on]).all(), (sid, name, f)
    src, portrait = ART / 'portraits' / f'{sid}.png', None  # sem retrato, o jogo usa o primeiro quadro parado
    if src.exists():
        im = bleed_alpha(Image.open(src).convert('RGBA'))
        im.save(OUT / f'portrait_{sid}.png')
        portrait = list(im.size)
    return sid, {'cellW': cw, 'cellH': ch, 'missing': d.get('missing') or [], 'pages': len(pages), 'litePages': lite['pages'], 'anims': anims,
                 'portrait': portrait}


def tiles(name, im):
    """Imagem grande em pedaços com 1 px de sobra; cada um: coluna e linha em pixels e tamanho útil."""
    w, h = im.size
    nx, ny = math.ceil(w / (MAX - 2 * BLEED)), math.ceil(h / (MAX - 2 * BLEED))
    xs, ys = [round(w * i / nx) for i in range(nx + 1)], [round(h * i / ny) for i in range(ny + 1)]
    padded = np.pad(np.asarray(im), ((BLEED, BLEED), (BLEED, BLEED), (0, 0)), mode='edge')
    out = []
    for j in range(ny):
        for i in range(nx):
            part = padded[ys[j]:ys[j + 1] + 2 * BLEED, xs[i]:xs[i + 1] + 2 * BLEED]
            file = f'{name}_{len(out) + 1}'
            Image.fromarray(part).save(OUT / f'{file}.png')
            out.append([xs[i], ys[j], xs[i + 1] - xs[i], ys[j + 1] - ys[j]])
    return {'w': w, 'h': h, 'tiles': out}


def lua(v):
    if v is None:
        return 'false'
    if isinstance(v, bool):
        return 'true' if v else 'false'
    if isinstance(v, (int, float)):
        return repr(v)
    if isinstance(v, str):
        return json.dumps(v, ensure_ascii=False)
    if isinstance(v, list):
        return '{' + ','.join(map(lua, v)) + '}'
    return '{' + ','.join(f'[{json.dumps(k)}]={lua(x)}' for k, x in v.items()) + '}'


def main():
    shutil.rmtree(OUT, ignore_errors=True)
    OUT.mkdir(parents=True)
    with ProcessPoolExecutor() as ex:
        heroes = dict(ex.map(hero, MANIFEST))
    scenes = {f.stem: tiles(f'bg_{f.stem}', scene(f)) for f in sorted((ART / 'bg').glob('*.jpg'))}
    scenes['logo'] = tiles('logo', bleed_alpha(Image.open(ART / 'marca' / 'logo.png').convert('RGBA')))
    lines = ['-- Gerado por tools/roblox/slice_art.py. Não edite à mão.',
             '-- Quadro: {página, x, y, largura, altura, deslocamento x, deslocamento y}; false = quadro vazio.',
             '-- lite: o mesmo quadro na versão leve do celular, {página, x, y, largura, altura}.',
             'local Atlas: any = { heroes = {}, scenes = {} }']
    lines += [f'Atlas.heroes[{json.dumps(k)}] = {lua(v)}' for k, v in heroes.items()]
    lines += [f'Atlas.scenes[{json.dumps(k)}] = {lua(v)}' for k, v in scenes.items()]
    (DATA / 'Atlas.luau').write_text('\n'.join(lines + ['return Atlas', '']), encoding='utf8', newline='\n')
    files = list(OUT.glob('*.png'))
    big = [f.name for f in files if max(Image.open(f).size) > MAX]
    assert not big, big
    print(f'{len(files)} imagens, {sum(f.stat().st_size for f in files) / 1e6:.0f} MB;',
          f'{sum(h["pages"] for h in heroes.values())} páginas de sprites, todas conferidas com o original;',
          f'{sum(h["litePages"] for h in heroes.values())} páginas leves para celular')


if __name__ == '__main__':
    main()
