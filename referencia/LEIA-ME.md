# Referência (veio da versão web)

Só os arquivos da web que as ferramentas do Roblox leem. Não é o site: ele fica no repositório brainrot-pixel.

- `src/core/` regras em JS e os números do jogo (`data/*.json`). `node tools/roblox/gen_data.mjs` transforma os JSON
  em `roblox/src/shared/Data/*.luau`, e `node tools/roblox/gen_cases.mjs` roda estas regras para o teste
  `tests/parity` conferir que o Luau dá o mesmo resultado.
- `src/i18n/pt.json` textos (viram `TextPt.luau`).
- `src/ui/PixelIcon.jsx`, `src/ui/kit.jsx`, `src/ui/story/StoryScreens.jsx`, `src/render/worldmap.js` desenhos dos
  ícones, da pizza de energia, dos retratos dos diálogos e da névoa do mapa (`node tools/roblox/icons.mjs`).
- `public/assets/roster.json` e `manifest.json` lista dos brainrots e quadros das animações.

As regras do Roblox já não são iguais às da web (invocação com ouro, Super Chefe de 30 em 30 minutos...).
Mudou uma regra que vale nas duas versões? Mude aqui e no repositório da web.
