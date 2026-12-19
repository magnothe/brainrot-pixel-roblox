--!nonstrict
-- Tela principal em volta da batalha: conta, rádio, placa da onda, moedas, menu, time, baú e caixa de pizza.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Game = require(Shared.Game)
local Achievements = require(Shared.Core.Achievements)
local Daily = require(Shared.Core.Daily)
local DailyGift = require(Shared.Core.DailyGift)
local Heroes = require(Shared.Core.Heroes)
local Roster = require(Shared.Core.Roster)
local Save = require(Shared.Core.Save)
local Store = require(Shared.Core.Store)
local Story = require(Shared.Core.Story)
local Wallet = require(Shared.Core.Wallet)
local Text = require(Shared.Text)
local Clock = require("./Clock")
local Console = require("./Console")
local HeroCard = require("./HeroCard")
local Images = require("./Images")
local Kit = require("./Kit")
local Sprite = require("./Sprite")
local Stage = require("./Stage")
local Theme = require("./Theme")

local t = Text.t
local LEFT = Enum.TextXAlignment.Left

local Hud = {}
Hud.__index = Hud

export type Callbacks = {
	pause: () -> (),
	speed: () -> (),
	auto: () -> (),
	ult: (number) -> (),
	collectIdle: () -> (),
	summon: () -> (),
	heroes: () -> (),
	play: () -> (),
	leave: () -> (),
	bag: () -> (),
	shop: () -> (),
	missions: () -> (),
	gift: () -> (),
	store: (string) -> (),
	settings: () -> (),
	top: () -> (),
	event: () -> (),
}

-- Cada destino do menu com a sua cor e o seu desenho
local MENU = { { "heroes", "heroes" }, { "bag", "bag" }, { "shop", "shop" }, { "missions", "missions" } }
local RIGHT_X, TILE, GAP = 1094, 82, 6
local WIDE = TILE * 2 + GAP

-- Bolinha vermelha de aviso no canto de uma peça
local function badge(parent: Instance, x: number, y: number): any
	local dot, red = Kit.box(parent, x, y, 30, 28, 3, Theme.tomato)
	dot.ZIndex = 20
	Kit.frame(red, 0, 0, 24, 3, Theme.white, 0.5)
	dot.Visible = false
	return { dot = dot, label = Kit.text(red, "", 0, 0, 24, 22, { size = 14, color = Theme.white }) }
end

