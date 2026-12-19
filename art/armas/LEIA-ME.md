# Armas (utensílios)

A folha do Gemini é `folha.png`. Enquanto ela não é enviada ao Roblox, o jogo mostra desenhos provisórios. Para refazer:

1. Gere a folha com o prompt abaixo e salve como `art/armas/folha.png`.
2. Confira a ordem: 5 por linha, 2 linhas, sem trocar ninguém de lugar.
3. Rode `python tools/roblox/weapons_art.py` (sempre depois do `slice_art.py`) e envie com `python tools/roblox/upload_art.py`.

O fundo verde sai sozinho. Os nomes, bônus e chances ficam em `referencia/src/core/data/weapons.json`.

## Prompt

```
Crie UMA imagem só, na horizontal (proporção 5:2, ou 16:9 se não der), com 10 armas de videogame em pixel art: 5 colunas e 2 linhas, todas as células do mesmo tamanho.

ESTILO: pixel art detalhada de jogo mobile, contorno escuro grosso, 3 ou 4 tons de sombra por cor, luz vindo de cima à esquerda, cores vivas, aparência cômica e épica. As 10 devem parecer do mesmo jogo.

REGRAS:
- Fundo liso verde puro #00FF00 em toda a imagem. Sem degradê, sem chão, sem sombra, sem linhas de grade.
- Uma arma por célula, centralizada, inteira, com bastante espaço vazio em volta. Nada encosta na arma vizinha nem na borda.
- Cada arma inclinada em 45 graus, com o cabo embaixo à esquerda e a ponta em cima à direita.
- Todas ocupam quase o mesmo tamanho, cerca de 70% da célula.
- Nada de verde nas armas. Sem texto, números, molduras, mãos ou personagens.
- Fogo, raio e fumaça ficam grudados na arma, com borda dura. Sem brilho borrado em volta.

LINHA 1, da esquerda para a direita:
1. Colher de pau velha de cozinha italiana, madeira gasta com uma rachadura e um pano xadrez vermelho amarrado no cabo. Simples.
2. Tampa de panela de alumínio usada como escudo, amassada, com puxador vermelho. Simples.
3. Rolo de macarrão de madeira clara com cabos vermelhos, farinha grudada e dois anéis de ferro com rebites.
4. Chinelo de dedo azul-claro voador, com duas asinhas brancas nas laterais e sola de borracha marcada.
5. Espada feita de baguete: lâmina de pão dourado e crocante com cortes em cima, guarda de ferro roxo e cabo de couro.

LINHA 2, da esquerda para a direita:
6. Cafeteira italiana moka de metal prateado que é um vulcão: rachaduras de lava laranja no corpo e café em erupção saindo do bico, cabo preto.
7. Taco de madeira maciça enfaixado, com faixas douradas, espinhos de ouro e um olho místico esculpido na madeira. Lendário.
8. Cortador de pizza gigante: a roda é uma serra circular de aço com dentes afiados e fios em brasa, cabo dourado com joia vermelha. Lendário.
9. Tridente de ouro com três pontas, espaguete enrolado nas pontas como serpentes, almôndega em chamas no centro e cabo vermelho-escuro com runas. Mítico, o mais elegante da folha.
10. Martelo de guerra colossal: cabeça de metal roxo-escuro com circuitos azuis acesos e um botão de "play" no centro, cabo de cabos trançados e raios azuis grudados na cabeça. Mítico, o mais poderoso da folha.
```
