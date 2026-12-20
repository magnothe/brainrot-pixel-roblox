"""Monta os vídeos do Brainrot Pixel a partir da gravação bruta (art/marca/video/brutos, fica fora do GitHub).
Antes: python tools/video/musica_video.py   (faz a música dos dois vídeos)
Uso:   python tools/video/montar_video.py roblox|tiktok [--en] [--preview] [--so-musica]
       --en = legendas em inglês (sai em arquivos -en.mp4, os de português ficam como estão)
       --preview = alguns quadros soltos em JPG, sem vídeo;  --so-musica = troca só a música do vídeo já montado
Precisa de: pip install pillow numpy imageio-ffmpeg
"""
import subprocess, sys, math, pathlib, functools, tempfile
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageEnhance

import imageio_ffmpeg
FF = imageio_ffmpeg.get_ffmpeg_exe()
PROJ = pathlib.Path(__file__).resolve().parents[2]
SRC = str(PROJ / 'art/marca/video/brutos/20261215-0118-19.6473366.mp4')
OUT_DIR = PROJ / 'art/marca/video'
WORK = pathlib.Path(tempfile.gettempdir()) / 'brainrot_video'  # arquivos de trabalho
WORK.mkdir(exist_ok=True)
_FONT = 'node_modules/@fontsource/silkscreen/files/silkscreen-latin-700-normal.woff'  # vem com npm install
FONT = str(next((p for p in (PROJ / _FONT, PROJ.parent.parent / 'brainrot-pixel' / _FONT) if p.exists()), PROJ / _FONT))
# música: "Na Gruta do Rei da Montanha" (Grieg, domínio público) em 8-bit, acelerando até o logo (musica_video.py)
MUSIC = {k: str(WORK / f'video_{k}.wav') for k in ('roblox', 'tiktok')}
LOGO = Image.open(PROJ / 'art/marca/logo.png').convert('RGBA')
SW, SH = 2558, 1438  # gravação
FPS = 30
INK = (42, 23, 16)