function Hud.new(root: Frame, visual: { [string]: boolean }, on: Callbacks): any
	local self: any = setmetatable({}, Hud)
	self.root = root
	self.on = on
	self.visual = visual
	local layer = Kit.frame(root, 0, 0, 1280, 720)
	layer.ZIndex = 10
	self.layer = layer
	-- cada grupo de peças encosta na sua borda da tela
	local leftTop, top, rightTop = Stage.edge(layer, -1, -1), Stage.edge(layer, 0, -1), Stage.edge(layer, 1, -1)
	self.leftBottom = Stage.edge(layer, -1, 1)
	local home = Kit.frame(layer, 0, 0, 1280, 720) -- tudo o que só aparece fora da História
	self.home = home
	local homeLeft, homeRight, homeCorner = Stage.edge(home, -1, -1), Stage.edge(home, 1, -1), Stage.edge(home, 1, 1)

	local function soon(name: string): () -> ()
		return function()
			Kit.toast(t("menu.soonV2", { name = name }))
		end
	end

	-- nível da conta
	local account = Kit.frame(leftTop, 16, 12, 236, 40)
	local _, accountIn = Kit.box(account, 0, 0, 236, 40, 3, Theme.nightDark)
	local level = Kit.frame(accountIn, 0, 0, 76, 34, Theme.gold)
	Kit.shade(level, Theme.slab.gold[1], Theme.slab.gold[2])
	self.accountLv = Kit.text(level, "", 0, 0, 76, 33, { size = 17, pixel = true })
	Kit.frame(accountIn, 76, 0, 3, 34, Theme.ink)
	self.accountXp = Kit.bar(accountIn, 87, 8, 134, 18, Theme.aqua)
	self.accountXpText = Kit.text(accountIn, "", 87, 8, 134, 17, { size = 12, color = Theme.white, outline = 1.5, pixel = true })
	-- controles da luta
	local controls = Kit.frame(leftTop, 16, 62, 236, 50)
	local function control(text: string, x: number, w: number, style: string, onClick: () -> ()): any
		local outer, face, paint = Kit.slab(controls, x, 0, w, 50, style)
		local label = Kit.text(face, text, 0, 0, w - 6, 37, { size = 19, color = Theme.white, outline = 2, pixel = true })
		Kit.click(outer, onClick)
		return { label = label, set = paint }
	end
	self.pauseKey = control("II", 0, 58, "clay", on.pause)
	self.speedKey = control("1×", 64, 68, "neutral", on.speed)
	self.autoKey = control(t("battle.auto"), 138, 98, "primary", on.auto)

	-- embaixo deles: o prêmio diário, ou o placar do chefe
	self.side = Kit.frame(leftTop, 16, 126, 236, 180)
	local giftSide = Kit.frame(homeLeft, 16, 126, 236, 180)

	-- os botões do Roblox ficam neste canto: a conta e os controles vão para o lado deles ou, se não couber, para baixo
	local function placeLeft()
		local barX, barY = Stage.topbar()
		local aside = math.max(16, barX + 8)
		local down = 0
		local fits = aside + 236 <= 470 + Stage.marginX - 12
		if not fits then
			aside, down = 16, math.max(0, barY - 6)
		end
		account.Position = UDim2.fromOffset(aside, 12 + down)
		controls.Position = UDim2.fromOffset(if barY > 60 then aside else 16, 62 + down)
		local y = math.max(126 + down, barY + 8)
		self.side.Position = UDim2.fromOffset(16, y)
		giftSide.Position = UDim2.fromOffset(16, y)
	end
	placeLeft()
	Stage.changed.Event:Connect(placeLeft)

	-- onda: faixa com o nome, e embaixo o caminho até o chefe
	local sign = Kit.frame(top, 470, 8, 340, 112)
	local _, plate = Kit.box(sign, 46, 44, 248, 58, 3, Theme.nightDark)
	Kit.frame(plate, 0, 48, 242, 4, Theme.rail)
	self.pips = Kit.frame(plate, 0, 10, 242, 18)
	self.signSub = Kit.text(plate, "", 4, 29, 234, 18, { size = 13, color = Theme.hex("ffe8c0"), pixel = false })
	self.signWave = Kit.ribbon(sign, "", 0, 0, 340, 54, 28)
	self.signWave.TextSize = 28

	-- moedas e configurações
	local function money(x: number, icon: string, onAdd: () -> ()): TextLabel
		local outer, inner = Kit.box(rightTop, x, 12, 162, 40, 3, Theme.nightDark)
		Kit.frame(inner, 0, 0, 156, 2, Theme.rail)
		Kit.icon(inner, icon, -10, -3, 40)
		Kit.button(outer, "+", 126, 3, 34, 34, "primary", onAdd)
		return Kit.text(inner, "", 34, 2, 88, 31, { size = 17, color = Theme.white, align = LEFT })
	end
	self.gold = money(930, "coin", function()
		on.store("gold")
	end)
	self.gems = money(1104, "gem", function()
		on.store(if Store.cardReady(self.save, Clock.today()) then "offers" else "gems")
	end)
	local turbo, turboIn = Kit.box(rightTop, 944, 60, 136, 36, 3, Theme.nightDark) -- Turbo ligado: quanto falta
	Kit.packIcon(turboIn, "turbo", -4, -2, 34)
	self.turboText = Kit.text(turboIn, "", 34, 1, 92, 28, { size = 14, color = Theme.gold, align = LEFT })
	self.turbo = turbo
	turbo.Visible = false
	local gear, gearFace = Kit.slab(rightTop, 1216, 58, 48, 44, "night")
	Kit.packIcon(gearFace, "gear", 6, 1, 30)
	Kit.click(gear, on.settings)

	-- Top do servidor (só fora da História: lá, este canto é do botão Sair)
	local top3, top3Face = Kit.slab(homeRight, 1162, 58, 48, 44, "gold")
	Kit.packIcon(top3Face, "trophy", 6, 1, 30)
	Kit.click(top3, on.top)

	self.leave = Kit.button(rightTop, t("story.leave"), 1084, 58, 124, 44, "danger", on.leave)
	self.leave.Visible = false

	-- menu lateral: duas colunas de peças coloridas, e Jogar em destaque
	self.menuLocks, self.badges = {}, {}
	for i, it in ipairs(MENU) do
		local x, y = RIGHT_X + (i - 1) % 2 * (TILE + GAP), 110 + (i - 1) // 2 * (TILE + GAP)
		local b, face = Kit.slab(homeRight, x, y, TILE, TILE, it[1])
		Kit.packIcon(face, it[2], 15, 2, 48)
		Kit.text(b, t(`menu.{it[1]}`), 1, 49, TILE - 2, 26, { size = 14, color = Theme.white, outline = 2 })
		local lock = Kit.frame(b, 3, 3, TILE - 6, TILE - 6, Theme.ink, 0.45)
		Kit.icon(lock, "lock", 23, 14, 30)
		lock.Visible = false
		self.menuLocks[it[1]] = lock
		self.badges[it[1]] = badge(b, TILE - 22, -10)
		Kit.click(b, (on :: any)[it[1]])
	end
	local play, playFace = Kit.slab(homeRight, RIGHT_X, 286, WIDE, 68, "play")
	Kit.packIcon(playFace, "play", 10, 4, 46)
	Kit.text(playFace, t("menu.play"), 56, 0, WIDE - 70, 54, { size = 22, color = Theme.white, outline = 2.5 })
	Kit.click(play, on.play)
	for i, it in ipairs({ { "pets", "pets" }, { "guild", "guild" }, { "pvp", "sword" } }) do
		local b, face = Kit.slab(homeRight, RIGHT_X + (i - 1) * 58, 360, 54, 42, "night")
		local icon = Kit.packIcon(face, it[2], 9, 1, 30)
		icon.ImageTransparency = 0.45
		Kit.icon(b, "lock", 34, 18, 20)
		Kit.click(b, soon(t(`menu.{it[1]}`)))
	end

	-- prêmio diário, sozinho do outro lado da tela
	local gift, giftFace = Kit.slab(giftSide, 0, 0, TILE, TILE, "danger")
	self.giftIcon = Kit.packIcon(giftFace, "gift", 15, 2, 48)
	Kit.text(gift, t("menu.gift"), 1, 49, TILE - 2, 26, { size = 14, color = Theme.white, outline = 2 })
	self.badges.gift = badge(gift, TILE - 22, -8)
	self.badges.gift.label.Text = "1"
	Kit.click(gift, on.gift)

	-- Loja Premium (Robux): larga, rosa, com brilho passando e estrelinhas, para ninguém deixar de ver
	local PW = 236 - TILE - GAP
	local premium, premiumFace = Kit.slab(giftSide, TILE + GAP, 0, PW, TILE, "premium")
	premiumFace.ClipsDescendants = true
	local shine = Kit.frame(premiumFace, -60, -10, 34, TILE + 20, Theme.white, 0.55)
	shine.Rotation = 20
	self.premiumShine = shine
	self.premiumIcon = Kit.icon(premiumFace, "robux", 6, 8, 46)
	Kit.text(premiumFace, t("hud.premium1"), 54, 6, PW - 62, 26, { size = 18, color = Theme.white, outline = 2, align = LEFT, pixel = true })
	Kit.text(premiumFace, t("hud.premium2"), 54, 30, PW - 62, 22, { size = 15, color = Theme.gold, outline = 2, align = LEFT })
	local tag, tagIn = Kit.box(premium, PW - 58, -12, 64, 24, 2, Theme.gold)
	Kit.text(tagIn, t("hud.premiumTag"), 0, 0, 60, 20, { size = 12, color = Theme.ink, bold = true })
	tag.ZIndex = 5
	self.premiumTag = tag
	self.premium = premium
	Kit.click(premium, function()
		on.store("vip")
	end)

	-- chefe da hora
	local event, eventIn = Kit.box(homeRight, RIGHT_X, 410, WIDE, 88, 3, Theme.hex("3a1458"))
	self.eventIn = eventIn
	self.eventFace = Kit.frame(eventIn, 74, 0, 90, 82)
	self.eventFace.ClipsDescendants = true
	Kit.frame(eventIn, 0, 0, WIDE - 6, 3, Theme.white, 0.6)
	Kit.text(eventIn, t("event.short"), 6, 8, 92, 38, { size = 15, color = Theme.gold, outline = 2, align = LEFT, wrap = true }).ZIndex = 3
	local strip = Kit.frame(eventIn, 0, 58, WIDE - 6, 24, Theme.ink, 0.25)
	strip.ZIndex = 3
	self.eventText = Kit.text(strip, "", 8, 0, WIDE - 16, 24, { size = 14, color = Theme.white, align = LEFT })
	Kit.click(event, on.event)

	-- caixa de pizza (Invocar): o botão mais importante da tela
	local box = Kit.frame(homeCorner, RIGHT_X - 4, 512, WIDE + 8, 196)
	self.pizzaBox = box
	local _, lid, _ = Kit.slab(box, 4, 10, WIDE, 150, "gold")
	for i = 0, 1 do -- abas do papelão
		Kit.frame(lid, if i == 0 then 8 else WIDE - 22, 8, 8, 100, Theme.hex("a8650f"), 0.75)
	end
	local rays = Kit.make("ImageLabel", {
		Position = UDim2.fromOffset(WIDE / 2 - 63, -2),
		Size = UDim2.fromOffset(120, 120),
		BackgroundTransparency = 1,
		Image = Images.get("ui_glow"),
		ImageTransparency = 0.25,
		Parent = lid,
	})
	self.summonGlow = rays
	self.summonPizza = Kit.icon(box, "pizza", WIDE / 2 - 44, 20, 96)
	Kit.ribbon(box, t("btn.summon"), 0, 130, WIDE + 8, 58, 21)
	local free, freeIn = Kit.box(box, WIDE - 84, -2, 94, 30, 3, Theme.basil)
	Kit.shade(freeIn, Theme.slab.primary[1], Theme.slab.primary[2])
	self.freeText = Kit.text(freeIn, "", 0, 0, 88, 23, { size = 14, color = Theme.white, outline = 1.5, pixel = true })
	free.ZIndex = 5
	self.freeBadge = free
	Kit.click(box, on.summon)

	-- baú do descanso
	local chest = Kit.frame(Stage.edge(home, -1, 1), 16, 462, 84, 84)
	Kit.make("ImageLabel", { Position = UDim2.fromOffset(-18, -24), Size = UDim2.fromOffset(120, 120), BackgroundTransparency = 1, Image = Images.get("ui_glow"), ImageTransparency = 0.3, Parent = chest })
	self.chestIcon = Kit.icon(chest, "chest", 10, 0, 64)
	Kit.text(chest, t("idle.short"), -8, 58, 100, 24, { size = 15, color = Theme.gold, outline = 2 })
	chest.Visible = false
	Kit.click(chest, function()
		self:openIdle()
	end)
	self.chest = chest

	-- setas do tutorial
	local gp = Console.isGamepad()
	local summonArrowText = if gp
		then t("tutorial.gamepadSummon", { btn = Console.buttonName(Enum.KeyCode.ButtonY) })
		else t("tutorial.summon")
	self.arrows = {
		summon = Kit.arrow(homeCorner, summonArrowText, 250, RIGHT_X + WIDE / 2, 502, false, 1004),
		team = Kit.arrow(homeRight, t("tutorial.team"), 224, RIGHT_X - 6, 150, true),
		play = Kit.arrow(homeRight, t(if gp then "tutorial.gamepadPlay" else "tutorial.play"), 224, RIGHT_X - 6, 318, true),
	}

	self.hint = Kit.text(self.leftBottom, t(if gp then "battle.gamepadManualHint" else "battle.manualHint"), 16, 528, 760, 22, { size = 13, color = Theme.white, outline = 2, align = LEFT })
	self.hint.Visible = false
	Console.onMode(function(onGamepad: boolean)
		self.hint.Text = t(if onGamepad then "battle.gamepadManualHint" else "battle.manualHint")
	end)

	-- time
	self.cards = {}
	for slot = 0, Save.TEAM_SLOTS - 1 do
		self.cards[slot] = { heroId = nil, view = nil }
	end
	return self
