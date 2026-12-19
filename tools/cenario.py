"""Ajuste dos fundos (art/bg) usado pelo tools/roblox/slice_art.py."""
from PIL import Image


# (onde o chão começa, quanto subir), em pixels de 1280×720
GROUND = {'piazza_arena': (488, 78), 'piazza_cappuccino': (490, 72)}


def scene(f):
    """Fundo no tamanho original; nas praças, sobe a cena e estica o chão, para a fila de trás não pisar na parede."""
    im = Image.open(f).convert('RGB')
    w, h = im.size
    if f.stem in GROUND:
        y, up = (round(v * h / 720) for v in GROUND[f.stem])
        floor = im.crop((0, y, w, h)).resize((w, h - y + up), Image.LANCZOS)
        im.paste(im.crop((0, up, w, y)), (0, 0))
        im.paste(floor, (0, y - up))
    return im
