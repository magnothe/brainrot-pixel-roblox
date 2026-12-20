--!strict
-- Pedidos do jogador. Tudo o que chega aqui é conferido antes de mexer em qualquer coisa:
-- o cliente só pede, quem decide preço, recompensa e resultado é o servidor.
local Players = game:GetService("Players")
local TeleportService = game:GetService("TeleportService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Game = require(Shared.Game)
local Achievements = require(Shared.Core.Achievements)
local Daily = require(Shared.Core.Daily)
local DailyGift = require(Shared.Core.DailyGift)
local Gacha = require(Shared.Core.Gacha)
local Heroes = require(Shared.Core.Heroes)
local Items = require(Shared.Core.Items)
local LevelRewards = require(Shared.Core.LevelRewards)
local Roster = require(Shared.Core.Roster)
local Save = require(Shared.Core.Save)
local Sell = require(Shared.Core.Sell)
local Skins = require(Shared.Core.Skins)
local Starter = require(Shared.Core.Starter)
local Store = require(Shared.Core.Store)
local Story = require(Shared.Core.Story)
local Variants = require(Shared.Core.Variants)
local Visual = require(Shared.Core.Visual)
local Weapons = require(Shared.Core.Weapons)
local BossEvent = require("./BossEvent")
local Payments = require("./Payments")
local PlayerData = require("./PlayerData")
local Session = require("./Session")

local Actions = {}

local RATE, BURST = 8, 16 -- pedidos por segundo e folga
local buckets: { [Player]: { tokens: number, last: number } } = {}

local function allow(player: Player): boolean
	local now = os.clock()
	local b = buckets[player]
	if not b then
		b = { tokens = BURST, last = now }
		buckets[player] = b
	end
	b.tokens = math.min(BURST, b.tokens + (now - b.last) * RATE)
	b.last = now
	if b.tokens < 1 then
		return false
	end
	b.tokens -= 1
	return true
end

-- Inteiro entre min e max, ou nil (recusa texto, NaN, infinito e quebrados)
local function int(v: unknown, min: number, max: number): number?
	if type(v) ~= "number" or v ~= v or v < min or v > max or v ~= math.floor(v) then
		return nil
	end
	return v
end

-- Tabela vinda do cliente, ou uma vazia (os campos são conferidos um a um)
local function fields(v: unknown): { [string]: unknown }
	return if type(v) == "table" then v :: any else {}
end

-- Id de um herói ligado que o jogador possui
local function ownedHero(save: any, id: unknown): string?
	if type(id) ~= "string" or not save.heroes[id] or not Roster.findHero(Game.roster, id) then
		return nil
	end
	return id
end

-- Mudou algo do save que a tela mostra (e talvez o time)
local function changed(player: Player)
	Session.refreshTeam(player)
	Session.sendState(player)
end

local handlers: { [string]: (Player, unknown) -> any } = {}

function handlers.ready(player)
	Session.begin(player)
	BossEvent.send(player)
	return { ok = true }
end

-- Conta nova: um dos giros grátis. Grava na hora, para sair e voltar não dar outra chance
function handlers.spinStarter(player)
	local save = PlayerData.get(player)
	local r = Starter.spin(save, {
		roster = Game.roster,
		manifestIds = Game.manifestIds,
		balance = Game.balance,
		now = PlayerData.now(),
	})
	if not r then
		return { ok = false }
	end
	Session.sendState(player)
	task.spawn(PlayerData.save, player)
	return { ok = true, result = r, left = Starter.left(save, Game.balance) }
end

-- Time montado: começa a luta
function handlers.finishStarter(player)
	if not Starter.finish(PlayerData.get(player), Game.roster, Game.balance) then
		return { ok = false }
	end
	Session.begin(player)
	task.spawn(PlayerData.save, player)
	return { ok = true }
end

function handlers.pause(player, value)
	return { ok = type(value) == "boolean" and Session.setPaused(player, value :: boolean) }
end

function handlers.speed(player, value)
	local n = int(value, 1, 5)
	return { ok = n ~= nil and n ~= 4 and Session.setSpeed(player, n) }
end

function handlers.auto(player, value)
	return { ok = type(value) == "boolean" and Session.setAuto(player, value :: boolean) }
end

function handlers.ult(player, value)
	local slot = int(value, 0, Save.TEAM_SLOTS - 1)
	return { ok = slot ~= nil and Session.ult(player, slot) }
end

-- Baú de quando o jogador esteve fora. Os passes valem; o Turbo, não.
function handlers.collectIdle(player)
	local save = PlayerData.get(player)
	local pending = save.idle.pending
	if not pending then
		return { ok = false }
	end
	local r = Store.boostReward(save, pending, PlayerData.now(), true)
	pending.gold = r.gold
	pending.xp = r.xp
	local got = Save.collectIdle(save, Game.balance)
	Session.sendState(player)
	task.spawn(PlayerData.save, player)
	return { ok = true, gold = got.gold, xp = got.xp }
end

-- Prêmio dos níveis de conta que ainda não foram pagos (o servidor sabe quais)
function handlers.claimLevel(player)
	local got = LevelRewards.claim(PlayerData.get(player), Game.balance)
	if not got then
		return { ok = false }
	end
	changed(player)
	task.spawn(PlayerData.save, player)
	return { ok = true, levels = got.levels, reward = got.reward }
end

-- { banner, count, free, luck, currency }: o sorteio e o preço são daqui
function handlers.summon(player, value)
	local v = fields(value)
	local banner = v.banner
	local count, luck = int(v.count, 1, 50), int(v.luck, 1, 100)
	local currency = if v.currency == nil then "gems" else v.currency
	if type(banner) ~= "string" or not table.find(Gacha.BANNERS, banner) or not count or not luck then
		return { ok = false }
	end
	if type(currency) ~= "string" or not table.find(Gacha.PULL_CURRENCIES, currency) then
		return { ok = false }
	end
	local save = PlayerData.get(player)
	local r = Gacha.summon(save, { banner = banner, count = count, free = v.free == true, luck = luck, currency = currency }, {
		roster = Game.roster,
		manifestIds = Game.manifestIds,
		balance = Game.balance,
		now = PlayerData.now(),
	})
	if not r.ok then
		return { ok = false, reason = r.error }
	end
	changed(player)
	return { ok = true, results = r.results, stop = Gacha.shouldStopAuto(save, r.results, Game.balance, luck, currency) }
end

-- { id, times }: gasta ouro e pergaminhos
function handlers.levelUp(player, value)
	local v = fields(value)
	local save = PlayerData.get(player)
	local id, times = ownedHero(save, v.id), int(v.times, 1, 1000)
	if not id or not times then
		return { ok = false }
	end
	local r = Heroes.levelUp(save, id, Game.balance, times)
	if r.levels > 0 then
		changed(player)
	end
	return { ok = r.levels > 0, level = save.heroes[id].level, reason = r.reason }
end

-- { team, slot, id }
function handlers.assignSlot(player, value)
	local v = fields(value)
	local save = PlayerData.get(player)
	local team, slot, id = int(v.team, 0, Save.TEAM_COUNT - 1), int(v.slot, 0, Save.TEAM_SLOTS - 1), ownedHero(save, v.id)
	if not team or not slot or not id or not Heroes.assignSlot(save, team, slot, id) then
		return { ok = false }
	end
	changed(player)
	return { ok = true }
end

-- { team, slot }
function handlers.clearSlot(player, value)
	local v = fields(value)
	local team, slot = int(v.team, 0, Save.TEAM_COUNT - 1), int(v.slot, 0, Save.TEAM_SLOTS - 1)
	if not team or not slot or not Heroes.clearSlot(PlayerData.get(player), team, slot) then
		return { ok = false }
	end
	changed(player)
	return { ok = true }
end

-- team (0..2): põe os 4 de mais poder
function handlers.bestTeam(player, value)
	local team = int(value, 0, Save.TEAM_COUNT - 1)
	if not team then
		return { ok = false }
	end
	local changedTeam = Heroes.bestTeam(PlayerData.get(player), Game.roster, team, Game.balance)
	if changedTeam then
		changed(player)
	end
	return { ok = true, changed = changedTeam }
end

function handlers.useTeam(player, value)
	local team = int(value, 0, Save.TEAM_COUNT - 1)
	if not team or not Heroes.setActiveTeam(PlayerData.get(player), team) then
		return { ok = false }
	end
	changed(player)
	return { ok = true }
end

-- { id, variant }
function handlers.variant(player, value)
	local v = fields(value)
	local save = PlayerData.get(player)
	local id, variant = ownedHero(save, v.id), v.variant
	if not id or type(variant) ~= "string" or not Variants.equipVariant(save, id, variant) then
		return { ok = false }
	end
	changed(player)
	return { ok = true }
end

-- Fechou a invocação ("summoned") ou a tela de Heróis ("teamDone")
function handlers.tutorial(player, value)
	local save = PlayerData.get(player)
	if value ~= "teamDone" and (value ~= "summoned" or (save.stats.summons or 0) == 0) then
		return { ok = false }
	end
	local ok = Story.advanceTutorial(save, value :: string)
	if ok then
		Session.sendState(player)
	end
	return { ok = ok }
end

-- { chapter, stage }: entra numa fase já liberada da História
function handlers.startStage(player, value)
	local v = fields(value)
	local chapter, stage = int(v.chapter, 1, 1e6), int(v.stage, 1, Story.STAGES_PER_CHAPTER)
	if not chapter or not stage or not Story.isStageUnlocked(PlayerData.get(player), chapter, stage) then
		return { ok = false }
	end
	return { ok = Session.startStage(player, Story.chapterById(Game.story, chapter), stage) }
end

function handlers.leaveStory(player)
	return { ok = Session.leaveStory(player) }
end

-- Diálogo já visto, para não aparecer de novo
function handlers.dialogSeen(player, value)
	if type(value) ~= "string" or not Game.story.dialogs[value] then
		return { ok = false }
	end
	Story.markDialogSeen(PlayerData.get(player), value)
	Session.sendState(player)
	return { ok = true }
end

------------------------------------------------------------ bolsa, loja e missões

local function unlocked(save: any, feature: string): boolean
	return Story.featureUnlocked(save, feature, Game.story)
end

local function today(): number
	return Daily.today(PlayerData.now())
end

-- Resposta de um "pegar": quantas gemas vieram (0 = não havia nada)
local function claimed(player: Player, gems: number): any
	if gems <= 0 then
		return { ok = false }
	end
	Session.sendState(player)
	return { ok = true, gems = gems }
end

function handlers.eat(player, value)
	if type(value) ~= "string" or not Items.eatItem(PlayerData.get(player), value) then
		return { ok = false }
	end
	Session.sendState(player)
	return { ok = true }
end

function handlers.buyOffer(player, value)
	local save = PlayerData.get(player)
	if type(value) ~= "string" or not unlocked(save, "shop") then
		return { ok = false, reason = "missing" }
	end
	local r = Daily.buyOffer(save, value, Game.roster, today(), Game.balance, PlayerData.now())
	if r.ok then
		changed(player)
	end
	return r
end

function handlers.claimFree(player)
	local save = PlayerData.get(player)
	return claimed(player, if unlocked(save, "shop") then Daily.claimFreeGems(save, today(), Game.balance) else 0)
end

function handlers.claimMission(player, value)
	local save = PlayerData.get(player)
	if type(value) ~= "string" or not unlocked(save, "missions") then
		return { ok = false }
	end
	return claimed(player, Daily.claimMission(save, value, today(), Game.balance))
end

-- Próxima etapa de uma conquista (as metas não zeram)
function handlers.claimAchievement(player, value)
	if type(value) ~= "string" then
		return { ok = false }
	end
	return claimed(player, Achievements.claim(PlayerData.get(player), value))
end

function handlers.claimAll(player)
	local save = PlayerData.get(player)
	local bonus = if unlocked(save, "missions") then Daily.claimAllBonus(save, today(), Game.balance) else nil
	return claimed(player, if bonus then bonus.gems else 0)
end

-- Carimbo do dia. Grava logo: sair e voltar não pode dar o prêmio de novo
function handlers.claimGift(player)
	local n = DailyGift.claim(PlayerData.get(player), today(), Game.balance)
	if not n then
		return { ok = false }
	end
	Session.sendState(player)
	task.spawn(PlayerData.save, player)
	return { ok = true, day = n }
end

function handlers.claimCard(player)
	return claimed(player, Store.claimCard(PlayerData.get(player), today()))
end

function handlers.buyGems(player, value)
	if type(value) ~= "string" then
		return { ok = false }
	end
	local r = Store.buyWithGems(PlayerData.get(player), value, Game.balance, PlayerData.now())
	if r.ok then
		Session.sendState(player)
	end
	return r
end

function handlers.buyRobux(player, value)
	return if type(value) == "string" then Payments.prompt(player, value) else { ok = false }
end

------------------------------------------------------------ armas, skins e chefe da hora

-- { hero, weapon }: weapon = false tira a arma
function handlers.equipWeapon(player, value)
	local v = fields(value)
	local save = PlayerData.get(player)
	local id = ownedHero(save, v.hero)
	if not id or not Weapons.equip(save, id, v.weapon) then
		return { ok = false }
	end
	changed(player)
	return { ok = true }
end

function handlers.sellWeapon(player, value)
	local gold = if type(value) == "string" then Weapons.sell(PlayerData.get(player), value) else nil
	if not gold then
		return { ok = false }
	end
	Session.sendState(player)
	return { ok = true, gold = gold }
end

function handlers.sellWeak(player)
	local n, gold = Weapons.sellWeak(PlayerData.get(player))
	if n > 0 then
		Session.sendState(player)
	end
	return { ok = n > 0, count = n, gold = gold }
end

-- Vende o herói por gemas (Core/Sell confere time, mínimo, skin, compra e se já foi vendido)
function handlers.sellHero(player, value)
	local save = PlayerData.get(player)
	local id = ownedHero(save, value)
	if not id then
		return { ok = false, reason = "notOwned" }
	end
	local r = Sell.sell(save, Roster.findHero(Game.roster, id), Game.balance)
	if r.ok then
		changed(player)
		task.spawn(PlayerData.save, player)
	end
	return r
end

-- { hero, skin }: skin = false volta ao normal
function handlers.equipSkin(player, value)
	local v = fields(value)
	local save = PlayerData.get(player)
	local id = ownedHero(save, v.hero)
	if not id or not Skins.equip(save, id, v.skin) then
		return { ok = false }
	end
	changed(player)
	return { ok = true }
end

-- Skin paga com ouro ou gemas do jogo
function handlers.buySkin(player, value)
	if type(value) ~= "string" then
		return { ok = false }
	end
	local r = Skins.buy(PlayerData.get(player), value, Game.balance, today())
	if r.ok then
		changed(player)
		task.spawn(PlayerData.save, player)
	end
	return r
end

function handlers.joinEvent(player)
	return BossEvent.join(player)
end

function handlers.leaveEvent(player)
	return { ok = BossEvent.leave(player) }
end

------------------------------------------------------------ configurações

-- { numbers, effects, shake, motion, notices, smooth }: só liga e desliga
function handlers.visual(player, value)
	local v = fields(value)
	local out = {}
	for _, k in ipairs(Visual.VISUAL_KEYS) do
		if type(v[k]) ~= "boolean" then
			return { ok = false }
		end
		out[k] = v[k]
	end
	PlayerData.get(player).settings.visual = out
	Session.sendState(player)
	return { ok = true }
end

-- Na História, ir sozinho para a próxima fase depois de vencer
function handlers.storyAuto(player, value)
	if type(value) ~= "boolean" then
		return { ok = false }
	end
	PlayerData.get(player).settings.storyAuto = value
	return { ok = true }
end

-- { volume, music }: de 0 a 1
function handlers.volume(player, value)
	local v = fields(value)
	local all, music = v.volume, v.music
	for _, n in ipairs({ all or false, music or false }) do
		if type(n) ~= "number" or not (n >= 0 and n <= 1) then -- NaN também cai aqui
			return { ok = false }
		end
	end
	local settings = PlayerData.get(player).settings
	settings.volume, settings.music = all, music
	return { ok = true }
end

function handlers.reset(player, value)
	if value ~= "apagar" then
		return { ok = false }
	end
	BossEvent.leave(player)
	PlayerData.reset(player)
	Session.restart(player)
	task.spawn(PlayerData.save, player)
	return { ok = true }
end

-- Parado há quase 20 minutos: o Roblox desconectaria o jogador. Grava e leva ele para um servidor novo do mesmo
-- jogo, onde a luta continua (o servidor novo espera a trava do save sair deste). No Studio não há teleporte.
local moving: { [Player]: boolean } = {}

function handlers.stayOnline(player)
	if Game.studio then
		return { ok = false, reason = "studio" }
	end
	if moving[player] then
		return { ok = true }
	end
	moving[player] = true
	PlayerData.save(player)
	local ok, err = pcall(function()
		TeleportService:TeleportAsync(game.PlaceId, { player })
	end)
	if not ok then
		moving[player] = nil
		warn(`[stayOnline] teleporte falhou: {err}`)
		return { ok = false }
	end
	return { ok = true }
end

-- O que dá para pedir antes de o time inicial estar pronto
local BEFORE_TEAM = { ready = true, spinStarter = true, finishStarter = true, visual = true, volume = true }

function Actions.init(action: RemoteFunction)
	action.OnServerInvoke = function(player: Player, name: unknown, value: unknown): any
		if not allow(player) then
			return { ok = false, reason = "rate" }
		end
		local handler = if type(name) == "string" then handlers[name] else nil
		if not handler then
			return { ok = false }
		end
		-- "ready" pode chegar antes de o save terminar de carregar
		local deadline = os.clock() + 60
		while not PlayerData.get(player) do
			if name ~= "ready" or not player.Parent or os.clock() > deadline then
				return { ok = false, reason = "loading" }
			end
			task.wait(0.2)
		end
		if not BEFORE_TEAM[name :: string] and Starter.needed(PlayerData.get(player)) then
			return { ok = false, reason = "starter" }
		end
		return handler(player, value)
	end
	Players.PlayerRemoving:Connect(function(player)
		buckets[player] = nil
		moving[player] = nil
	end)
end

return Actions
