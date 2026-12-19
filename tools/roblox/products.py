"""Cria no Roblox os passes e produtos da Loja Premium, com nome, preço e ícone, e anota os números no jogo.

Lê referencia/src/core/data/store.json. O que já existe com o mesmo nome é reaproveitado, e o preço é acertado se mudou.
Precisa de ROBLOX_UNIVERSE_ID no roblox/.env e de uma chave com acesso a Developer Products e Game Passes.
Uso:  python tools/roblox/products.py --teste   (mostra a lista e grava os ícones em roblox/build/produtos)
      python tools/roblox/products.py
"""
import argparse
import io
import json
import re
import time

from PIL import Image, ImageDraw

from upload_art import ROOT, Refused, call, env, form

WEB = ROOT.parent / 'referencia'
IDS = ROOT / 'src' / 'shared' / 'Data' / 'RobuxIds.luau'
ICONS = ROOT / 'build' / 'produtos'
VARIANT = {'diamond': 'Diamante', 'rainbow': 'Arco-íris', 'cosmic': 'Cósmico', 'gold': 'Dourado'}
BACK = {'offers': 'ffd36a', 'heroes': 'b48be6', 'gems': '9fdcf5', 'gold': 'ffe3a6', 'boost': 'ff9d5c',
        'vip': 'ffb84d', 'skins': 'f0a0c8', 'combos': 'ffc46b'}
# tipo da oferta → (endereço, lista na resposta, campo do número)
KIND = {'product': ('developer-products/v2/universes/{}/developer-products', 'developerProducts', 'productId'),
        'pass': ('game-passes/v1/universes/{}/game-passes', 'gamePasses', 'gamePassId')}


def read(path):
    return json.loads((WEB / path).read_text(encoding='utf8'))


def number(n):
    return f'{n:,}'.replace(',', '.')


