# Brainrot Pixel no Roblox

Versão Roblox do Brainrot Pixel: computador, celular, tablet e console (PS4, PS5 e Xbox).
A versão web fica em outro repositório, o brainrot-pixel.

## Pastas

- `roblox/` o jogo: código Luau (`src/`), testes (`tests/`), UI (`assets/`) e os guias
  [COMO-TESTAR](roblox/COMO-TESTAR.md), [PUBLICAR](roblox/PUBLICAR.md) e [CONTINUAR](roblox/CONTINUAR.md).
- `tools/roblox/` montar o jogo, cortar e enviar as imagens, criar os produtos e publicar.
- `art/` artes originais em tamanho cheio (brainrots, fundos, skins, armas, marca, vídeos).
- `referencia/` os arquivos da web que as ferramentas leem (regras, textos, desenhos dos ícones). Veja o LEIA-ME de lá.

## Começar

    npm install
    node tools/roblox/build_place.mjs

Abra `roblox/build/BrainrotPixel.rbxlx` no Roblox Studio e aperte F5. O resto está em
[roblox/COMO-TESTAR.md](roblox/COMO-TESTAR.md).

## Console

Funciona com controle de PlayStation e Xbox: cursor virtual, Bolinha/B volta, L1/R1 trocam abas, Triângulo/Y invoca,
Quadrado/X abre Heróis, L2 pausa e R2 solta o Especial. O `python tools/roblox/publish.py` liga o Console nos
dispositivos do jogo (precisa da permissão `universe:write` na chave), ou marque **Console** em Creator Hub →
Configurações → Access → Playable Devices. O Roblox só libera o jogo nos consoles com a classificação de conteúdo
(questionário de Maturity & Compliance) preenchida.
