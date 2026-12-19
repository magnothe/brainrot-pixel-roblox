"""Monta o jogo e publica no Roblox, sem abrir o Studio. O jogo precisa já existir (primeira vez pelo Studio).

Precisa de ROBLOX_PLACE_ID no roblox/.env e de uma chave com permissao de publicar a experiencia.
Uso:  python tools/roblox/publish.py --teste   (monta e confere, sem enviar)
      python tools/roblox/publish.py
"""
import argparse
import json
import subprocess
import sys
import time

from upload_art import ROOT, Refused, call, env, form

PLACE = ROOT / 'build' / 'BrainrotPixel.rbxlx'
BINARY = ROOT / 'build' / 'BrainrotPixel.rbxl'
DATA = ROOT / 'src' / 'shared' / 'Data'


def enable_console(key, universe):
    """Garante que Console (PS4, PS5 e Xbox) esteja ligado nas plataformas permitidas do Universo."""
    if not universe or not str(universe).isdigit():
        return
    try:
        info = call(key, f'cloud/v2/universes/{universe}', tries=2)
        if info.get('consoleEnabled') is True:
            print('Console (PS4/PS5/Xbox): ja habilitado.')
            return
        updated = call(
            key,
            f'cloud/v2/universes/{universe}?updateMask=consoleEnabled',
            json.dumps({'consoleEnabled': True}).encode('utf8'),
            'application/json',
            method='PATCH',
            tries=2,
        )
        if updated.get('consoleEnabled') is True:
            print('Console (PS4/PS5/Xbox): habilitado com sucesso!')
        else:
            print(f'AVISO: resposta inesperada ao ligar Console: {json.dumps(updated)[:200]}')
    except Refused as e:
        print(
            f'AVISO: nao deu para ligar Console pela chave ({e}).\n'
            '  -> De permissao "universe:write" (Universes: escrita) para a chave em create.roblox.com/dashboard/credentials,\n'
            '  -> OU marque "Console" manualmente no Creator Hub (Configuracoes do jogo -> Access -> Playable Devices).'
        )


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--teste', action='store_true')
    ap.add_argument('--so-enviar', action='store_true', help='envia o BrainrotPixel.rbxl ja montado sem rodar node/lune de novo')
    a = ap.parse_args()
    for name, what in (('ImageIds', 'imagens'), ('AudioIds', 'sons')):
        if 'rbxassetid://' not in (DATA / f'{name}.luau').read_text(encoding='utf8'):
            print(f'AVISO: nenhum dos {what} foi enviado ainda (python tools/roblox/upload_art.py).')
            if name == 'ImageIds' and not a.teste:
                sys.exit('Sem imagens o jogo abre vazio. Nada foi publicado.')
    if not a.so_enviar:
        subprocess.run(['node', str(ROOT.parent / 'tools/roblox/build_place.mjs')], check=True)
        # O Roblox recusa o arquivo de texto (.rbxlx) com "Place Content Corrupted": vai o binário (.rbxl)
        subprocess.run([str(ROOT / '.tools' / 'lune.exe'), 'run', str(ROOT.parent / 'tools/roblox/to_rbxl.luau'), str(PLACE), str(BINARY)], check=True)
    if a.teste:
        print('So teste: nada foi enviado.')
        return
    v = env('ROBLOX_PLACE_ID')
    key, place = v['ROBLOX_API_KEY'], v['ROBLOX_PLACE_ID']
    enable_console(key, v.get('ROBLOX_UNIVERSE_ID'))
    body, ctype = form({'request': json.dumps({'assetId': int(place), 'assetType': 'Place', 'published': True})},
                       'fileContent', BINARY.name, 'model/x-rbxl', BINARY.read_bytes())
    try:
        op = call(key, f'assets/v1/assets/{place}', body, ctype, method='PATCH')
        for _ in range(60):
            if op.get('done'):
                break
            time.sleep(2)
            op = call(key, f"assets/v1/{op['path']}")
    except Refused as e:
        sys.exit(f'ERRO: {e}')
    if op.get('error') or not op.get('done'):
        sys.exit(f'Nao confirmou: {json.dumps(op)[:300]}')
    print('Publicado.')


if __name__ == '__main__':
    main()
