"""Ícones dos passes da loja (512x512), feitos só com artes do jogo: fundo com raios, brilho, contorno escuro e o número.

O Roblox mostra o ícone do passe recortado em círculo: o que importa fica no meio.
Saída: art/marca/passes/<id>.png (e sheet.png para conferir). O products.py usa estes no lugar do ícone simples.
Uso:  python tools/roblox/pass_icons.py
      python tools/roblox/products.py --icones pass_gold pass_scroll vip speed3 speed5   (troca no Roblox)
"""
import math, random, re, sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

R = Path(__file__).resolve().parents[2]
FONT = str(R / 'node_modules/@fontsource/silkscreen/files/silkscreen-latin-700-normal.woff')
OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else R / 'art/marca/passes'
OUT.mkdir(parents=True, exist_ok=True)
S = 512
INK = (42, 23, 16, 255)

data = (R / 'roblox/src/shared/Data/Icons.luau').read_text(encoding='utf8')
CELL, COLS = (int(re.search(rf'\b{k} = (\d+)', data)[1]) for k in ('cell', 'cols'))
SHEET = Image.open(R / 'roblox/build/images/ui_icons.png').convert('RGBA')

def icon(name, size):
    n = int(re.search(rf'\b{name} = (\d+)', data)[1])
    x, y = n % COLS * CELL, n // COLS * CELL
    im = SHEET.crop((x, y, x + CELL, y + CELL))
    im = im.crop(im.getbbox())
    k = size / max(im.size)
    return im.resize((round(im.width * k), round(im.height * k)), Image.NEAREST)

def art(path, height):
    im = Image.open(R / path).convert('RGBA')
    im = im.crop(im.getbbox())
    k = height / im.height
    return im.resize((round(im.width * k), round(im.height * k)), Image.NEAREST if k >= 1 else Image.LANCZOS)

def frame(path, cw, ch, row, col, height):
    im = Image.open(R / path).convert('RGBA').crop((col * cw, row * ch, (col + 1) * cw, (row + 1) * ch))
    im = im.crop(im.getbbox())
    k = height / im.height
    return im.resize((round(im.width * k), round(im.height * k)), Image.NEAREST if k >= 1 else Image.LANCZOS)

