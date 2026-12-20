# Publicar o jogo e ligar as compras

Faça isto depois de testar no Studio ([COMO-TESTAR.md](COMO-TESTAR.md)).

## 1. Publicar (ainda privado)

1. No Studio, pare o teste (Shift+F5) antes de publicar.
2. **File → Publish**. Na janela Game details, preencha:
   - **Icon**: `art/marca/publicar/icone.png`
   - **Thumbnail**: `art/marca/publicar/capa.jpg` (o limite é 3 MB)
   - **Name**: Brainrot Pixel
   - **Genre**: RPG. **Subgenre**: Action RPG. Só dá para trocar a cada 30 dias.
   - **Description**: o texto abaixo.
3. **Save**. O jogo nasce fechado: só entra quem pode editar.
4. Entre pelo aplicativo do Roblox, no computador e no celular. Jogue, saia, volte e confira se o progresso ficou.

Texto da descrição:

    🔥 A INTERNET ESTÁ MORRENDO. Il Lag, o vírus que fala travando, está apagando os memes um por um, e os brainrots já esqueceram quem são.

    Sobrou você. E 3 caixas de pizza fechadas. Dentro delas está o seu primeiro time!

    ⚔️ Junte 48 brainrots em pixel art: um tubarão de tênis, um crocodilo que virou bombardeiro, uma xícara ninja com duas espadas...

    Vença 5 capítulos, da praia até o céu. No fim de cada um te espera um chefe corrompido pelo vírus.

    👹 A cada 30 minutos, um CHEFE GIGANTE invade o servidor. Sozinho é muito difícil. Chame todo mundo!

    E no modo infinito as ondas nunca acabam. Até qual você aguenta?

    🎁 São 7 prêmios, um por dia. Faltou um dia? Você não perde nada. Tem armas, missões e skins também.

    Computador, celular, tablet e console (PS4, PS5 e Xbox). Em português.
    Interface: arte da Intelfy, inspirada em Anime Pixel Legends.

    Abra a primeira caixa. O Il Lag já está carregando...

Em inglês (Creator Hub → Localização → inglês, ou no lugar do texto acima):

    🔥 THE INTERNET IS DYING. Il Lag, a virus that talks in glitches, is deleting the memes one by one, and the brainrots have forgotten who they are.

    Only you are left. And 3 closed pizza boxes. Your first team is inside!

    ⚔️ Collect 48 pixel-art brainrots: a shark in sneakers, a crocodile turned bomber plane, a ninja coffee cup with two swords...

    Beat 5 chapters, from the beach to the sky. A boss corrupted by the virus waits at the end of each one.

    👹 Every 30 minutes, a GIANT BOSS invades the server. It's really hard alone. Call everyone!

    And in Infinite mode the waves never end. How far can you go?

    🎁 7 rewards, one per day. Missed a day? You lose nothing. Weapons, quests and skins too.

    PC, mobile, tablet and console (PS4, PS5 and Xbox). Game text in Portuguese.

    Open the first box. Il Lag is already loading...

No Studio, o teste só salva o progresso com **File → Experience Settings → Security → Enable Studio Access to API
Services** ligado. Depois que o jogo abrir ao público, deixe desligado: o teste mexeria no progresso de verdade.

## 2. Dar mais permissões à chave

1. Em https://create.roblox.com, abra o seu jogo. Copie o **Universe ID** e o **Place ID** (no menu "..." do jogo)
   para `ROBLOX_UNIVERSE_ID` e `ROBLOX_PLACE_ID`, no arquivo `roblox/.env`.
2. Em https://create.roblox.com/dashboard/credentials, edite a chave e acrescente, só para este jogo:
   - **Developer Products**: leitura e escrita
   - **Game Passes**: leitura e escrita
   - **Universes**: leitura e escrita (**universe:write**, para liberar Console automaticamente) e publicar a experiência (**universe:publish**)

## 3. Criar os produtos em Robux

    python tools/roblox/products.py --teste
    python tools/roblox/products.py

O primeiro só mostra a lista dos itens (passes, pacotes e skins com arte pronta), com nome e preço, e grava os ícones em `roblox/build/produtos`. O segundo
cria tudo no Roblox e anota os números em `src/shared/Data/RobuxIds.luau`. Pode rodar de novo sem repetir nada.

Para mudar um preço, altere `referencia/src/core/data/store.json`, rode `node tools/roblox/gen_data.mjs` e depois o segundo
comando. Não troque o nome dos itens no painel: é por ele que o script sabe o que já existe.

Enquanto um item não tem número, o botão dele diz "Em breve" e nada é vendido. Passe comprado no site do Roblox é
entregue quando o jogador entra.

## 4. Publicar de novo, sem abrir o Studio

    python tools/roblox/publish.py

Monta o jogo e publica. Serve para toda atualização daqui para a frente. Quem já está jogando continua na versão
antiga até o servidor dele reiniciar.

## 5. Abrir para todo mundo

Regras do Roblox lidas em 14/12/2026 (create.roblox.com/docs, páginas "Create and publish games" e "Roblox Kids and
Select"):

| Quem entra | O que o Roblox pede |
|---|---|
| 16 anos ou mais | Conta em dia, com mais de 2 dias, idade verificada (rosto ou documento) e a primeira pergunta do questionário |
| Todas as idades | Tudo acima, documento (se o dono tem 18 ou mais), verificação em 2 etapas, questionário completo, 1.000 Robux (devolvidos depois) ou 2 meses de Roblox Plus/Premium, e 100 jogadores frequentes de 16+ em 60 dias |

Para abrir: **File → Publish** de novo → **Continue** → questionário → **Publish**. Antes disso:

- No questionário, diga que há **itens aleatórios pagos**: gemas compradas com
  Robux podem virar invocação. As chances já aparecem no jogo, em Ver chances.
- Em país que proíbe isso, o jogo esconde sozinho tudo o que dá gemas ou invocações por Robux.
- Faça uma compra pequena de teste com o jogo publicado e confira se o item chegou.
- Entre pelo celular e confira os toques e o tamanho da tela.
- Os personagens são memes de terceiros. Se alguém reclamar de um, desligue-o em `src/shared/Data/HeroSwitch.luau`.

## 6. Respostas do questionário de conteúdo

Conferidas no jogo em 14/12/2026. Se uma atualização mudar alguma, responda de novo (Creator Hub → Publish settings →
Content ratings).

- **Violência:** sim. Contra não humanos, mundo de fantasia, estilo arcade antigo (pixel art), reação irreal, violência
  direta, com frequência e de longe. Sem sangue e sem cenas macabras.
- **Medo:** sim, só elementos assustadores (monstros irreais, skins de olhos brilhantes), com pouca frequência.
- **Sexualidade, apostas, palavrões, álcool/tabaco/drogas, humor grosseiro:** não.
- **Compras digitais:** sim. **Itens aleatórios pagos:** sim. **Dinheiro de verdade ou NFT:** não.
- **Diversos:** conversa entre jogadores, bloquear, denunciar e moderação do chat: sim (são do próprio Roblox). Só
  convidados, localização, símbolos proibidos, Coreia, terrorismo e crimes: não.
- **Perguntas da Roblox:** não em todas.
