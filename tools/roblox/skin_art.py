"""Monta as skins feitas no Gemini. As imagens de cada uma ficam em art/skins/<id>/ (veja art/skins/LEIA-ME.md):
tudo.png, com as 9 animações numa folha só, ou as 5 imagens separadas. Uma receita.json junta quadros de várias folhas. retrato.png é opcional com a tudo.png.

    python tools/roblox/skin_art.py                  # todas as que têm imagem
    python tools/roblox/skin_art.py skin_tungtung    # só uma

Grava art/sprites/<id>.png, art/portraits/<id>.png e art/skins/manifest.json. Depois rode o slice_art.py.
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT / 'tools'))
import build_sprite  # noqa: E402
from skin_prompts import COLS, ORDER, counts, looks  # noqa: E402

SKINS = ROOT / 'art' / 'skins'
OUT = SKINS / 'manifest.json'
PARTS = ['move', 'fight', 'react', 'spawn', 'retrato']
# animação, imagem, linha, quadros por segundo, repete, quadros pedidos no prompt
ANIMS = [('idle', 'move', 0, 6, True, 6), ('walk', 'move', 1, 10, True, 6),
         ('attack', 'fight', 0, 12, False, 6), ('ultimate', 'fight', 1, 12, False, 8),
         ('hurt', 'react', 0, 12, False, 3), ('death', 'react', 1, 10, False, 6), ('victory', 'react', 2, 6, True, 2),
         ('summon', 'spawn', 0, 10, False, 6), ('stun', 'spawn', 1, 8, True, 4)]
TALLER = 1.08  # coroa, chifre e capacete deixam a skin um pouco mais alta que o herói
# altura própria, em pixels, de quem mudou de formato: o Tralalero ficou em pé e o Bombardiro ganhou cauda alta e ovo
HEIGHT = {'skin_tralalero': 290, 'skin_bombardiro': 155}


def hero_height(hero):
    d = json.loads((ROOT / 'referencia/public/assets/manifest.json').read_text(encoding='utf8'))['characters'][hero]
    y = d['anims']['idle']['row'] * d['cellH']
    box = Image.open(ROOT / 'art' / 'sprites' / f'{hero}.png').convert('RGBA').crop((0, y, d['cellW'], y + d['cellH'])).getbbox()
    return box[3] - box[1]


def check(files):
    """Confere linhas e quadros de cada folha antes de montar. Devolve a lista de problemas."""
    bad = []
    for part in PARTS[:4]:
        rows = [len(r) for r in build_sprite.bands_and_frames(build_sprite.load_sheet(files[part]))]
        want = [a[5] for a in ANIMS if a[1] == part]
        if rows != want:
            bad.append(f'{files[part].name}: achei {rows} quadros por linha e o certo é {want}')
    return bad


def cuts(load, n, size):
    """Cortes entre n células iguais: perto de cada divisa, a linha ou coluna com menos desenho."""
    out = [0]
    for i in range(1, n):
        mid, r = round(i * size), round(size * 0.3)
        out.append(min(range(mid - r, min(mid + r, len(load))), key=lambda p: (load[p], abs(p - mid))))
    return out


def slice_all(path, want, cols=COLS):
    """Corta a folha única em linhas e quadros. Devolve os quadros e a lista de avisos."""
    im = Image.fromarray(build_sprite.load_sheet(path))
    k = max(1, round(4096 / im.width))  # o detector de espaços espera bonecos grandes
    a = np.array(im.resize((im.width * k, im.height * k), Image.NEAREST))
    ink = a[..., 3] > build_sprite.ALPHA_MIN
    ys = cuts(ink.sum(1), len(want), a.shape[0] / len(want)) + [a.shape[0]]
    rows, notes, bad = [], [], []
    for r, n in enumerate(want):
        band, on = a[ys[r]:ys[r + 1]], ink[ys[r]:ys[r + 1]]
        found = build_sprite.bands_and_frames(band)
        boxes = found[0] if len(found) == 1 else []
        if len(boxes) == n:
            boxes = [(b[0], 0, b[2], band.shape[0]) for b in boxes]
        else:  # boneco encostado no vizinho, ou pedaço solto: corta pela grade
            xs = cuts(on.sum(0), cols, a.shape[1] / cols) + [a.shape[1]]
            boxes = [(xs[c], 0, xs[c + 1], band.shape[0]) for c in range(n)]
            notes.append(f'linha {r + 1} ({ORDER[r]}) cortada pela grade, confira')
        tiny = [c + 1 for c, b in enumerate(boxes) if on[:, b[0]:b[2]].sum() < 400]
        if ORDER[r] == 'summon' and len(tiny) < n:  # a sombra do começo pode sumir: segue com os quadros que há
            boxes, tiny = [b for c, b in enumerate(boxes) if c + 1 not in tiny], []
        if tiny:
            bad.append(f'linha {r + 1} ({ORDER[r]}): quadro {", ".join(map(str, tiny))} vazio')
        rows.append([] if tiny else [build_sprite.crop(band, b) for b in boxes])
    return rows, notes, bad


def build_all(skin, folder):
    rows, notes, bad = slice_all(folder / 'tudo.png', counts(skin['hero']))
    if bad:
        return None, bad
    return assemble(skin, folder, rows, height(skin)), notes


def breathe(a, n):
    """n quadros de respiração a partir de uma pose: estica o corpo até 2,5% e volta, com os pés parados."""
    im, out = Image.fromarray(a), []
    for i in range(n):
        k = 1 + 0.0125 * (1 - np.cos(2 * np.pi * i / n))
        out.append(np.array(im.resize((im.width, round(im.height * k)), Image.NEAREST)))
    return out


def build_recipe(skin, folder):
    recipe = json.loads((folder / 'receita.json').read_text(encoding='utf8'))
    sheets, notes, bad = {}, [], []
    for name, s in recipe['folhas'].items():
        rows, n, b = slice_all(folder / s['arquivo'], s['linhas'], s['colunas'])
        sheets[name] = rows
        notes += [f'{s["arquivo"]}: {x}' for x in n]
        bad += [f'{s["arquivo"]}: {x}' for x in b]
    if bad:
        return None, bad
    first = next(iter(sheets.values()))[0][0]
    unit = height(skin) / first.shape[0]

    def frame(ref):
        if isinstance(ref, dict):  # {"brota": quadro, "parte": 0.4}: só o topo do boneco, saindo do chão
            a = frame(ref['brota'])
            return a[:max(1, round(a.shape[0] * ref['parte']))]
        sheet, r, c, *up = ref
        a = build_sprite.scaled(sheets[sheet][r - 1][c - 1], unit * recipe['folhas'][sheet]['escala'])
        return np.pad(a, ((0, up[0] if up else 0), (0, 0), (0, 0)))  # quem voa fica tantos pixels acima do chão

    rows = []
    for a in ORDER:
        item = recipe['animacoes'][a]
        rows.append(breathe(frame(item['quadro']), item['respira']) if isinstance(item, dict) else [frame(r) for r in item])
    face = None
    if 'retrato' in recipe:
        sheet, r, c = recipe['retrato']['quadro']
        whole = sheets[sheet][r - 1][c - 1]
        h, w = whole.shape[:2]
        x0, y0, x1, y1 = recipe['retrato']['corte']
        face = whole[round(y0 * h):round(y1 * h), round(x0 * w):round(x1 * w)]
    return assemble(skin, folder, rows, rows[0][0].shape[0], face), notes


def assemble(skin, folder, rows, stand, face=None):
    """Uma linha de quadros por animação, na ordem de ORDER."""
    meta = {a[0]: a for a in ANIMS}
    cfg = {'id': skin['id'], 'web': False, 'standH': stand, 'frames': {'tudo': rows}, 'stand': {'tudo': [0, 0]},
           'anims': [[name, 'tudo', r, meta[name][3], meta[name][4]] for r, name in enumerate(ORDER)]}
    if (folder / 'retrato.png').exists():
        cfg.update(portrait=['retrato', 0, 0], portrait_image=str(folder / 'retrato.png'))
    elif face is not None:
        cfg['frames']['rosto'] = [[face]]
        cfg['portrait'] = ['rosto', 0, 0]
    return build_sprite.build(cfg)


def height(skin):
    return HEIGHT.get(skin['id']) or round(hero_height(skin['hero']) * TALLER)


def build(skin):
    folder = SKINS / skin['id']
    if (folder / 'receita.json').exists():
        return build_recipe(skin, folder)
    if (folder / 'tudo.png').exists():
        return build_all(skin, folder)
    files = {p: folder / f'{p}.png' for p in PARTS}
    missing = [f.name for f in files.values() if not f.exists()]
    if missing:
        return None, [f'falta {", ".join(missing)}']
    bad = check(files)
    if bad:
        return None, bad
    return build_sprite.build({
        'id': skin['id'], 'web': False, 'standH': height(skin),
        'images': {p: str(files[p]) for p in PARTS},
        'stand': {'move': [0, 0], 'fight': [0, 0], 'react': [2, 0], 'spawn': [0, 5], 'retrato': [0, 0]},
        'anims': [list(a[:5]) for a in ANIMS], 'portrait': ['retrato', 0, 0],
    }), []


def main():
    only = sys.argv[1:]
    done = json.loads(OUT.read_text(encoding='utf8')) if OUT.exists() else {}
    for skin in looks():
        if only and skin['id'] not in only:
            continue
        entry, bad = build(skin)
        if entry:
            done[skin['id']] = entry
            print(f'PRONTA  {skin["name"]}' + ''.join(f'\n        aviso: {b}' for b in bad))
        elif only or any((SKINS / skin['id'] / f'{p}.png').exists() for p in ['tudo', *PARTS]):
            print(f'FALTA   {skin["name"]}: ' + '; '.join(bad))
    if done:
        OUT.write_text(json.dumps(done, indent=1), encoding='utf8', newline='\n')


if __name__ == '__main__':
    main()
