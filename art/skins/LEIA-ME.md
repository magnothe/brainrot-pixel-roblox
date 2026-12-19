# Skins

Só no Roblox e só visuais. Seis já estão na loja como "Em breve" (Tralalero, Tung Tung, Bombardiro, Cappuccino, Ballerina
e Brr Brr). As outras 42 têm prompt pronto e entram em `referencia/src/core/data/skins.json`, com preço, quando a arte chegar.

## Fazer uma skin

1. Rode `python tools/roblox/skin_prompts.py` (uma vez por PC) e abra no navegador `art/skins/animar.html` (as que já têm
   visual, com fotos e prompt de conserto) ou `art/skins/prompts.html` (todos os 48).
2. Em uma conversa nova do Gemini, anexe a imagem mostrada (ou as duas, na ordem), cole o prompt e envie.
3. Salve como `tudo.png` na pasta indicada. Se quiser, ponha também um `retrato.png`; sem ele, a carta usa o corpo inteiro.

Monte e envie:

    python tools/roblox/skin_art.py
    python tools/roblox/slice_art.py
    python tools/roblox/extra_art.py
    node tools/roblox/icons.mjs
    python tools/roblox/weapons_art.py
    python tools/roblox/upload_art.py
    python tools/roblox/products.py         (cria a skin na loja de Robux)

O primeiro comando avisa se alguma linha veio com quadro faltando ou com bonecos encostados.

Para mudar um visual, edite `visuais.txt` e rode de novo o `skin_prompts.py`.

## Se a folha única não sair boa

O montador também aceita 5 imagens separadas, com mais detalhe por quadro: `move.png`, `fight.png`, `react.png`,
`spawn.png` e `retrato.png`. Abra uma conversa nova, anexe o `corpo.png` da skin e depois `art/sprites/<brainrot>.png`
(no Tralalero, só o `corpo.png`) e mande os prompts abaixo, um por vez. Troque a cor do fundo pela da tabela em
`visuais.txt`.

## Prompt 1: salvar como `move.png`

```
A PRIMEIRA imagem é o meu personagem, com o visual final. A segunda, se houver, é a folha de animação da versão antiga dele: copie só as poses, nunca a roupa nem as cores.

Faça uma folha de animação do personagem da PRIMEIRA imagem, idêntico a ela em todos os quadros: mesmo rosto, cores, acessórios, proporções e pixel art com contorno escuro.

Uma imagem na horizontal (16:9) com 2 linhas:
LINHA 1, exatamente 6 quadros: parado, respirando de leve. O primeiro quadro é a pose da imagem que anexei.
LINHA 2, exatamente 6 quadros: andando, um ciclo completo de passos. Se ele voa, voando para a frente.

REGRAS:
- Sempre virado para a DIREITA.
- Mesmo tamanho em todos os quadros, com os pés na mesma altura dentro de cada linha.
- Desenhe os bonecos menores para sobrar bastante espaço vazio entre os quadros e entre as linhas. Nada encosta no vizinho: nem arma, nem capa, nem asa, nem cauda.
- Nenhum pedaço solto longe do corpo.
- Nenhum logotipo ou marca.
- Fundo liso verde puro #00FF00, sem chão, sem sombra, sem grade, sem texto, sem números, sem brilho borrado.
```

## Prompt 2: salvar como `fight.png`

```
Próxima folha do mesmo personagem, idêntico à PRIMEIRA imagem que anexei e com as mesmas REGRAS da folha anterior.

Uma imagem na horizontal (16:9) com 2 linhas:
LINHA 1, exatamente 6 quadros: ataque. Começa na pose parada, prepara, golpeia e volta.
LINHA 2, exatamente 8 quadros: golpe especial, mais exagerado e poderoso. Começa na pose parada, carrega, ataca com tudo e volta.

Os efeitos do golpe ficam grudados no corpo ou na arma, com borda dura. Não desenhe inimigos.
```

## Prompt 3: salvar como `react.png`

```
Próxima folha do mesmo personagem, idêntico à PRIMEIRA imagem que anexei e com as mesmas REGRAS.

Uma imagem na horizontal com 3 linhas:
LINHA 1, exatamente 3 quadros: levando um golpe.
LINHA 2, exatamente 6 quadros: caindo derrotado, até ficar deitado no chão com os olhos em X. Sem sangue e sem peças soltas.
LINHA 3, exatamente 2 quadros: comemorando a vitória. O primeiro é a pose parada, o segundo é comemorando.
```

## Prompt 4: salvar como `spawn.png`

```
Próxima folha do mesmo personagem, idêntico à PRIMEIRA imagem que anexei e com as mesmas REGRAS.

Uma imagem na horizontal (16:9) com 2 linhas:
LINHA 1, exatamente 6 quadros: chegando em cena. Começa encolhido e termina na pose parada, que é o sexto quadro.
LINHA 2, exatamente 4 quadros: atordoado, tonto, balançando, com os olhos em espiral. Sem estrelas soltas em volta.
```

## Prompt 5: salvar como `retrato.png`

```
Agora um retrato do mesmo personagem para a carta do jogo: só a cabeça e os ombros, grande, com expressão confiante, virado um pouco para a direita, no mesmo pixel art. Um desenho só. Mesmo fundo liso, sem moldura, sem texto, sem logotipo e sem brilho borrado.
```

## Quando parte da folha vem errada

Não precisa gerar tudo de novo: gere só as linhas erradas e junte as folhas com um `receita.json` na pasta da skin. Ele
diz de qual folha, linha e quadro sai cada animação. Exemplo pronto: [skin_tralalero](skin_tralalero/receita.json).