def background(inner, outer, rays):
    y, x = np.mgrid[0:S, 0:S]
    d = np.clip(np.hypot(x - S / 2, y - S / 2) / (S * 0.62), 0, 1)[..., None]
    rgb = np.array(inner) * (1 - d) + np.array(outer) * d
    ang = (np.degrees(np.arctan2(y - S / 2, x - S / 2)) + 360) % 360
    ray = ((ang // 15) % 2 == 0)[..., None] * (1 - d) * 0.22
    rgb = rgb * (1 - ray) + np.array(rays) * ray
    return Image.fromarray(np.dstack([rgb, np.full((S, S), 255)]).astype(np.uint8), 'RGBA')

def outlined(im, width=6, glow=None):
    """Contorno escuro (estilo do jogo) e brilho suave em volta."""
    a = np.array(im.split()[3]) > 40
    pad = width + 30
    big = Image.new('RGBA', (im.width + 2 * pad, im.height + 2 * pad))
    big.alpha_composite(im, (pad, pad))
    mask = Image.fromarray((np.array(big.split()[3]) > 40).astype(np.uint8) * 255)
    ring = mask.filter(ImageFilter.MaxFilter(width * 2 + 1))
    out = Image.new('RGBA', big.size)
    if glow:
        g = mask.filter(ImageFilter.MaxFilter(15)).filter(ImageFilter.GaussianBlur(14))
        out.alpha_composite(Image.merge('RGBA', [*[Image.new('L', big.size, c) for c in glow], g.point(lambda v: v * 0.9)]))
    out.alpha_composite(Image.merge('RGBA', [*[Image.new('L', big.size, c) for c in INK[:3]], ring]))
    out.alpha_composite(big)
    return out, pad

def place(canvas, im, cx, cy, width=6, glow=None, angle=0):
    if angle:
        im = im.rotate(angle, Image.NEAREST, expand=True)
    o, pad = outlined(im, width, glow)
    canvas.alpha_composite(o, (round(cx - o.width / 2), round(cy - o.height / 2)))

def sparkles(canvas, color, n, seed):
    rnd = random.Random(seed)
    d = ImageDraw.Draw(canvas)
    for _ in range(n):
        a, r = rnd.uniform(0, 2 * math.pi), rnd.uniform(150, 225)
        x, y, s = S / 2 + r * math.cos(a), S / 2 + r * math.sin(a), rnd.choice([6, 8, 10, 12])
        d.polygon([(x, y - s * 2), (x + s / 2, y - s / 2), (x + s * 2, y), (x + s / 2, y + s / 2), (x, y + s * 2), (x - s / 2, y + s / 2), (x - s * 2, y), (x - s / 2, y - s / 2)], fill=color)

def speed_lines(canvas, color, seed):
    rnd = random.Random(seed)
    d = ImageDraw.Draw(canvas)
    for _ in range(14):
        y = rnd.uniform(110, 400); x = rnd.uniform(20, 140); L = rnd.uniform(70, 170); w = rnd.choice([6, 8, 10])
        d.rectangle((x, y, x + L, y + w), fill=color)

def label(canvas, text, cx, cy, size, fill, shadow=(0, 0, 0, 90)):
    f = ImageFont.truetype(FONT, size)
    d = ImageDraw.Draw(canvas)
    w = d.textbbox((0, 0), text, font=f, stroke_width=10)
    x, y = cx - (w[2] - w[0]) / 2 - w[0], cy - (w[3] - w[1]) / 2 - w[1]
    d.text((x + 6, y + 8), text, font=f, fill=shadow, stroke_width=10, stroke_fill=shadow)
    d.text((x, y), text, font=f, fill=fill, stroke_width=10, stroke_fill=INK)

def ring(canvas, color):
    d = ImageDraw.Draw(canvas)
    d.ellipse((10, 10, S - 10, S - 10), outline=color, width=8)

def save(c, name):
    c.convert('RGB').save(OUT / f'{name}.png')

# Ouro em Dobro
c = background((255, 236, 150), (214, 120, 20), (255, 255, 220))
sparkles(c, (255, 255, 230, 255), 10, 1)
place(c, icon('coin', 230), 200, 220, glow=(255, 240, 160))
place(c, icon('coin', 270), 300, 250, glow=(255, 240, 160))
label(c, '2X', 256, 405, 120, (255, 214, 70, 255))
save(c, 'pass_gold')

# Passe Sábio
c = background((214, 170, 255), (92, 44, 160), (255, 240, 255))
sparkles(c, (255, 245, 255, 255), 10, 2)
place(c, icon('scroll_l', 300), 256, 215, glow=(240, 210, 255), angle=-8)
label(c, '2X', 256, 405, 120, (230, 190, 255, 255))
save(c, 'pass_scroll')

# Passe Brainrot (VIP)
c = background((255, 170, 220), (150, 40, 120), (255, 230, 150))
sparkles(c, (255, 240, 170, 255), 12, 3)
place(c, icon('coin', 100), 108, 300, width=5, angle=12)
place(c, icon('gem', 100), 404, 300, width=5, angle=-12)
place(c, art('art/portraits/tralalero_front.png', 280), 256, 272, glow=(255, 230, 150))
place(c, icon('star', 96), 256, 78, width=5, glow=(255, 240, 160))
label(c, 'VIP', 256, 425, 96, (255, 214, 70, 255))
save(c, 'vip')

# Velocidade 3×
c = background((170, 240, 255), (20, 110, 170), (255, 255, 255))
speed_lines(c, (235, 252, 255, 200), 4)
place(c, art('art/portraits/tungtung_front.png', 330), 280, 230, glow=(220, 250, 255), angle=-6)
label(c, '3X', 318, 400, 116, (120, 230, 255, 255))
save(c, 'speed3')

# Velocidade 5×
c = background((255, 200, 120), (190, 40, 30), (255, 250, 200))
speed_lines(c, (255, 245, 210, 210), 5)
place(c, frame('art/sprites/bombombini15.png', 430, 351, 1, 0, 285), 262, 215, glow=(255, 230, 170), angle=6)
label(c, '5X', 318, 400, 116, (255, 150, 60, 255))
save(c, 'speed5')

sheet = Image.new('RGB', (S * 5 // 2, S // 2), 'white')
for i, n in enumerate(['pass_gold', 'pass_scroll', 'vip', 'speed3', 'speed5']):
    im = Image.open(OUT / f'{n}.png').resize((S // 2, S // 2))
    m = Image.new('L', im.size, 0); ImageDraw.Draw(m).ellipse((0, 0, S // 2 - 1, S // 2 - 1), fill=255)
    sheet.paste(im, (i * S // 2, 0), m)  # como o Roblox mostra: em círculo
sheet.save(OUT / 'sheet.png')
print('ok')
