"""Corta a folha das 10 armas feita no Gemini (art/armas/folha.png) em uma imagem por arma para o Roblox.

A folha tem 5 colunas e 2 linhas, na ordem de referencia/src/core/data/weapons.json, com fundo transparente ou de uma cor só.
Rode depois do slice_art.py, que limpa a pasta.   python tools/roblox/weapons_art.py
"""
import json
import sys
from pathlib import Path

from PIL import Image

from slice_art import OUT, ROOT, bleed_alpha

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from build_sprite import load_sheet

SHEET = ROOT / 'art' / 'armas' / 'folha.png'
COLS, ROWS, SIZE = 5, 2, 256


def main():
    ids = [w['id'] for w in json.loads((ROOT / 'referencia/src/core/data/weapons.json').read_text(encoding='utf8'))['list']]
    if not SHEET.exists():
        raise SystemExit(f'Falta a folha das armas: {SHEET}')
    sheet = Image.fromarray(load_sheet(SHEET))
    w, h = sheet.width / COLS, sheet.height / ROWS
    for i, wid in enumerate(ids):
        x, y = i % COLS * w, i // COLS * h
        cell = sheet.crop((round(x), round(y), round(x + w), round(y + h)))
        box = cell.getchannel('A').point(lambda v: 255 if v > 100 else 0).getbbox()
        if not box:
            raise SystemExit(f'A posição {i + 1} da folha ({wid}) está vazia')
        art = cell.crop(box)
        k = (SIZE - 8) / max(art.size)
        art = art.resize((max(1, round(art.width * k)), max(1, round(art.height * k))), Image.LANCZOS)
        out = Image.new('RGBA', (SIZE, SIZE))
        out.paste(art, ((SIZE - art.width) // 2, (SIZE - art.height) // 2))
        bleed_alpha(out).save(OUT / f'weapon_{wid}.png')
    print(f'{len(ids)} armas')


if __name__ == '__main__':
    main()