# ---------------------------------------------------------------- roteiros
# (início na gravação, duração, grupo de texto, centro x do recorte, largura do recorte)  -- recorte só no TikTok
ROBLOX = [
    (15.0, 2.0, 'intro'),
    (1.0, 1.0, 'r1'), (2.4, 2.2, 'r1'),          # caixas grátis -> Raro
    (8.4, 1.8, 'r2'),                            # Épico
    (10.4, 2.2, 'r3'),                           # seu time -> onda 1
    (22.6, 2.2, 'r4'),                           # batalha
    (26.0, 2.4, 'r5'),                           # coleção
    (30.0, 2.6, 'r6'),                           # chefe
    (40.8, 1.8, 'r7'),                           # prêmio diário
    (45.8, 1.0, 'r8'), (50.0, 1.0, 'r8'),        # mapa e diálogo da História
    (51.8, 3.2, 'r9'),                           # praia
    (59.7, 1.2, 'outro'),
]
# frases do vídeo do Roblox: só dizem o que o jogo tem (sem "grátis", preço ou chamada)
CAPTIONS = {
    'r1': [('ABRA AS CAIXAS E ', 'w'), ('DESCUBRA SEUS HERÓIS', 'y')],
    'r2': [('TEM HERÓIS ', 'w'), ('RAROS', 'b'), (' E ', 'w'), ('ÉPICOS', 'p')],
    'r3': [('MONTE ', 'w'), ('SEU TIME', 'y')],
    'r4': [('AS BATALHAS SÃO ', 'w'), ('AUTOMÁTICAS', 'y')],
    'r5': [('COLECIONE ', 'w'), ('48 BRAINROTS', 'y')],
    'r6': [('DERROTE ', 'w'), ('OS CHEFES', 'r')],
    'r7': [('PEGUE UM ', 'w'), ('PRÊMIO TODO DIA', 'y')],
    'r8': [('MODO HISTÓRIA COM ', 'w'), ('50 FASES', 'y')],
    'r9': [('5 MUNDOS ', 'y'), ('PARA EXPLORAR', 'w')],
}
TIKTOK = [
    (1.2, 0.8, 'g1', 1279, 1900), (2.4, 2.2, 'g1', 1279, 1280),
    (8.4, 1.8, 'g2', 1279, 1280),
    (11.4, 1.4, 'g3', 1177, 1400), (22.6, 1.6, 'g3', 1177, 1400),
    (30.0, 2.4, 'g4', 1250, 1400),
    (26.0, 2.0, 'g5', 1000, 1600),
    (40.8, 1.8, 'g6', 1279, 2200),
    (51.8, 2.4, 'g7', 1150, 1400),
    (59.7, 1.2, 'outro', 1400, 1500),
]
TEXTS = {  # (linhas, cor de cada linha)
    'g1': (['VOCÊ GANHA', '3 GIROS GRÁTIS'], ['w', 'y']),
    'g2': (['E SE VIER', 'UM ÉPICO?'], ['w', 'p']),
    'g3': (['BATALHAS', 'AUTOMÁTICAS'], ['w', 'y']),
    'g4': (['ENFRENTE', 'OS CHEFES'], ['w', 'r']),
    'g5': (['48 BRAINROTS', 'PARA COLECIONAR'], ['y', 'w']),
    'g6': (['PRÊMIO', 'TODO DIA'], ['y', 'w']),
    'g7': (['MODO HISTÓRIA', '50 FASES'], ['w', 'y']),
    'outro': (['JOGUE GRÁTIS', 'NO ROBLOX'], ['y', 'w']),
}
# as mesmas frases em inglês (--en)
CAPTIONS_EN = {
    'r1': [('OPEN THE BOXES, ', 'w'), ('MEET YOUR HEROES', 'y')],
    'r2': [('GET ', 'w'), ('RARE', 'b'), (' AND ', 'w'), ('EPIC', 'p'), (' HEROES', 'w')],
    'r3': [('BUILD ', 'w'), ('YOUR TEAM', 'y')],
    'r4': [('BATTLES ARE ', 'w'), ('AUTOMATIC', 'y')],
    'r5': [('COLLECT ', 'w'), ('48 BRAINROTS', 'y')],
    'r6': [('DEFEAT ', 'w'), ('THE BOSSES', 'r')],
    'r7': [('CLAIM A ', 'w'), ('DAILY REWARD', 'y')],
    'r8': [('STORY MODE WITH ', 'w'), ('50 STAGES', 'y')],
    'r9': [('5 WORLDS ', 'y'), ('TO EXPLORE', 'w')],
}
TEXTS_EN = {
    'g1': (['YOU GET', '3 FREE SPINS'], ['w', 'y']),
    'g2': (['WHAT IF YOU', 'GET AN EPIC?'], ['w', 'p']),
    'g3': (['AUTO', 'BATTLES'], ['w', 'y']),
    'g4': (['FACE', 'THE BOSSES'], ['w', 'r']),
    'g5': (['48 BRAINROTS', 'TO COLLECT'], ['y', 'w']),
    'g6': (['DAILY', 'REWARDS'], ['y', 'w']),
    'g7': (['STORY MODE', '50 STAGES'], ['w', 'y']),
    'outro': (['PLAY FREE', 'ON ROBLOX'], ['y', 'w']),
}
LANG = ''  # '' = português, '-en' = inglês
COLORS = {'w': (255, 255, 255), 'y': (255, 214, 64), 'p': (214, 160, 255), 'r': (255, 120, 90), 'b': (120, 200, 255)}
FREEZE_END = {'roblox': 1.6, 'tiktok': 1.8}  # o último quadro fica parado esse tempo, para ler o logo


# ---------------------------------------------------------------- ajudas
def ease_out(x):
    x = min(max(x, 0.0), 1.0)
    return 1 - (1 - x) ** 3


def pop(x):
    """0 -> 1 passando de 1.08 (aparece com um pulinho)"""
    x = min(max(x, 0.0), 1.0)
    if x < 0.7:
        return 0.6 + 0.48 * ease_out(x / 0.7)
    return 1.08 - 0.08 * ease_out((x - 0.7) / 0.3)


