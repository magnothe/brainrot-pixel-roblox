--!strict
-- Entrada única do cliente: monta a tela, recebe as ondas do servidor e desenha.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Game = require(Shared.Game)
local Net = require(Shared.Net)
local BossFight = require(Shared.Core.BossFight)
local DailyGift = require(Shared.Core.DailyGift)
local Replay = require(Shared.Core.Replay)
local Starter = require(Shared.Core.Starter)
local Store = require(Shared.Core.Store)
local Story = require(Shared.Core.Story)
local Visual = require(Shared.Core.Visual)
local Text = require(Shared.Text)
local Arena = require("./Arena")
local BattleView = require("./BattleView")
local Clock = require("./Clock")
local Console = require("./Console")
local Economy = require("./Economy")
local EventScreen = require("./EventScreen")
local GiftScreen = require("./GiftScreen")
local HeroesScreen = require("./HeroesScreen")
local Hud = require("./Hud")
local Images = require("./Images")
local Kit = require("./Kit")
local LevelPrize = require("./LevelPrize")
local Settings = require("./Settings")
local Leaderboard = require("./Leaderboard")
local LuckyBurst = require("./LuckyBurst")
local Sfx = require("./Sfx")
local Stage = require("./Stage")
local StarterScreen = require("./StarterScreen")
local StoreScreen = require("./StoreScreen")
local StoryFlow = require("./StoryFlow")
local Summon = require("./Summon")
local WeaponReveal = require("./WeaponReveal")
local WeaponView = require("./WeaponView")
local Theme = require("./Theme")

local t = Text.t
local STEP = Game.balance.timing.step
local TICKS = 1 / STEP -- passos por segundo em 1×
local DELAY = 0.15 -- o desenho anda um pouco atrás do servidor, para as ordens chegarem antes do passo delas
local JUMP = 2.5 -- segundos de atraso a partir dos quais a luta pula direto para o ponto certo
local MAX_WAIT = 8 -- o máximo que uma onda espera pelas imagens

local root = Stage.init()
Console.init()
local loading = Kit.text(root, t("common.loading"), 0, 340, 1280, 40, { size = 24, color = Theme.white, outline = 2 })
loading.ZIndex = 20
Kit.initToasts(root)

local action, feed = Net.wait()

-- opções visuais: uma tabela só, lida por todos
local visual = Visual.visualOf(nil)
local view = BattleView.new(root, visual)
local INFINITE_SCENE = "piazza_arena"
local SPEEDS = { 1, 2, 3, 5 }
local scene = INFINITE_SCENE
Arena.set(view.arena, scene)
Images.load("ui", { "ui_icons", "ui_pack", "ui_pizza", "ui_cloth", "ui_glow", "ui_rays", "ui_rays_mythic", "ui_speakers", "ui_fog" })

type Wave = {
	info: any,
	replay: any,
	tickF: number, -- passo desenhado (com fração)
	clockTick: number, -- último passo conhecido do servidor...
	clockAt: number, -- ...e quando ele chegou
	finish: any, -- resultado mandado pelo servidor, mostrado quando a luta da tela termina
	waited: number,
	started: boolean,
}

local current: Wave? = nil
local upcoming: Wave? = nil
local control = { speed = 1, paused = false, auto = true }
local save: any = nil
local hud: any
local event: any -- chefe da hora
local speedHint = false

------------------------------------------------------------ pedidos ao servidor

local function ask(name: Net.ActionName, value: any): any
	local ok, result = pcall(function()
		return action:InvokeServer(name, value)
	end)
	return if ok and type(result) == "table" then result else { ok = false }
end

-- Uma tela por vez por cima da batalha. done = passo do tutorial que ela conclui ao fechar; arg = aba inicial.
local open: any = nil
local flow: any -- telas da História
local openStore, openHeroes
local covered = false -- um mapa da História cobre a tela inteira

local function openScreen(module: any, done: string?, arg: string?)
	if open or not save then
		return
	end
	open = module.open({
		root = root,
		visual = visual,
		save = function()
			return save
		end,
		ask = ask,
		shop = openStore,
		heroes = openHeroes,
		onClose = function()
			open = nil
			hud.layer.Visible = not covered
			if done then
				task.spawn(ask, "tutorial", done)
			end
		end,
	}, arg)
	hud.layer.Visible = not covered and (module == Summon or module == Settings or module == GiftScreen or module == Leaderboard) -- as outras cobrem tudo
end

local function closeOpen()
	if open then
		open:close()
	end
end

function openStore(tab: string?)
	closeOpen()
	openScreen(StoreScreen, nil, tab)
end

function openHeroes()
	closeOpen()
	openScreen(HeroesScreen, "teamDone")
