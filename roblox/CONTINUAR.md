# Continuar em outro PC

O jogo do Roblox está no ramo `roblox` deste repositório. O site continua no `main`.

## Preparar (uma vez)

Precisa de Git, Node 20 ou mais novo, Python 3.12 ou mais novo e Roblox Studio. No terminal:

    git clone -b roblox https://github.com/magnothe/brainrot-pixel.git
    cd brainrot-pixel
    pip install pillow numpy
    python tools/roblox/slice_art.py
    python tools/roblox/extra_art.py
    node tools/roblox/icons.mjs
    python tools/roblox/weapons_art.py
    python tools/roblox/audio.py

Se o projeto já estiver no PC, troque as duas primeiras linhas por `git fetch` e `git checkout roblox`.

Os cinco últimos comandos recriam as imagens e os sons (cerca de 300 MB), que não vão para o GitHub.
Depois siga o [COMO-TESTAR.md](COMO-TESTAR.md) a partir do passo 2 (chave, envio, montar e F5).

Depois do envio, guarde no GitHub a pasta `roblox/assets` e, em `roblox/src/shared/Data`, `ImageIds.luau` e
`AudioIds.luau`: eles dizem o que já está no Roblox e evitam enviar tudo de novo. O `roblox/.env` (a chave) nunca vai.

## Onde paramos

| Etapa | O que é | Situação |
|---|---|---|
| R1 | Modo infinito, HUD, save, baú do descanso | Código pronto, falta testar no Studio |
| R2 | Invocação, revelação, tela de Heróis, variantes | Código pronto, falta testar no Studio |
| R3 | História: mapa, fases, diálogos, seta de Jogar | Código pronto, falta testar no Studio |
| R4 | Loja e Robux, missões, Bolsa, configurações | Código pronto, falta testar no Studio e criar os produtos (`products.py`) |
| R5 | Som | Código pronto, falta enviar e ouvir no Studio |
| R5 | Segunda fonte | No Studio, procurar "Pixelify Sans" no seletor de fontes; se existir, trocar em `client/Theme.luau` |
| R6 | Chefe da hora, armas, passe, 5× e skins | Código pronto, falta testar no Studio e fazer as artes no Gemini ([armas](../art/armas/LEIA-ME.md), [skins](../art/skins/LEIA-ME.md)) |
| R5 | Publicação | Passo a passo em [PUBLICAR.md](PUBLICAR.md) |

## Decisões

- Igual à web: mesma jogabilidade e mesmas artes, com qualidade maior onde der. Parar a cada etapa para testar.
- Conta pessoal do Roblox, não grupo. Os 48 heróis entram; cada um desliga em `src/shared/Data/HeroSwitch.luau`.
- O servidor decide tudo (luta, sorteio, preço, save). O cliente recebe a semente da onda e repete a mesma luta.
- Pedidos do jogador ficam em `src/server/Actions.luau`, sempre conferidos. Regras em `src/shared/Core`, iguais às de
  `referencia/src/core` (a cópia em JS que veio da web). Os arquivos gerados em `src/shared/Data` dizem no topo qual comando os refaz.
- Itens aleatórios pagos: onde a lei proíbe, `server/Payments.luau` (PolicyService) não vende gemas nem invocações.
- Compra em Robux só é confirmada depois de gravada no save; o mesmo recibo nunca entrega duas vezes.
- Chefe da hora, armas e skins só existem no Roblox. Passe e velocidades valem nos dois. Números em `referencia/src/core/data`:
  `event.json`, `weapons.json`, `skins.json` e `store.json`; depois de mudar, `node tools/roblox/gen_data.mjs`.
- Armas não são vendidas nem sorteadas por Robux: só caem lutando. Skins não mudam a força.
- O chefe soma vida conforme quem entra e o tempo lutado, e só cai com alguém ainda na luta. Se mudar a força dos
  heróis, confira `hpPerAtk` com `.tools/lune run tests/boss_calib`.
- Sons: os mesmos da web, gerados por `tools/roblox/audio.py`. Todos os efeitos ficam num arquivo só por causa do
  limite de envios de áudio.

## Testes sem o Studio (opcional)

Precisam do Lune (0.11.2) em `roblox/.tools/`. Dentro de `roblox/`:

    .tools/lune run tests/parity
    .tools/lune run tests/smoke

O primeiro compara as regras com as de `referencia/`. O segundo joga numa imitação do Roblox e toca nos botões.