def read_frames(start, dur):
    n = round(dur * FPS)
    cmd = [FF, '-v', 'error', '-ss', f'{start:.3f}', '-i', SRC, '-frames:v', str(n), '-vf', f'fps={FPS}',
           '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-']
    p = subprocess.Popen(cmd, stdout=subprocess.PIPE)
    size = SW * SH * 3
    got = []
    for _ in range(n):
        buf = p.stdout.read(size)
        if len(buf) < size:
            break
        got.append(Image.frombuffer('RGB', (SW, SH), buf, 'raw', 'RGB', 0, 1))
    p.stdout.close(); p.wait()
    if len(got) < n:  # fim da gravação: repete o último
        got += [got[-1]] * (n - len(got))
    return got


@functools.lru_cache(maxsize=None)
def text_block(lines, colors, size, max_w):
    font = ImageFont.truetype(FONT, size)
    rows = []
    for line, c in zip(lines, colors):
        s = size
        while True:
            f = ImageFont.truetype(FONT, s)
            l, t, r, b = f.getbbox(line, stroke_width=max(4, s // 9))
            if r - l <= max_w or s < 20:
                break
            s -= 2
        rows.append((line, COLORS[c], f, s))
    pad = 24
    heights = [f.getbbox(line, stroke_width=max(4, s // 9))[3] for line, _, f, s in rows]
    widths = [f.getbbox(line, stroke_width=max(4, s // 9))[2] for line, _, f, s in rows]
    W = max(widths) + pad * 2
    gap = int(size * 0.28)
    H = sum(heights) + gap * (len(rows) - 1) + pad * 2 + 10
    img = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    y = pad
    for (line, col, f, s), h, w in zip(rows, heights, widths):
        x = (W - w) // 2
        sw = max(4, s // 9)
        d.text((x + 6, y + 8), line, font=f, fill=INK + (200,), stroke_width=sw, stroke_fill=INK + (200,))  # sombra
        d.text((x, y), line, font=f, fill=col, stroke_width=sw, stroke_fill=INK)
        y += h + gap
    return img


@functools.lru_cache(maxsize=None)
def caption_block(key, size=58):
    parts = CAPTIONS[key]
    f = ImageFont.truetype(FONT, size)
    sw = 5
    widths = [f.getbbox(t, stroke_width=sw)[2] - f.getbbox(t, stroke_width=sw)[0] + 0 for t, _ in parts]
    # usa getlength para o avanço real (espaços contam)
    adv = [f.getlength(t) for t, _ in parts]
    tw = int(sum(adv)) + sw * 2
    l, t0, r, b = f.getbbox('ÁÉgy', stroke_width=sw)
    th = b - t0
    padx, pady = 44, 22
    W, H = tw + padx * 2, th + pady * 2
    img = Image.new('RGBA', (W + 16, H + 16), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((10, 12, W + 10, H + 12), 22, fill=(0, 0, 0, 110))           # sombra
    d.rounded_rectangle((0, 0, W, H), 22, fill=INK + (225,), outline=(255, 246, 224, 255), width=5)
    x = padx + sw
    y = pady - t0
    for (txt, c), a in zip(parts, adv):
        d.text((x + 4, y + 5), txt, font=f, fill=(0, 0, 0, 160), stroke_width=sw, stroke_fill=(0, 0, 0, 160))
        d.text((x, y), txt, font=f, fill=COLORS[c], stroke_width=sw, stroke_fill=INK)
        x += a
    return img


def paste_center(base, img, cx, cy, scale=1.0, alpha=1.0):
    if scale <= 0.01 or alpha <= 0.01:
        return
    w, h = max(1, int(img.width * scale)), max(1, int(img.height * scale))
    im = img.resize((w, h), Image.LANCZOS)
    if alpha < 1:
        a = im.getchannel('A').point(lambda v: int(v * alpha))
        im.putalpha(a)
    base.alpha_composite(im, (int(cx - w / 2), int(cy - h / 2)))


@functools.lru_cache(maxsize=None)
def logo_at(w):
    return LOGO.resize((w, round(LOGO.height * w / LOGO.width)), Image.LANCZOS)


def darken(img, k):
    return ImageEnhance.Brightness(img).enhance(1 - k) if k > 0 else img


# ---------------------------------------------------------------- quadros
def zoom_crop(frame, cx, cy, cw, ch, z):
    w, h = cw / z, ch / z
    x0 = min(max(cx - w / 2, 0), SW - w)
    y0 = min(max(cy - h / 2, 0), SH - h)
    return frame.crop((round(x0), round(y0), round(x0 + w), round(y0 + h)))


def roblox_frame(src, t, dur, tag, total_t, total, text_t=0.0):
    # pulinho de zoom no começo de cada corte + aproximação lenta
    z = 1.0 + 0.035 * (1 - ease_out(t / 0.25)) + 0.03 * (t / dur)
    im = zoom_crop(src, SW / 2, SH / 2, SW, SH, z).resize((1920, 1080), Image.LANCZOS).convert('RGBA')
    logo = logo_at(760)
    if tag == 'intro':
        k = 0.45 * ease_out(t / 0.3) * (1 - ease_out((t - 1.6) / 0.4))
        im = darken(im.convert('RGB'), k).convert('RGBA')
        a = 1 - ease_out((t - 1.65) / 0.3)
        paste_center(im, logo, 960, 540, pop((t - 0.15) / 0.45) * (1 + 0.04 * (t / dur)), a)
    if tag == 'outro':
        k = 0.45 * ease_out((t - 0.2) / 0.4)
        im = darken(im.convert('RGB'), k).convert('RGBA')
        paste_center(im, logo, 960, 540, pop((t - 0.3) / 0.45), 1.0)
    if tag in CAPTIONS:
        paste_center(im, caption_block(tag), 960, 975, pop(text_t / 0.3), 1.0)
    out = im.convert('RGB')
    fade = min(1.0, total_t / 0.2, (total - total_t) / 0.6)  # entra do preto e sai para o preto
    return darken(out, 1 - max(0.0, fade)) if fade < 1 else out


_bg_cache = {}
def tiktok_frame(src, t, dur, tag, cx, cw, total_t, total, text_t):
    # fundo: o mesmo quadro, borrado e escuro
    small = src.resize((270, 152), Image.BILINEAR)
    bg = small.crop((135 - 43, 0, 135 + 43, 152)).resize((1080, 1920), Image.BILINEAR).filter(ImageFilter.GaussianBlur(28))
    bg = darken(bg, 0.45).convert('RGBA')
    # frente: recorte da gravação com zoom leve
    z = 1.0 + 0.04 * (1 - ease_out(t / 0.25)) + 0.03 * (t / dur)
    fg = zoom_crop(src, cx, SH / 2, cw, SH, z)
    fw = 1080 - 40
    fh = round(fw * SH / cw)
    fg = fg.resize((fw, fh), Image.LANCZOS)
    cy = 1010
    top = cy - fh // 2
    d = ImageDraw.Draw(bg)
    d.rectangle((20 - 6 + 10, top - 6 + 14, 20 + fw + 6 + 10, top + fh + 6 + 14), fill=(0, 0, 0, 120))  # sombra
    d.rectangle((20 - 6, top - 6, 20 + fw + 6, top + fh + 6), fill=(255, 246, 224, 255))  # moldura creme
    bg.paste(fg, (20, top))
    if tag == 'outro':
        k = 0.5 * ease_out((t - 0.2) / 0.4)
        bg = darken(bg.convert('RGB'), k).convert('RGBA')
        logo = logo_at(900)
        paste_center(bg, logo, 540, 820, pop((t - 0.25) / 0.45), 1.0)
    lines, colors = TEXTS[tag]
    block = text_block(tuple(lines), tuple(colors), 84, 1000)
    ty = 1330 if tag == 'outro' else 240
    if tag == 'outro':
        paste_center(bg, block, 540, ty, pop((text_t - 0.6) / 0.4), 1.0)
    else:
        paste_center(bg, block, 540, ty, pop(text_t / 0.3) if text_t > 0 or total_t > 0 else 1.0, 1.0)
    out = bg.convert('RGB')
    fade = min(1.0, (total - total_t) / 0.5)
    return darken(out, 1 - max(0.0, fade)) if fade < 1 else out


# ---------------------------------------------------------------- montagem
def build(kind, preview=False):
    plan = ROBLOX if kind == 'roblox' else TIKTOK
    size = (1920, 1080) if kind == 'roblox' else (1080, 1920)
    freeze = FREEZE_END[kind]
    total = sum(s[1] for s in plan) + freeze
    video = WORK / f'{kind}{LANG}_video.mp4'
    enc = None
    if not preview:
        enc = subprocess.Popen([FF, '-v', 'error', '-y', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-s', f'{size[0]}x{size[1]}',
                                '-r', str(FPS), '-i', '-', '-c:v', 'libx264', '-preset', 'slow', '-crf', '17',
                                '-pix_fmt', 'yuv420p', '-movflags', '+faststart', str(video)], stdin=subprocess.PIPE)
    total_t = 0.0
    group, group_start = None, 0.0
    n_out = 0
    shots = []
    for i, seg in enumerate(plan):
        start, dur, tag = seg[0], seg[1], seg[2]
        frames = read_frames(start, dur)
        last = (i == len(plan) - 1)
        if last:
            frames += [frames[-1]] * round(freeze * FPS)
            dur = dur + freeze
        if tag != group:
            group, group_start = tag, total_t
        for j, fr in enumerate(frames):
            t = j / FPS
            tt = total_t + t
            if kind == 'roblox':
                out = roblox_frame(fr, t, dur, tag, tt, total, tt - group_start)
            else:
                out = tiktok_frame(fr, t, dur, tag, seg[3], seg[4], tt, total, tt - group_start)
            if preview:
                if j in (0, len(frames) // 2, len(frames) - 1):
                    p = WORK / 'prev' / f'{kind}{LANG}_{i:02d}_{j:03d}.jpg'
                    p.parent.mkdir(exist_ok=True)
                    out.save(p, quality=88)
                    shots.append(p)
            else:
                enc.stdin.write(out.tobytes())
            n_out += 1
        total_t += dur
        print(f'  corte {i + 1}/{len(plan)} ok ({len(frames)} quadros)', flush=True)
    if preview:
        return shots
    enc.stdin.close(); enc.wait()
    mux(kind, n_out / FPS)
    return OUT_DIR / FINAL[kind].replace('.mp4', f'{LANG}.mp4')


FINAL = {'roblox': 'brainrot-pixel-roblox-16x9.mp4', 'tiktok': 'brainrot-pixel-tiktok-9x16.mp4'}


def mux(kind, secs=None):
    """Junta o vídeo já montado com a música (dá para trocar só a música sem montar o vídeo de novo)."""
    video = WORK / f'{kind}{LANG}_video.mp4'
    final = OUT_DIR / FINAL[kind].replace('.mp4', f'{LANG}.mp4')
    if secs is None:
        r = subprocess.run([FF, '-i', str(video)], capture_output=True, text=True).stderr
        h, m_, sec = r.split('Duration: ')[1].split(',')[0].split(':')
        secs = int(h) * 3600 + int(m_) * 60 + float(sec)
    subprocess.run([FF, '-v', 'error', '-y', '-i', str(video), '-i', MUSIC[kind],
                    '-filter_complex', f'[1:a]apad,atrim=0:{secs:.3f},afade=t=out:st={secs - 0.5:.3f}:d=0.5,'
                                       f'loudnorm=I=-14:TP=-1.5:LRA=11[a]',
                    '-map', '0:v', '-map', '[a]', '-c:v', 'copy', '-c:a', 'aac', '-b:a', '192k', '-ar', '48000',
                    '-t', f'{secs:.3f}', '-movflags', '+faststart', str(final)], check=True)
    print(f'{final}  {secs:.2f}s')


if __name__ == '__main__':
    if '--en' in sys.argv:
        LANG = '-en'
        CAPTIONS.update(CAPTIONS_EN)
        TEXTS.update(TEXTS_EN)
    if '--so-musica' in sys.argv:
        mux(sys.argv[1])
    else:
        build(sys.argv[1], '--preview' in sys.argv)