def offers():
    text, roster = read('src/i18n/pt.json'), {h['id']: h for h in read('public/assets/roster.json')}
    out = []
    sent = (ROOT / 'src/shared/Data/ImageIds.luau').read_text(encoding='utf8')
    skins = [{**s, 'type': 'product', 'tab': 'skins', 'skin': s['hero']} for s in read('src/core/data/skins.json')['list']
             if (WEB / 'art/sprites' / f"{s['id']}.png").exists()  # só as que já têm arte
             and f"portrait_{s['id']} =" in sent]  # e cuja arte já está no Roblox (senão a skin sairia invisível)
    # a mesma skin com 40% de desconto, vendida só no dia em que está em oferta (Skins.promoRobux no jogo)
    promos = [{**s, 'id': f"{s['id']}_promo", 'robux': s['robux'] * 6 // 100 * 10 + 9, 'promo': True} for s in skins]
    for p in read('src/core/data/store.json')['robux'] + skins + promos:
        grant, card = p.get('grant', {}), p.get('card', {})
        if p.get('promo'):
            name, desc = f"{p['name']} (Oferta do dia)", f"Skin para {roster[p['skin']]['name']}, com desconto de oferta do dia. Muda só o visual."
        elif p.get('skin'):
            name, desc = p['name'], f"Skin para {roster[p['skin']]['name']}. Muda só o visual."
        elif p.get('hero'):
            h = p['hero']
            name = f"{roster[h['id']]['name']} ({VARIANT[h['variant']]})"
            desc = f"Herói nível {h['level']}, com a variante {VARIANT[h['variant']]}."
        elif p['tab'] == 'gold':
            name, desc = f"{number(grant['gold'])} de ouro", 'Ouro para evoluir os heróis.'
        elif p['tab'] == 'gems':
            name, desc = text[f"store.{p['id']}"], f"{number(grant['gems'])} gemas. A primeira compra vem em dobro."
        else:
            name = text[f"store.{p['id']}"]
            desc = text[f"store.{p['id']}.desc"].replace('{n}', str(card.get('gemsPerDay'))).replace('{days}', str(card.get('days')))
        out.append({**p, 'name': name, 'desc': desc})
    return out


def icon(p):
    """Ícone quadrado de 512: o desenhado em art/marca/passes (pass_icons.py), o retrato do herói ou o ícone da loja."""
    made = WEB / 'art/marca/passes' / f"{p['id']}.png"
    if made.exists():
        return made.read_bytes()
    size = 512
    im = Image.new('RGB', (size, size), '#2a1710')
    d = ImageDraw.Draw(im)
    d.rectangle((16, 16, size - 17, size - 17), fill='#' + BACK[p['tab']])
    if p.get('hero'):
        face = p['id'].removesuffix('_promo') if p.get('skin') else p['hero']['id']
        art = Image.open(ROOT.parent / 'art' / 'portraits' / f'{face}.png').convert('RGBA')
        art = art.crop(art.getbbox())
        room = size - 64
        k = room / max(art.size)
        art = art.resize((round(art.width * k), round(art.height * k)), Image.NEAREST if k > 1 else Image.LANCZOS)
    else:
        data = (ROOT / 'src/shared/Data/Icons.luau').read_text(encoding='utf8')
        cell, cols = (int(re.search(rf'\b{k} = (\d+)', data)[1]) for k in ('cell', 'cols'))
        name = 'scroll_l' if p['icon'] == 'scroll' else p['icon']
        n = int(re.search(rf'\b{name} = (\d+)', data)[1])
        sheet = Image.open(ROOT / 'build/images/ui_icons.png').convert('RGBA')
        art = sheet.crop((n % cols * cell, n // cols * cell, n % cols * cell + cell, n // cols * cell + cell))
        art = art.resize((384, 384), Image.NEAREST)
    im.paste(art, ((size - art.width) // 2, (size - art.height) // 2), art)
    out = io.BytesIO()
    im.save(out, 'PNG')
    return out.getvalue()


def existing(key, universe, kind):
    path, field, _ = KIND[kind]
    found, token = {}, ''
    while True:
        r = call(key, f'{path.format(universe)}/creator?pageSize=50' + (f'&pageToken={token}' if token else ''))
        for x in r.get(field) or []:
            found[x['name']] = x
        token = r.get('nextPageToken')
        if not token:
            return found


def price_of(x):
    return (x.get('priceInformation') or {}).get('defaultPriceInRobux')


def write_ids(ids):
    text = IDS.read_text(encoding='utf8')
    for k, v in ids.items():
        text, n = re.subn(rf'(\n\t{k} = )\d+,', rf'\g<1>{v},', text)
        if n != 1:
            raise SystemExit(f'{k} nao esta em RobuxIds.luau')
    IDS.write_text(text, encoding='utf8', newline='\n')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--teste', action='store_true')
    ap.add_argument('--icones', nargs='+', metavar='ID', help='troca o ícone destes produtos/passes que já existem')
    a = ap.parse_args()
    todo = offers()
    if a.teste:
        ICONS.mkdir(parents=True, exist_ok=True)
        for p in todo:
            (ICONS / f"{p['id']}.png").write_bytes(icon(p))
            print(f"  {'passe  ' if p['type'] == 'pass' else 'produto'} {p['robux']:>4} Robux  {p['name']}: {p['desc']}")
        print(f'{len(todo)} itens. Icones em {ICONS}')
        return
    v = env('ROBLOX_UNIVERSE_ID')
    key, universe = v['ROBLOX_API_KEY'], v['ROBLOX_UNIVERSE_ID']
    ids = {}
    try:
        have = {k: existing(key, universe, k) for k in KIND}
        # números já anotados no jogo: um produto que mudou de nome (ex.: "8.000 de ouro" -> "100.000 de ouro")
        # é renomeado em vez de criar outro
        known = {k: int(v) for k, v in re.findall(r'\n\t(\w+) = (\d+),', IDS.read_text(encoding='utf8')) if int(v) > 0}
        for p in todo:
            path, _, field = KIND[p['type']]
            # o número anotado vem primeiro: o nome sozinho pode ser o de outro produto (ex.: o "100.000 de ouro" antigo)
            old = next((x for x in have[p['type']].values() if int(x[field]) == known[p['id']]), None) if p['id'] in known else None
            old = old or have[p['type']].get(p['name'])
            note = 'ja existia'
            if old and (old.get('name') != p['name'] or (old.get('description') or '') != p['desc']):
                body, ctype = form({'name': p['name'], 'description': p['desc']})
                call(key, f'{path.format(universe)}/{old[field]}', body, ctype, method='PATCH')
                note = f"nome/descricao atualizados (era {old.get('name')})"
                time.sleep(0.5)
            if not old:
                # Cria sem ícone e põe o ícone num segundo pedido: com os dois juntos o Roblox às vezes só responde
                # "upstream request timeout" e nada é criado. Sem ícone a compra funciona igual (aparece o padrão).
                body, ctype = form({'name': p['name'], 'description': p['desc'], 'isForSale': 'true', 'price': str(p['robux'])})
                old, note = call(key, path.format(universe), body, ctype, once=True), 'criado'
                time.sleep(0.5)
                body, ctype = form({}, 'imageFile', f"{p['id']}.png", 'image/png', icon(p))
                try:
                    call(key, f'{path.format(universe)}/{old[field]}', body, ctype, method='PATCH', once=True, tries=1)
                except Refused:
                    note += ', SEM ICONE (o Roblox recusou; da para pôr depois no painel)'
                time.sleep(0.5)
            elif price_of(old) != p['robux'] or not old.get('isForSale'):
                body, ctype = form({'isForSale': 'true', 'price': str(p['robux'])})
                call(key, f'{path.format(universe)}/{old[field]}', body, ctype, method='PATCH')
                note += f" preco {price_of(old)} -> {p['robux']}"
                time.sleep(0.5)
            if a.icones and p['id'] in a.icones and 'criado' not in note:  # quem acabou de ser criado já foi com o ícone
                body, ctype = form({}, 'imageFile', f"{p['id']}.png", 'image/png', icon(p))
                call(key, f'{path.format(universe)}/{old[field]}', body, ctype, method='PATCH', once=True, tries=1)
                note += ', icone novo'
                time.sleep(0.5)
            ids[p['id']] = int(old[field])
            write_ids(ids)
            print(f"  {p['name']} -> {old[field]} ({note})")
    except Refused as e:
        raise SystemExit(f'ERRO: {e}\nO que ja foi criado esta anotado. Corrija e rode de novo: nada sai repetido.') from None
    print('Pronto. Agora: node tools/roblox/build_place.mjs e publique de novo.')


if __name__ == '__main__':
    main()