end

-- Tela que a História libera: abre, ou avisa em que capítulo ela libera
local function openGated(feature: string, module: any)
	if save and not Story.featureUnlocked(save, feature, Game.story) then
		Kit.toast(t("story.lockedFeature", { name = t(`menu.{feature}`), n = Story.featureChapter(feature, Game.story) }))
	else
		openScreen(module)
	end
end

flow = StoryFlow.new({
	root = root,
	visual = visual,
	save = function()
		return save
	end,
	ask = ask,
	openTeam = openHeroes,
	onCover = function(on: boolean)
		covered = on
		hud.layer.Visible = not on
	end,
})

local function refreshControls()
	hud:setControls(control.speed, control.paused, control.auto)
end

local function doPause()
	ask("pause", not control.paused)
end

local function doSpeed()
	if current and current.info.mode == "event" then
		Kit.toast(t("event.speed", { n = control.speed }))
		return
	end
	local max = if save then Store.maxSpeed(save) else 1
	local n = SPEEDS[(table.find(SPEEDS, control.speed) or 0) % #SPEEDS + 1]
	if n > max then
		n = 1
		if not speedHint then -- lembra uma vez só que dá para ir mais rápido
			speedHint = true
			Kit.toast(t("battle.speedLocked"))
		end
	end
	ask("speed", n)
end

local function doAuto()
	ask("auto", not control.auto)
end

local function doSummon()
	openScreen(Summon, "summoned")
end

local function doManualUlt()
	if control.auto or not current then
		return
	end
	for _, u in ipairs(current.replay.battle.units) do
		if u.side == "player" and u.alive and u.energy >= 100 then
			ask("ult", u.slot)
			return
		end
	end
end

hud = Hud.new(root, visual, {
	pause = doPause,
	speed = doSpeed,
	auto = doAuto,
	ult = function(slot: number)
		ask("ult", slot)
	end,
	collectIdle = function()
		local r = ask("collectIdle", nil)
		if r.ok then
			Kit.toast(`+{Text.number(r.gold)} ouro · +{Text.number(r.xp)} XP`, true)
		end
	end,
	summon = doSummon,
	heroes = openHeroes,
	bag = function()
		openScreen(Economy.Bag)
	end,
	shop = function()
		openGated("shop", Economy.Shop)
	end,
	missions = function()
		openGated("missions", Economy.Missions)
	end,
	gift = function()
		openScreen(GiftScreen)
	end,
	store = openStore,
	settings = function()
		openScreen(Settings)
	end,
	top = function()
		openScreen(Leaderboard)
	end,
	event = function()
		if save and not open then
			event:openWindow()
		end
	end,
	play = function()
		flow:openPlay()
	end,
	leave = function()
		if current and current.info.mode == "story" then
			flow:confirmLeave(current.info.chapter)
		elseif current and current.info.mode == "event" then
			ask("leaveEvent")
		end
	end,
} :: Hud.Callbacks)
hud.layer.Visible = false
event = EventScreen.new({
	root = root,
	side = hud.side,
	ask = ask,
	busy = function()
		return current ~= nil and current.info.mode == "story"
	end,
})
Console.setBase(hud.layer, function()
	return hud:defaultFocus()
end)

------------------------------------------------------------ mensagens do servidor

local function note(text: string, good: boolean?)
	if visual.notices then
		Kit.toast(text, good)
	end
end

-- Arma que caiu nesta vitória
local function showWeapon(got: any)
	if not got then
		return
	end
	if got.id and WeaponReveal.worth(got) then -- arma boa: a tela para um instante para mostrar
		WeaponReveal.show(root, got, visual.motion)
	elseif got.id then
		Sfx.play("claim")
		note(t("weapon.got", { name = WeaponView.name(got.kind), n = got.grade }), true)
	end
	if got.gold then
		note(t("weapon.full", { n = Text.number(got.gold) }))
	end
end

local function showFinish(w: Wave)
	local f = w.finish
	if not f then
		return
	end
	w.finish = nil
	view:onEvent(f, w.replay.battle)
	showWeapon(f.weapon)
	if f.type == "stageWin" or f.type == "stageLose" then
		flow:finished(f)
		if f.reward and f.reward.levelUps > 0 then
			Sfx.play("levelUp")
			Kit.toast(t("hud.levelUp", { n = save.player.level }), true)
		end
		return
	elseif f.type ~= "waveWin" then
		return
	end
	if f.levelUps > 0 then
		Sfx.play("levelUp")
		note(t("hud.levelUp", { n = save.player.level }), true)
	end
	if f.reward.lucky then -- sorte na onda: aviso grande no meio da tela
		LuckyBurst.show(root, f.reward.lucky, f.reward.gems, f.reward.freeSummons or 0, visual.motion)
	elseif f.boss then
		note(t("hud.bossReward", { gems = f.reward.gems }), true)
		if (f.reward.freeSummons or 0) > 0 then
			note(t("hud.bossFree", { n = f.reward.freeSummons }), true)
		end
	end
	for id in pairs(f.reward.items) do
		if not f.boss or id ~= Game.balance.rewards.bossItem then
			note(t("hud.item", { name = t(`item.{id}`) }))
		end
	end
end

local handlers: { [string]: (any) -> () } = {}
local starting = false -- nos giros grátis da conta nova
local entered = false -- o jogo já apareceu para este jogador
local levelClose: (() -> ())? = nil -- janela do prêmio de nível aberta

-- O Roblox desconecta quem fica 20 minutos sem mexer. Aos 17 minutos parado, o jogo grava e reconecta sozinho
-- num servidor novo, para a luta automática nunca parar. O Idled chega a cada 30 s enquanto o jogador está parado.
local AFK_LIMIT = 17 * 60
local afkAsked = false
game:GetService("Players").LocalPlayer.Idled:Connect(function(seconds: number)
	if afkAsked or seconds < AFK_LIMIT then
		return
	end
	afkAsked = true
	Kit.toast(t("afk.reconnect"), true)
	task.delay(2, function()
		local r = ask("stayOnline", nil)
		if not r.ok and r.reason ~= "studio" then
			afkAsked = false -- tenta de novo no próximo aviso, 30 s depois
		end
	end)
end)

Console.bindHud({
	canAct = function(): boolean
		return entered
			and not starting
			and not open
			and not covered
			and not flow:isOpen()
			and levelClose == nil
			and not hud.idleOpen
			and event.window == nil
	end,
	summon = function()
		if hud.home.Visible then
			doSummon()
		end
	end,
	heroes = function()
		if hud.home.Visible then
			openHeroes()
		end
	end,
	speed = doSpeed,
	auto = doAuto,
	pause = doPause,
	ult = doManualUlt,
})

function handlers.state(data)
	local first = save == nil
	save = data
	for k, v in pairs(Visual.visualOf(save.settings)) do
		visual[k] = v
	end
	Sfx.volumes(save.settings.volume or 0.8, save.settings.music or 0.6)
	if first then
		Sfx.music(scene)
	end
	hud:setState(save)
	if open then
		open:refresh()
	end
	flow:refresh()
	if Starter.needed(save) then
		if not starting then -- conta nova, ou progresso apagado: sem time ainda, nada de luta
			starting = true
			closeOpen()
			current, upcoming = nil, nil
			view:clear()
			loading.Visible = false
			openScreen(StarterScreen)
		end
		return
	end
	local newcomer = starting
	starting = false
	if not entered then
		entered = true
		task.delay(3, Images.preloadAll) -- o resto do jogo baixa aos poucos, sem atrasar a primeira luta
		control.auto = save.settings.autoUlt ~= false
		refreshControls()
		hud.layer.Visible = true
		loading.Visible = false
		if newcomer then -- acabou de montar o time: direto para a luta, sem mais janelas
			Console.focusTop()
			return
		end
		hud:openIdle(function()
			-- quem já conhece o jogo vê o prêmio do dia ao entrar; quem acabou de chegar invoca primeiro
			if save.story.tutorial ~= "summon" and not covered and DailyGift.state(save, Clock.today()).ready then
				openScreen(GiftScreen)
			else
				Console.focusTop()
			end
		end)
	end
	-- a conta subiu de nível: o prêmio aparece quando não atrapalha nada
	if not levelClose and not open and not covered and not flow:isOpen() and save.story.tutorial == "done" then
		levelClose = LevelPrize.open(save, { root = root, ask = ask }, function()
			levelClose = nil
		end)
	end
end

function handlers.bought(data)
	Sfx.play("buy")
	Kit.toast(t("store.thanks", { name = StoreScreen.offerName(data.id) }), true)
end

function handlers.event(data)
	view.sharedHp = if data.open then { hp = data.hp, max = data.hpMax } else nil
	event:update(data)
end

function handlers.eventEnd(data)
	if starting then
		return
	end
	if open then -- estava na loja ou nos Heróis: o resultado vem por cima
		closeOpen()
	end
	event:result(data)
	if (data.levelUps or 0) > 0 then
		Sfx.play("levelUp")
		Kit.toast(t("hud.levelUp", { n = save.player.level }), true)
	end
end

function handlers.wave(info)
	for _, id in ipairs(info.nextHeroes) do
		Images.loadHero(id, nil, Images.LATER) -- só aparecem na próxima onda: não passam na frente da tela
	end
	control.speed = info.speed
	control.paused = info.paused
	refreshControls()
	local replay = Replay.new(info, Game.roster, Game.balance)
	replay.commands = info.commands
	Replay.advance(replay, info.tick, true) -- onda do Infinito retomada depois da História: segue do meio
	upcoming = {
		info = info,
		replay = replay,
		tickF = info.tick,
		clockTick = info.tick,
		clockAt = os.clock(),
		finish = nil,
		waited = 0,
		started = false,
	}
end

-- A onda que o servidor está jogando agora (a tela pode ainda estar terminando a anterior)
local function live(): Wave?
	return upcoming or current
end

function handlers.waveEnd(data)
	local w = live()
	if w then
		w.finish = data
	end
end

function handlers.command(data)
	if data.kind == "auto" then
		control.auto = data.value
		refreshControls()
	end
	local w = live()
	if w then
		Replay.command(w.replay, data)
	end
end

function handlers.clock(data)
	control.speed = data.speed
	control.paused = data.paused
	refreshControls()
	local w = live()
	if w then
		w.clockTick = data.tick
		w.clockAt = os.clock()
	end
end

feed.OnClientEvent:Connect(function(kind: string, data: any)
	local h = handlers[kind]
	if h then
		h(data)
	end
end)

------------------------------------------------------------ quadro

-- Passo em que o servidor deve estar agora, menos o atraso do desenho
local function targetTick(w: Wave): number
	if control.paused then
		return w.clockTick
	end
	local rate = control.speed * TICKS
	return w.clockTick + (os.clock() - w.clockAt - DELAY) * rate
end

local function startUpcoming()
	local old = current
	local w = upcoming :: Wave
	if old and old.info.mode == w.info.mode then
		showFinish(old)
	end
	current = w
	upcoming = nil
	view:clear() -- os números das unidades recomeçam a cada onda
	local mode = w.info.mode
	local wanted = if mode == "story"
		then Story.chapterById(Game.story, w.info.chapter).bg
		elseif mode == "event" then BossFight.DATA.scene
		else INFINITE_SCENE
	if wanted ~= scene then
		scene = wanted
		Arena.set(view.arena, scene)
		Sfx.music(scene)
	end
	hud:setWave(w.info)
	event:setFighting(mode == "event")
end

local function frame(dt: number)
	local nextWave = upcoming
	if nextWave then
		local old = current
		-- deixa a tela terminar a comemoração; se ela ficou muito para trás, troca assim mesmo
		if not old or old.info.mode ~= nextWave.info.mode or Replay.isOver(old.replay) or os.clock() - nextWave.clockAt > 1 then
			startUpcoming()
		end
	end
	local w = current
	if not w then
		return
	end

	local r = w.replay
	local waiting = false
	if not w.started then
		w.waited += dt
		waiting = not (view:isReady(r.battle) and Images.isReady(`scene:{scene}`)) and w.waited < MAX_WAIT
		if not waiting then
			w.started = true
			if w.info.tick == 0 then
				view:onEvent({ type = "waveStart", wave = w.info.wave, of = w.info.of, boss = w.info.boss }, r.battle)
			end
		end
	end

	local before = w.tickF
	if not waiting then
		local target = targetTick(w)
		local gap = target - w.tickF
		if gap > JUMP * TICKS * control.speed then
			w.tickF = target
			Replay.advance(r, math.floor(target), true)
			before = target
		else
			local rate = if control.paused then 0 else control.speed * TICKS
			-- anda no ritmo do relógio e corrige a diferença aos poucos, sem nunca voltar
			w.tickF += math.max(0, rate * dt + gap * math.min(1, dt * 3))
			Replay.advance(r, math.floor(w.tickF))
		end
		for _, ev in ipairs(Replay.drain(r)) do
			view:onEvent(ev, r.battle)
		end
		if r.phase == "outro" then
			showFinish(w)
		end
	end
	view:render(r, (w.tickF - before) * STEP, dt, waiting)
	hud:update(r.battle, view.real)
end

local skipped = 0
RunService.RenderStepped:Connect(function(dt)
	if not visual.smooth then -- economia: uns 30 quadros por segundo
		skipped += dt
		if skipped < 0.03 then
			return
		end
		dt, skipped = skipped, 0
	end
	frame(math.min(dt, 0.1))
	if open then
		open:tick(math.min(dt, 0.1))
	end
	flow:tick(math.min(dt, 0.1))
	event:tick(math.min(dt, 0.1))
	if event.status then
		hud:setEvent(event.status, event:left())
	end
end)

ask("ready", nil)
