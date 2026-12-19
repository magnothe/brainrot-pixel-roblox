"""
Monta o sprite sheet de um brainrot a partir das folhas de animação soltas (PNG com fundo transparente).

Uso:  python tools/build_sprite.py tools/sprites/<id>.json

O JSON de configuração diz de qual imagem e de qual linha sai cada animação:
{
  "id": "lirili05",
  "images": { "a": "C:/caminho/idle_walk.png", ... },
  "stand": { "a": [0, 0], ... },          # quadro "de pé" de cada imagem [linha, quadro] (iguala as escalas)
  "anims": [ ["idle", "a", 0, 6, true], ... ],   # nome, imagem, linha, fps, loop
  "portrait": ["p", 0, 3],                 # imagem, linha, quadro (opcional; senão usa o idle 0)
  "missing": ["attack", "ultimate"]        # animações que ainda não existem (o jogo usa movimento gerado)
}

Detecta sozinho as linhas e os quadros (pelos espaços vazios), iguala a escala das imagens pela altura
"de pé", alinha os quadros pelo centro do corpo (para não tremer) e apoia os pés no chão da célula.
Gera art/sprites/<id>.png e art/portraits/<id>.png (originais) e imprime a entrada do manifest.
Requer: pip install pillow numpy
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image


ROOT = Path(__file__).resolve().parent.parent
ART = ROOT / 'art'
STAND = 300  # altura de pé no sheet final (px)
PORTRAIT_H = 476
ALPHA_MIN = 100


def load_sheet(path):
    """Imagem em RGBA. Fundo de uma cor só (a dos cantos) vira transparente, sem deixar contorno dessa cor."""
    a = np.array(Image.open(path).convert('RGBA'))
    if (a[..., 3] < 20).mean() > 0.1:
        return a
    back = np.median(np.concatenate([a[:8, :8, :3], a[:8, -8:, :3], a[-8:, :8, :3], a[-8:, -8:, :3]]).reshape(-1, 3), 0)
    far = np.abs(a[..., :3].astype(int) - back).sum(-1)
    out = far < 150
    for _ in range(2):  # a borda mistura a cor do fundo com a do desenho
        near = out.copy()
        near[1:] |= out[:-1]
        near[:-1] |= out[1:]
        near[:, 1:] |= out[:, :-1]
        near[:, :-1] |= out[:, 1:]
        out |= near & (far < 330)
    a[out] = 0
    if back[1] > 200 and back[0] < 80 and back[2] < 80:  # fundo verde: tira o reflexo dele em fogo, raio e fumaça
        a[..., 1] = np.minimum(a[..., 1], a[..., [0, 2]].max(-1))
    elif back[2] > 200 and back[0] < 80 and back[1] < 80:  # fundo azul: idem
        a[..., 2] = np.minimum(a[..., 2], a[..., :2].max(-1))
    elif back[1] < 80 and back[0] > 200 and back[2] > 200:  # fundo magenta: idem
        spill = np.maximum(0, a[..., [0, 2]].min(-1).astype(int) - a[..., 1])
        a[..., 0] = (a[..., 0] - spill).astype(np.uint8)
        a[..., 2] = (a[..., 2] - spill).astype(np.uint8)
    return a


def bands_and_frames(a, gap=15):
    keep = a[..., 3] > ALPHA_MIN
    rows = keep.sum(1) >= 4
    bands, y, H = [], 0, len(rows)
    while y < H:
        if rows[y]:
            y0 = y
            while y < H and rows[y]:
                y += 1
            bands.append([y0, y])
        else:
            y += 1
    merged = []
    for b in bands:
        if merged and b[0] - merged[-1][1] < gap:
            merged[-1][1] = b[1]
        else:
            merged.append(b)
    out = []
    for y0, y1 in merged:
        if y1 - y0 < 60:  # ruído
            continue
        cols = keep[y0:y1].sum(0) >= 4
        fr, x, W = [], 0, len(cols)
        while x < W:
            if cols[x]:
                x0 = x
                while x < W and cols[x]:
                    x += 1
                fr.append([x0, x])
            else:
                x += 1
        # pedaços estreitos (< 120 px) juntam com o vizinho mais próximo
        changed = True
        while changed:
            changed = False
            for i, (x0, x1) in enumerate(fr):
                if x1 - x0 < 120 and len(fr) > 1:
                    left_gap = x0 - fr[i - 1][1] if i > 0 else 1e9
                    right_gap = fr[i + 1][0] - x1 if i < len(fr) - 1 else 1e9
                    j = i - 1 if left_gap <= right_gap else i + 1
                    a_, b_ = sorted([i, j])
                    fr[a_] = [fr[a_][0], fr[b_][1]]
                    del fr[b_]
                    changed = True
                    break
        out.append([(x0, y0, x1, y1) for x0, x1 in fr])
    return out


def crop(a, box):
    x0, y0, x1, y1 = box
    sub = a[y0:y1, x0:x1].copy()
    m = sub[..., 3] > ALPHA_MIN
    ys = np.where(m.sum(1) >= 3)[0]
    xs = np.where(m.sum(0) >= 3)[0]
    sub = sub[ys[0]:ys[-1] + 1, xs[0]:xs[-1] + 1]
    sub[sub[..., 3] <= ALPHA_MIN] = 0  # limpa ruído semitransparente
    return sub


def keep_main(sub, frac=0.15):
    """Apaga pedaços soltos (restos do boneco vizinho) menores que frac do maior pedaço
    e que encostam na borda esquerda/direita (onde fica o corte)."""
    m = sub[..., 3] > ALPHA_MIN
    h, w = m.shape
    lab = np.zeros((h, w), np.int32)
    sizes = [0]
    edge = set()
    for sy, sx in zip(*np.nonzero(m)):
        if lab[sy, sx]:
            continue
        n = len(sizes)
        lab[sy, sx] = n
        stack, cnt = [(sy, sx)], 0
        while stack:
            y, x = stack.pop()
            cnt += 1
            if x <= max(1, w // 10) or x >= w - 2:  # restos do vizinho da esquerda podem ficar atrás do rabo
                edge.add(n)
            for ny, nx in ((y - 1, x), (y + 1, x), (y, x - 1), (y, x + 1)):
                if 0 <= ny < h and 0 <= nx < w and m[ny, nx] and not lab[ny, nx]:
                    lab[ny, nx] = n
                    stack.append((ny, nx))
        sizes.append(cnt)
    big = max(sizes)
    drop = [i for i, s in enumerate(sizes) if i and s < big * frac and i in edge]
    out = sub.copy()
    out[np.isin(lab, drop)] = 0
    m = out[..., 3] > 0
    ys, xs = np.where(m.any(1))[0], np.where(m.any(0))[0]
    return out[ys[0]:ys[-1] + 1, xs[0]:xs[-1] + 1]


def strip_ground(sub):
    """Remove a linha de chão escura que algumas folhas trazem sob os pés (só no fundo do quadro)."""
    m = sub[..., 3] > ALPHA_MIN
    h = sub.shape[0]
    widths = m.sum(1)
    dark = (sub[..., :3].max(-1) < 60) & m
    lo = max(4, int(h * 0.8))
    yb = lo + int(np.argmax(widths[lo:]))  # a linha é a faixa mais larga do fundo
    isline = lambda y: widths[y] >= widths[yb] * 0.9 and dark[y].sum() > widths[y] * 0.7
    if not isline(yb):
        return strip_thin_ground(sub, m, widths, dark)
    y0, y1 = yb, yb
    while y0 - 1 >= lo and isline(y0 - 1):
        y0 -= 1
    while y1 + 1 < h and isline(y1 + 1):
        y1 += 1
    ref = np.median(widths[max(0, y0 - 10):max(1, y0 - 1)])
    if widths[y0] < ref * 1.3:
        return strip_thin_ground(sub, m, widths, dark)
    # bordas da linha (parciais/antisserrilhadas) também saem
    edge = lambda y: widths[y] > ref * 1.2 and dark[y].sum() > widths[y] * 0.4
    while y0 - 1 >= lo and edge(y0 - 1):
        y0 -= 1
    while y1 + 1 < h and edge(y1 + 1):
        y1 += 1
    line = range(y0, y1 + 1)
    # suporte = corpo logo acima da linha (ignora linhas de transição já alargadas)
    body = [y for y in range(max(0, y0 - 10), y0) if widths[y] <= ref * 1.15][-3:]
    support = m[body].any(0) if body else m[max(0, y0 - 3):y0].any(0)
    for y in line:
        sub[y][~support] = 0
    m = sub[..., 3] > ALPHA_MIN
    ys = np.where(m.sum(1) >= 3)[0]
    xs = np.where(m.sum(0) >= 3)[0]
    return sub[ys[0]:ys[-1] + 1, xs[0]:xs[-1] + 1]


def strip_thin_ground(sub, m, widths, dark):
    """Linha fina no fundo, pouco mais larga que o corpo: faixa de linhas escuras de mesma largura
    que passa das bordas do que está logo acima."""
    h = sub.shape[0]
    yb = h - 1
    isdark = lambda y: widths[y] > 0 and dark[y].sum() > widths[y] * 0.7
    if not isdark(yb):
        return sub
    y0 = yb
    while y0 - 1 >= 0 and isdark(y0 - 1) and abs(int(widths[y0 - 1]) - int(widths[yb])) <= widths[yb] * 0.04:
        y0 -= 1
    if yb - y0 + 1 > max(6, h * 0.02) or y0 < 3:
        return sub
    ext = lambda y: (np.where(m[y])[0].min(), np.where(m[y])[0].max())
    (l0, r0), (l1, r1) = ext(y0), ext(y0 - 1)
    if l1 - l0 < 5 and r0 - r1 < 5:
        return sub
    support = m[max(0, y0 - 3):y0].any(0)
    for y in range(y0, yb + 1):
        sub[y][~support] = 0
    m = sub[..., 3] > ALPHA_MIN
    ys = np.where(m.sum(1) >= 3)[0]
    xs = np.where(m.sum(0) >= 3)[0]
    return sub[ys[0]:ys[-1] + 1, xs[0]:xs[-1] + 1]


def echo(a, dx, dy, edge):
    h, w = a.shape[:2]
    ys, xs = zip(*edge)
    back = a.copy()
    for y, x in enumerate(np.interp(np.arange(h), ys, xs).astype(int)):
        x = min(x, w - 1)
        back[y, :x] = 0
        back[y, max(0, x - 14):x] = back[y, x]  # folga: fecha frestas atrás do boneco da frente
    out = Image.new('RGBA', (w + dx, h + abs(dy)), (0, 0, 0, 0))
    im = Image.fromarray(a)
    out.alpha_composite(Image.fromarray(back), (dx, max(0, dy)))
    out.alpha_composite(im, (0, max(0, -dy)))
    out = np.array(out)
    return crop(out, (0, 0, out.shape[1], out.shape[0]))


def scaled(img, k):
    im = Image.fromarray(img).convert('RGBa')
    im = im.resize((max(1, round(img.shape[1] * k)), max(1, round(img.shape[0] * k))), Image.LANCZOS).convert('RGBA')
    a = np.array(im)
    a[a[..., 3] < 90] = 0
    a[a[..., 3] >= 90, 3] = 255  # bordas duras (pixel art)
    return a


def body_cx(a):
    """Centro do corpo (massa da parte de cima), para os quadros não 'pularem' quando um braço estica."""
    h = a.shape[0]
    m = a[int(h * 0.12):int(h * 0.55), :, 3] > 0
    xs = np.nonzero(m)[1]
    return xs.mean() if len(xs) else a.shape[1] / 2


def build(cfg):
    sid = cfg['id']
    src = dict(cfg.get('frames', {}))  # quadros já cortados, por imagem
    for key, path in cfg.get('images', {}).items():
        a = load_sheet(path)
        # bandGap: {key: px} espaço vazio mínimo entre linhas (menor quando uma arma quase encosta na linha de cima)
        boxes = bands_and_frames(a, cfg.get('bandGap', {}).get(key, 15))
        keep = a[..., 3] > ALPHA_MIN
        # split: {key: [[linha, quadro, n?], ...]} divide um quadro de n bonecos
        # encostados (padrão 2); cada corte cai na coluna mais vazia perto de k/n.
        # [linha, quadro, n, [x, ...]] usa cortes manuais (x relativo ao início da caixa)
        for s in sorted(cfg.get('split', {}).get(key, []), reverse=True):
            r, f, n = s[0], s[1], (s[2] if len(s) > 2 else 2)
            x0, y0, x1, y1 = boxes[r][f]
            w = x1 - x0
            cols = keep[y0:y1, x0:x1].sum(0)
            cuts = [x0]
            for k in range(1, n):
                if len(s) > 3:
                    cuts.append(x0 + s[3][k - 1])
                    continue
                lo, hi = k * w // n - w // (3 * n), k * w // n + w // (3 * n)
                cuts.append(x0 + lo + int(np.argmin(cols[lo:hi])))
            cuts.append(x1)
            boxes[r][f:f + 1] = [(cuts[i], y0, cuts[i + 1], y1) for i in range(n)]
        # merge: {key: [[linha, quadro], ...]} junta o quadro com o seguinte
        for r, f in sorted(cfg.get('merge', {}).get(key, []), reverse=True):
            b0, b1 = boxes[r][f], boxes[r][f + 1]
            boxes[r][f:f + 2] = [(b0[0], min(b0[1], b1[1]), b1[2], max(b0[3], b1[3]))]
        src[key] = [[crop(a, b) for b in row] for row in boxes]
        # clean: {key: [[linha, quadro], ...]} tira restos do vizinho (índices finais)
        for r, f in cfg.get('clean', {}).get(key, []):
            src[key][r][f] = keep_main(src[key][r][f])
        # echo: {key: [[linha, quadro, dx, dy, [[y, x], ...]], ...]} completa um grupo que a folha trouxe com um boneco
        # a menos: repete atrás, deslocado, só o que fica à direita do contorno [y, x] (a silhueta do boneco da frente)
        for r, f, dx, dy, edge in cfg.get('echo', {}).get(key, []):
            src[key][r][f] = echo(src[key][r][f], dx, dy, edge)
        # cutBottom: {key: [[linha, quadro, px], ...]} corta px do fundo (linha de chão que o stripGround não pega)
        for r, f, px in cfg.get('cutBottom', {}).get(key, []):
            b = src[key][r][f][:-px]
            src[key][r][f] = crop(b, (0, 0, b.shape[1], b.shape[0]))
        if key in cfg.get('stripGround', []):
            src[key] = [[strip_ground(x) for x in row] for row in src[key]]
        print(key, 'linhas/quadros:', [len(r) for r in src[key]])

    # [linha, quadro, fator]: fator corrige a altura quando a pose do quadro não é a mesma da folha principal
    ref = {k: src[k][r][f].shape[0] / (h[0] if h else 1) for k, (r, f, *h) in cfg['stand'].items()}
    rows = []
    for name, key, r, fps, loop, *rng in cfg['anims']:
        k = cfg.get('standH', STAND) / ref[key]
        frs = src[key][r][rng[0][0]:rng[0][1]] if rng else src[key][r]  # opcional: [ini, fim] dos quadros
        rows.append((name, [scaled(x, k) for x in frs], fps, loop))

    left = right = hmax = 0
    for _, frs, _, _ in rows:
        for a in frs:
            cx = body_cx(a)
            left, right, hmax = max(left, cx), max(right, a.shape[1] - cx), max(hmax, a.shape[0])
    half = int(np.ceil(max(left, right))) + 4
    cell_w, cell_h = half * 2, hmax + 6
    cols = max(len(f) for _, f, _, _ in rows)
    sheet = Image.new('RGBA', (cell_w * cols, cell_h * len(rows)), (0, 0, 0, 0))
    anims = {}
    for ri, (name, frs, fps, loop) in enumerate(rows):
        for ci, a in enumerate(frs):
            x = ci * cell_w + half - int(round(body_cx(a)))
            y = ri * cell_h + cell_h - 2 - a.shape[0]
            sheet.alpha_composite(Image.fromarray(a), (x, y))
        anims[name] = {'row': ri, 'frames': len(frs), 'fps': fps, 'loop': loop}

    (ART / 'sprites').mkdir(parents=True, exist_ok=True)
    (ART / 'portraits').mkdir(parents=True, exist_ok=True)
    sheet.save(ART / 'sprites' / f'{sid}.png')

    pk, pr, pf = cfg.get('portrait') or [cfg['anims'][0][1], cfg['anims'][0][2], 0]
    if pk not in src:
        a = load_sheet(cfg['portrait_image'])
        src[pk] = [[crop(a, b) for b in row] for row in bands_and_frames(a)]
    p = src[pk][pr][pf]
    t = cfg.get('portraitTrim', 0)  # px da folha: corta a moldura desenhada em volta do close
    if t:
        p = p[t:-t, t:-t]
    if cfg.get('portraitFlip'):  # close de referência virado para a esquerda
        p = p[:, ::-1]
    Image.fromarray(scaled(p, PORTRAIT_H / p.shape[0])).save(ART / 'portraits' / f'{sid}.png')

    # animações que faltam também entram no manifest (apontando para o idle) e ficam em "missing"
    missing = cfg.get('missing', [])
    for m in missing:
        anims.setdefault(m, dict(anims['idle']))
    entry = {
        'cellW': cell_w, 'cellH': cell_h, 'anims': anims, 'missing': missing,
        'sheet': f'sprites/{sid}.webp', 'portrait': f'portraits/{sid}.webp',
    }
    print('célula', cell_w, cell_h, 'sheet', sheet.size)
    print(json.dumps(entry))
    return entry


if __name__ == '__main__':
    build(json.loads(Path(sys.argv[1]).read_text(encoding='utf-8')))