end

local function cardX(slot: number): number
	return 16 + slot * (HeroCard.WIDTH + 8)
end
local CARD_Y = 720 - HeroCard.HEIGHT - 12

-- Caminho até o chefe: n de `of` quadradinhos; o último é o do chefe
function Hud:setPips(n: number, of: number)
	local key = `{n}/{of}`
	if key == self.pipKey then
		return
	end
	self.pipKey = key
	self.pips:ClearAllChildren()
	self.pipNow = nil
	local step = math.min(38, 216 // math.max(1, of))
	local x0 = (242 - of * step) // 2
	for i = 1, of do
		local last = i == of
		local s = if last then 18 else 14
		local x = x0 + (i - 1) * step + (step - s) // 2
		if i < of then
			Kit.frame(self.pips, x + s, 7, step - s + 2, 4, if i < n then Theme.rail else Theme.nightLight)
		end
		local dot = Kit.frame(self.pips, x, (18 - s) // 2, s, s, Theme.ink)
		dot.ZIndex = 2
		local fill = Kit.frame(dot, 2, 2, s - 4, s - 4, if i < n then Theme.rail elseif last then Theme.tomato else Theme.nightLight)
		if last then
			Kit.frame(fill, 3, 4, 3, 3, Theme.white)
			Kit.frame(fill, 8, 4, 3, 3, Theme.white)
			Kit.frame(fill, 4, 9, 6, 2, Theme.white)
		end
		if i == n then
			self.pipNow = fill
			self.pipColor = if last then Theme.tomato else Theme.aqua
		end
	end
end

-- Save novo vindo do servidor
function Hud:setState(save: any)
	self.save = save
	local balance = Game.balance
	local p = save.player
	self.accountLv.Text = t("common.level", { n = p.level })
	local xp = math.clamp(p.xp / Save.xpToNext(p.level, balance), 0, 1)
	self.accountXp(xp)
	self.accountXpText.Text = `XP {math.floor(xp * 100)}%`
	Kit.setNumber(self.gold, Text.number(Wallet.funds(save, "gold", balance)), 18)
	Kit.setNumber(self.gems, Text.number(Wallet.funds(save, "gems", balance)), 18)
	self.freeBadge.Visible = save.freeSummons > 0
	self.freeText.Text = t("hud.free", { n = save.freeSummons })
	self.chest.Visible = save.idle.pending ~= nil
	local day = Clock.today()
	for feature, count in pairs({ shop = Daily.shopBadge(save, day), missions = Daily.missionsBadge(save, day, balance) + Achievements.badge(save) }) do
		local open = Story.featureUnlocked(save, feature, Game.story)
		self.menuLocks[feature].Visible = not open
		self.badges[feature].dot.Visible = open and count > 0
		self.badges[feature].label.Text = tostring(count)
	end
	self.badges.gift.dot.Visible = DailyGift.state(save, day).ready
	local _, todo = Heroes.todo(save, balance) -- herói pronto para subir de nível ou vaga livre no time
	self.badges.heroes.dot.Visible = todo > 0 and save.story.tutorial == "done"
	self.badges.heroes.label.Text = "!"
	for step, group in pairs(self.arrows) do
		group.Visible = save.story.tutorial == step
	end
end

-- Botão do chefe da hora: quem é, e quanto falta para começar ou acabar (segundos)
function Hud:setEvent(status: any, left: number)
	if self.eventBoss ~= status.boss then
		self.eventBoss = status.boss
		self.eventFace:ClearAllChildren()
		Sprite.portrait(self.eventFace, status.boss, 90, 82).ImageColor3 = Theme.corrupt
	end
	local live = status.open and not status.done
	self.eventIn.BackgroundColor3 = if live and left % 1 < 0.5 then Theme.tomato elseif live then Theme.tomatoDark else Theme.hex("3a1458")
	self.eventText.Text = `{if live then `{t("event.live")} ` else ""}{Clock.short(left * 1000)}`
	self.eventText.TextSize = if live then 12 else 14
	if self.event then
		self.signSub.Text = t("event.left", { time = Clock.short(left * 1000) })
	end
end

function Hud:setControls(speed: number, paused: boolean, auto: boolean)
	self.auto = auto
	self.pauseKey.label.Text = if paused then ">" else "II"
	self.pauseKey.set(if paused then "danger" else "clay")
	self.speedKey.label.Text = `{speed}×`
	self.autoKey.set(if auto then "primary" else "off")
	self.hint.Visible = not auto
end

function Hud:setWave(wave: any)
	local balance = Game.balance
	local story = wave.mode == "story"
	self.event = wave.mode == "event"
	self.home.Visible = not story and not self.event
	self.leave.Visible = story or self.event
	self.fallen = wave.fallen
	if self.event then
		self.signWave.Text = string.upper(t("event.name"))
		self.signSub.Text = ""
		self:setPips(1, 1)
		return
	end
	if story then
		self.signWave.Text = string.upper(t("story.stage", { id = `{wave.chapter}-{wave.stage}` }))
		self.signSub.Text = if wave.boss then t("story.bossWave") else t("story.waveOf", { n = wave.wave, of = wave.of })
		self:setPips(wave.wave, wave.of)
		return
	end
	local every = balance.waves.bossEvery
	self.signWave.Text = string.upper(`{t("battle.waveLabel")} {wave.wave}`)
	local bossText = if wave.boss then t("battle.bossNow") else t("battle.bossIn", { n = every - wave.wave % every })
	self.signSub.Text = t("battle.record", { n = wave.best }) .. " · " .. bossText
	self:setPips((wave.wave - 1) % every + 1, every)
end

-- Cards do time que está lutando (mudanças no time valem a partir da próxima onda)
function Hud:update(battle: any, time: number)
	local left = if self.save then Store.turboLeft(self.save, Clock.now()) else 0
	self.turbo.Visible = left > 0
	if left > 0 then
		self.turboText.Text = `2× {Clock.short(left)}`
	end
	local units: { [number]: any } = {}
	for _, spec in ipairs(self.fallen or {}) do -- caíram numa onda anterior da fase
		units[spec.slot] = { heroId = spec.heroId, skin = spec.skin, variant = spec.variant, level = spec.level, hp = 0, maxHp = 1, energy = 0, alive = false }
	end
	for _, u in ipairs(battle.units) do
		if u.side == "player" then
			units[u.slot] = u
		end
	end
	for slot, c in pairs(self.cards) do
		local u = units[slot]
		local id = if u then `{u.heroId}:{u.variant}:{u.skin}` else "empty"
		if c.heroId ~= id then
			if c.view then
				c.view.destroy()
			end
			c.heroId = id
			if u then
				c.view = HeroCard.new(self.leftBottom, cardX(slot), CARD_Y, Roster.findHero(Game.roster, u.heroId), u.variant, function()
					if not self.auto then
						self.on.ult(slot)
					end
				end, u.skin)
			else
				local empty, emptyIn = Kit.box(self.leftBottom, cardX(slot), CARD_Y, HeroCard.WIDTH, HeroCard.HEIGHT, 3, Theme.nightDark, 0.35)
				for _, c in ipairs(empty:GetChildren()) do
					if c.Name == "Borda" then
						c.BackgroundTransparency = 0.6
					end
				end
				Kit.text(emptyIn, "+", 0, 28, HeroCard.WIDTH - 6, 50, { size = 44, color = Theme.rail })
				Kit.text(emptyIn, t("hud.emptySlot"), 0, 84, HeroCard.WIDTH - 6, 22, { size = 13, color = Theme.cream })
				Kit.click(empty, self.on.heroes)
				c.view = {
					update = function() end,
					destroy = function()
						empty:Destroy()
					end,
				}
			end
		end
		if u then
			c.view.update(u, time, self.visual.motion)
		end
	end
	if self.visual.motion then
		local bob = if time % 1 < 0.5 then 0 else -8
		self.arrows.summon.Position = UDim2.fromOffset(0, bob)
		self.arrows.team.Position = UDim2.fromOffset(bob, 0)
		self.arrows.play.Position = UDim2.fromOffset(bob, 0)
		local free = self.freeBadge.Visible
		local k = time % 1.6 / 1.6
		self.summonPizza.Rotation = if free and k > 0.6 then math.sin((k - 0.6) / 0.4 * math.pi * 4) * 9 else 0 -- há giro grátis: a fatia balança
		self.giftIcon.Rotation = if self.badges.gift.dot.Visible and k < 0.4 then math.sin(k / 0.4 * math.pi * 4) * 10 else 0
		self.summonGlow.ImageTransparency = 0.3 + math.sin(time * 2.5) * 0.2
		self.chestIcon.Rotation = if k > 0.8 then math.sin(k * 60) * 5 else 0
		local s = time % 2.4 / 2.4 -- o brilho atravessa a Loja Premium a cada 2,4 s
		self.premiumShine.Position = UDim2.fromOffset(-60 + s * 400, -10)
		self.premiumIcon.Rotation = math.sin(time * 3) * 8
		self.premiumTag.Rotation = if k < 0.25 then math.sin(k / 0.25 * math.pi * 3) * 6 else 0
	end
	if self.pipNow then
		self.pipNow.BackgroundColor3 = if self.visual.motion and time % 0.8 < 0.4 then Theme.white else self.pipColor
	end
end

-- Janela do baú: quanto rendeu enquanto o jogador estava fora
-- onDone: chamada quando a janela fecha (ou na hora, se não há baú)
function Hud:openIdle(onDone: (() -> ())?)
	local save = self.save
	local pending = save and save.idle.pending
	if not pending or self.idleOpen then
		if onDone then
			onDone()
		end
		return
	end
	self.idleOpen = true
	local now = DateTime.now().UnixTimestampMillis
	local r = Store.boostReward(save, pending, now, true)
	local body, close = Kit.modal(self.root, t("idle.title"), 446, 300, function()
		self.idleOpen = false
		if onDone then
			onDone()
		end
	end)
	Kit.icon(body, "chest", 175, 0, 96)
	Kit.text(body, t("idle.away", { time = Text.duration(pending.minutes) }), 0, 100, 446, 48, { size = 14, wrap = true })
	if pending.capped then
		Kit.text(body, t("idle.capped"), 0, 148, 446, 16, { size = 11, color = Theme.inkSoft })
	end
	Kit.icon(body, "coin", 60, 172, 32)
	Kit.text(body, `+{Text.number(r.gold)}`, 100, 172, 140, 32, { size = 20, align = LEFT })
	Kit.text(body, `XP +{Text.number(r.xp)}`, 250, 172, 180, 32, { size = 20, align = LEFT })
	Kit.text(
		body,
		t("idle.rate", { gold = Text.number(save.infinite.best * Game.balance.idle.goldPerMinPerWave), best = save.infinite.best }),
		0,
		212,
		446,
		30,
		{ size = 11, color = Theme.inkSoft, wrap = true }
	)
	Kit.button(body, t("idle.collect"), 143, 250, 160, 46, "primary", function()
		close()
		self.on.collectIdle()
	end)
end

function Hud:defaultFocus(): GuiObject
	return if self.leave.Visible then self.leave else self.pizzaBox
end

return Hud
