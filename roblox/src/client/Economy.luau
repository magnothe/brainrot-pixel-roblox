--!nonstrict
-- Bolsa, Loja (moedas do jogo) e Missões diárias.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Game = require(Shared.Game)
local Achievements = require(Shared.Core.Achievements)
local Daily = require(Shared.Core.Daily)
local Items = require(Shared.Core.Items)
local Roster = require(Shared.Core.Roster)
local Wallet = require(Shared.Core.Wallet)
local Text = require(Shared.Text)
local Clock = require("./Clock")
local Console = require("./Console")
local Images = require("./Images")
local Kit = require("./Kit")
local ScreenFrame = require("./ScreenFrame")
local Sfx = require("./Sfx")
local Sprite = require("./Sprite")
local Theme = require("./Theme")
local Variant = require("./Variant")
local WeaponView = require("./WeaponView")

local t = Text.t
local hex = Theme.hex
local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
local balance = Game.balance
local TOP = ScreenFrame.TOP
local COIN_ICON = { gold = "coin", gems = "gem", brainCoins = "brainCoin" }

local Economy = { Bag = {}, Shop = {}, Missions = {} }

-- Tela com moedas no topo. money = moedas mostradas. build(self) redesenha quando key(self) muda.
-- ctx = { root, visual, save, ask, shop(aba), heroes, onClose }
function Economy.screen(ctx: any, o: any): any
	local self: any = { ctx = ctx, tab = o.tab, time = 0, ticks = {} }
	local tabs = nil
	if o.tabs then
		tabs = {}
		for i, id in ipairs(o.tabs) do
			tabs[i] = { id = id, text = t(`{o.prefix}.{id}`) }
		end
	end
	local frame = ScreenFrame.new(ctx.root, {
		title = o.title,
		icon = o.icon,
		tabs = tabs,
		tabWidth = o.tabWidth,
		right = #(o.money or {}) * 120,
		onTab = function(id)
			self.tab = id
			self:refresh()
		end,
		onClose = function()
			self:close()
		end,
	})
	self.screen, self.head = frame.screen, frame.head
	self.money = {}
	local n = #(o.money or {})
	for i, id in ipairs(o.money or {}) do
		self.money[id] = Kit.chip(frame.head, COIN_ICON[id], ScreenFrame.HEAD_W - (n - i + 1) * 120, 2, 114)
	end
	if o.reset then
		local right = ScreenFrame.HEAD_W - n * 120 - 10
		self.resetLabel = Kit.text(frame.head, "", right - 260, 4, 250, 34, { size = 13, color = Theme.inkSoft, align = RIGHT })
	end

	function self:save(): any
		return ctx.save()
	end

	-- Um pedido por vez
	function self:ask(name: string, value: any): any
		if self.busy then
			return { ok = false, busy = true }
		end
		self.busy = true
		local r = ctx.ask(name, value)
		self.busy = false
		return r
	end

	function self:refresh()
		local save = self:save()
		for id, label in pairs(self.money) do
			Kit.setNumber(label, Text.number(Wallet.funds(save, id, balance)), 16)
		end
		frame.setTab(self.tab or "")
		local key = `{self.tab}|{o.key(self, save)}`
		if key == self.lastKey then
			return
		end
		self.lastKey = key
		if self.body then
			self.body:Destroy()
		end
		self.body = Kit.frame(self.screen, 0, 0, 1280, 720)
		self.ticks = {}
		o.build(self, save, self.body)
		Console.ensureFocus()
	end

	function self:tick(dt: number)
		self.time += dt
		if self.resetLabel then
			self.resetLabel.Text = Clock.resetIn()
		end
		for _, f in ipairs(self.ticks) do
			f(if ctx.visual.motion then self.time else 0)
		end
	end

	function self:close()
		self.screen:Destroy()
		ctx.onClose()
	end

	self:refresh()
	return self
end

-- Mudou algo que esta tela mostra?
local function inventoryKey(save: any): string
	local key = ""
	for _, def in ipairs(Items.ITEMS) do
		key ..= `{save.inventory[def.id]},`
	end
	return key
end

------------------------------------------------------------ Bolsa

local function bagDetail(self: any, parent: Instance, def: any, qty: number)
	local d = Kit.panel(parent, 886, TOP, 380, 620)
	local W = 358
	local _, edge = Kit.box(d, 0, 0, W, 170, 3, Theme.rarity[def.rarity])
	local art = Kit.frame(edge, 3, 3, W - 12, 158, Theme.white)
	Variant.gradient(art, { "fff6dd", "e6cfa3" }, 90)
	Kit.icon(art, Kit.itemIcon(def), (W - 132) / 2, 19, 120)
	local name = t(`item.{def.id}`)
	Kit.text(d, name, 0, 178, W, 28, { size = Kit.fit(name, 20, W), align = LEFT, bold = true })
	local _, tw = Kit.rarityTag(d, 0, 212, def.rarity)
	Kit.text(d, t(`bag.type.{def.type}`), tw + 8, 212, 150, 20, { size = 12, color = Theme.inkSoft, align = LEFT })
	Kit.text(d, `×{Text.number(qty)}`, W - 130, 212, 130, 20, { size = 15, align = RIGHT, bold = true })
	local desc = t(`item.desc.{def.id}`)
	local lines = Kit.lines(desc, 14, W)
	Kit.text(d, desc, 0, 242, W, lines * 18, { size = 14, align = LEFT, wrap = true })
	local y = 256 + lines * 18
	local _, src = Kit.box(d, 0, y, W, 34 + #def.sources * 32, 2, hex("fff6e0"))
	Kit.text(src, t("bag.where"), 8, 4, W - 20, 20, { size = 13, color = hex("7c3219"), align = LEFT })
	for i, s in ipairs(def.sources) do
		Kit.text(src, `• {t(`item.src.{s}`)}`, 8, 26 + (i - 1) * 32, W - 20, 30, { size = 12, align = LEFT, wrap = true })
	end
	if not def.use then
		Kit.button(d, t("common.soon"), 0, 548, W, 48, "off", function() end)
		return
	end
	Kit.button(d, t(if def.use == "heroes" then "bag.useHeroes" else "bag.eat"), 0, 548, W, 48, if qty > 0 then "primary" else "off", function()
		if def.use == "heroes" then
			self.ctx.heroes()
		elseif self:ask("eat", def.id).ok then
			Sfx.play("heal")
			Kit.toast(t("bag.ate"), true)
		end
	end)
end

function Economy.Bag.open(ctx: any): any
	local selected: string? = nil
	return Economy.screen(ctx, {
		title = t("menu.bag"),
		icon = "present",
		tab = "all",
		tabs = { "all", "consumable", "material", "weapons" },
		prefix = "bag.tab",
		tabWidth = 112,
		money = { "gold", "gems", "brainCoins" },
		key = function(self, save)
			if self.tab == "weapons" then
				return `{self.weapon}|{WeaponView.key(save)}`
			end
			return `{selected}|{inventoryKey(save)}`
		end,
		build = function(self, save, body)
			if self.tab == "weapons" then
				WeaponView.bagTab(self, save, body)
				return
			end
			local list = Items.bagList(save, self.tab, balance)
			local cur = list[1]
			for _, x in ipairs(list) do
				if x.def.id == selected then
					cur = x
					break
				elseif cur.qty == 0 and x.qty > 0 then
					cur = x
				end
			end
			local grid = Kit.panel(body, 14, TOP, 862, 620)
			for i = #list + 1, 24 do -- espaços vazios da mochila
				local cell = Kit.frame(grid, 4 + (i - 1) % 6 * 138, 6 + (i - 1) // 6 * 142, 124, 130, Theme.creamDeep, 0.35)
				Kit.frame(cell, 3, 3, 118, 124, Theme.creamDark, 0.1)
				Kit.frame(cell, 3, 3, 118, 4, Theme.creamDeep, 0.5)
			end
			for i, x in ipairs(list) do
				local def = x.def
				local cell = Kit.frame(grid, 4 + (i - 1) % 6 * 138, 6 + (i - 1) // 6 * 142, 124, 130)
				if x == cur then
					Kit.frame(cell, -5, -5, 134, 140, Theme.gold)
				end
				Kit.frame(cell, 0, 4, 124, 130, Theme.ink, 0.7)
				local _, edge = Kit.box(cell, 0, 0, 124, 130, 3, Theme.rarity[def.rarity])
				local inner = Kit.frame(edge, 3, 3, 112, 118, Theme.white)
				Variant.gradient(inner, { "fff8e6", "e6cfa3" }, 90)
				local icon = Kit.icon(inner, Kit.itemIcon(def), 26, 22, 60)
				local qty = `×{Text.number(x.qty)}`
				local w = Kit.textWidth(qty, 12) + 8
				local tag = Kit.frame(inner, 109 - w, 3, w, 17, Theme.ink)
				Kit.text(tag, qty, 0, 0, w, 17, { size = 12, color = if x.qty > 0 then Theme.white else hex("b9b2a6") })
				Kit.text(inner, t(`itemShort.{def.id}`), 0, 92, 112, 18, { size = 13 })
				if x.qty <= 0 then
					icon.ImageColor3 = hex("8a8a8a")
					icon.ImageTransparency = 0.6
				end
				Kit.click(cell, function()
					selected = def.id
					self:refresh()
				end)
			end
			if cur then
				bagDetail(self, body, cur.def, cur.qty)
			end
		end,
	})
end

------------------------------------------------------------ Loja

local function offerCard(self: any, grid: Instance, x: number, y: number, o: any)
	local w = if o.seal then 550 else 269
	Kit.frame(grid, x, y + 4, w, 236, Theme.ink, 0.75)
	local _, card = Kit.box(grid, x, y, w, 236, 3, Theme.white)
	if o.seal then
		Kit.recolor(card.Parent, hex("d79a1d"))
	end
	Variant.gradient(card, if o.seal then { "fff6e0", "ffe9b5" } else { "fff6e0", "fff6e0" }, 90)
	local iw = w - 6
	local _, art = Kit.box(card, 8, 8, iw - 16, 112, 2, Theme.white)
	Kit.recolor(art.Parent, Theme.creamDeep)
	Variant.gradient(art, { "fffaf0", "e6cfa3" }, 90)
	local name
	if o.seal then
		local own = self:save().heroes[o.hero.id]
		Images.loadHero(o.hero.id)
		table.insert(self.ticks, Sprite.view(Kit.frame(art, (iw - 20 - 160) / 2, 0, 160, 106), o.hero.id, 160, 106))
		local text = t("shop.featured")
		local tw = Kit.textWidth(text, 11) + 12
		local _, tag = Kit.box(art, 4, 4, tw, 20, 2, Theme.gold)
		Kit.text(tag, text, 0, 0, tw - 4, 15, { size = 11 })
		name = t("shop.sealOf", { name = o.hero.name })
		Kit.text(card, t("shop.sealNow", { n = if own then own.seals else 0, max = balance.gacha.maxSeals }), 8, 146, iw / 2 - 12, 16, { size = 11, color = Theme.inkSoft })
		Kit.text(card, t("shop.left", { n = o.left, max = o.limit }), iw / 2 + 4, 146, iw / 2 - 12, 16, { size = 11, color = Theme.inkSoft })
	else
		Kit.icon(art, Kit.itemIcon(Items.itemDef(o.item)), (iw - 20 - 72) / 2, 18, 72)
		name = t(`item.{o.item}`)
		Kit.text(card, t("shop.left", { n = o.left, max = o.limit }), 4, 146, iw - 8, 16, { size = 11, color = Theme.inkSoft })
	end
	Kit.text(card, name, 6, 124, iw - 12, 20, { size = Kit.fit(name, 14, iw - 12) })
	Kit.button(card, Text.number(o.price), (iw - 170) / 2, 170, 170, 50, if o.ok then "primary" else "off", function()
		local r = self:ask("buyOffer", o.id)
		if r.ok then
			Sfx.play("buy")
		end
		if r.busy then
			return
		elseif not r.ok then
			Kit.toast(t(`shop.reason.{r.reason or "missing"}`))
		elseif r.got.heroId then
			local hero = Roster.findHero(Game.roster, r.got.heroId)
			Kit.toast(t(if r.got.seal then "shop.gotSeal" else "shop.gotHero", { name = hero.name, n = r.got.seal }), true)
		else
			Kit.toast(t("shop.got", { name = t(`item.{r.got.item}`) }), true)
		end
	end, COIN_ICON[o.currency])
end

function Economy.Shop.open(ctx: any): any
	local self = Economy.screen(ctx, {
		title = t("menu.shop"),
		icon = "basket",
		money = { "gold", "brainCoins" },
		reset = true,
		key = function(_, save)
			local day = Clock.today()
			local key = `{day}|{Daily.ensureShop(save, day).freeClaimed}|{Wallet.funds(save, "brainCoins", balance)}`
			for _, o in ipairs(Daily.shopOffers(save, Game.roster, day, balance)) do
				key ..= `|{o.id},{o.left},{o.ok},{if o.hero then o.hero.id else ""}`
			end
			return key
		end,
		build = function(self, save, body)
			local day = Clock.today()
			local claimed = Daily.ensureShop(save, day).freeClaimed
			local free = Kit.panel(body, 14, TOP, 862, 92)
			Kit.icon(free, "gem", 6, 6, 56)
			Kit.text(free, t("shop.freeTitle"), 80, 8, 480, 28, { size = 20, align = LEFT, bold = true })
			Kit.text(free, t("shop.freeDesc", { n = balance.shop.freeGems }), 80, 38, 520, 22, { size = 12, color = Theme.inkSoft, align = LEFT })
			local text = if claimed then t("shop.freeDone") else t("shop.freeClaim", { n = balance.shop.freeGems })
			Kit.button(free, text, 640, 10, 190, 50, if claimed then "off" else "primary", function()
				local r = self:ask("claimFree")
				if r.ok then
					Sfx.play("claim")
					Kit.toast(t("shop.freeGot", { n = r.gems }), true)
				end
			end)

			local grid = Kit.panel(body, 14, TOP + 102, 862, 518)
			local x, y = 4, 4
			for _, o in ipairs(Daily.shopOffers(save, Game.roster, day, balance)) do
				local w = if o.seal then 550 else 269
				if x + w > 836 then
					x, y = 4, y + 248
				end
				offerCard(self, grid, x, y, o)
				x += w + 12
			end

			local info = Kit.panel(body, 886, TOP, 380, 620)
			Kit.icon(info, "brainCoin", 135, 8, 88)
			Kit.text(info, t("item.brainCoins"), 0, 104, 358, 28, { size = 18, bold = true })
			Kit.text(info, Text.number(Wallet.funds(save, "brainCoins", balance)), 0, 136, 358, 36, { size = 28, color = hex("7c3219"), bold = true })
			Kit.text(info, t("shop.coinsHow"), 0, 186, 358, 20, { size = 14 })
			Kit.text(info, `• {t("shop.coinsSrc1")}`, 4, 214, 350, 40, { size = 13, align = LEFT, wrap = true })
			Kit.text(info, `• {t("shop.coinsSrc2")}`, 4, 258, 350, 62, { size = 13, align = LEFT, wrap = true })
			Kit.text(info, t("shop.noRealMoney"), 0, 336, 358, 50, { size = 12, color = Theme.inkSoft, wrap = true })
			Kit.button(info, t("store.title"), 40, 540, 278, 52, "primary", function()
				ctx.shop("offers")
			end, "gem")
		end,
	})
	return self
end

------------------------------------------------------------ Missões

-- ícone do pacote (pack) ou dos ícones do jogo, e a cor da peça
local MISSION_LOOK = {
	waves = { pack = "sword", style = "danger" },
	summon = { icon = "pizza", style = "gold" },
	levelUp = { icon = "scroll", style = "missions" },
	story = { pack = "guild", style = "heroes" },
	idle = { icon = "chest", style = "neutral" },
}

local function progress(parent: Instance, x: number, y: number, w: number, value: number, max: number, color: Color3)
	Kit.bar(parent, x, y, w - 70, 22, color)(value / max)
	Kit.text(parent, `{value}/{max}`, x + w - 64, y, 60, 22, { size = 14, align = RIGHT })
end

-- Conquistas: metas que não zeram, em etapas (I, II, III, IV)
local ACHV_LOOK = {
	waves = { pack = "sword", style = "danger" },
	best = { pack = "trophy", style = "gold" },
	summons = { icon = "pizza", style = "gold" },
	heroes = { pack = "heroes", style = "heroes" },
	level = { icon = "star", style = "missions" },
	story = { pack = "guild", style = "heroes" },
	levelUps = { icon = "scroll", style = "missions" },
}

local function buildAchievements(self: any, save: any, body: Instance)
	local list = Kit.panel(body, 14, TOP, 902, 620)
	local area, setHeight = Kit.scroll(list, 0, 0, 884, 604)
	local done, total = 0, 0
	for i, a in ipairs(Achievements.list(save)) do
		done += a.tier
		total += a.tiers
		local y = 4 + (i - 1) * 116
		Kit.frame(area, 4, y + 4, 856, 104, Theme.ink, 0.8)
		local _, row = Kit.box(area, 4, y, 856, 104, 3, if a.claimable then hex("eef8e2") elseif a.maxed then hex("f3e7c8") else hex("fff6e0"))
		if a.claimable then
			Kit.recolor(row.Parent, Theme.basilDark)
		end
		local look = ACHV_LOOK[a.id] or { icon = "star", style = "gold" }
		local _, tile = Kit.slab(row, 10, 12, 74, 76, look.style)
		if look.pack then
			Kit.packIcon(tile, look.pack, 11, 7, 46)
		else
			Kit.icon(tile, look.icon, 11, 7, 46)
		end
		Kit.text(row, t(`achv.{a.id}`, { n = Text.number(a.goal) }), 100, 12, 440, 26, { size = 17, align = LEFT })
		for s = 1, a.tiers do -- etapas: cheias as já pagas
			local star = Kit.icon(row, "star", 548 + (s - 1) * 22, 14, 20)
			star.ImageColor3 = if s <= a.tier then Theme.white else Theme.starOff
		end
		if a.maxed then
			Kit.text(row, t("achv.maxed"), 100, 50, 500, 26, { size = 16, color = Theme.basilDark, align = LEFT, bold = true })
			Kit.text(row, "OK", 720, 28, 116, 40, { size = 24, color = Theme.basilDark, bold = true })
		else
			progress(row, 100, 52, 500, a.progress, a.goal, if a.claimable then Theme.basil else Theme.aqua)
			Kit.icon(row, "gem", 616, 30, 38)
			Kit.text(row, tostring(a.gems), 658, 35, 56, 28, { size = 22, align = LEFT, bold = true })
			Kit.button(row, t("missions.claim"), 716, 22, 122, 54, if a.claimable then "primary" else "off", function()
				local r = self:ask("claimAchievement", a.id)
				if r.ok then
					Sfx.play("claim")
					Kit.toast(t("missions.got", { n = r.gems }), true)
				end
			end)
		end
	end
	setHeight(8 + #Achievements.LIST * 116)

	local side = Kit.panel(body, 926, TOP, 340, 620)
	Kit.packIcon(side, "trophy", 99, 16, 120)
	Kit.text(side, t("achv.title"), 0, 148, 318, 30, { size = 22, bold = true })
	progress(side, 10, 190, 298, done, total, Theme.gold)
	Kit.text(side, t("achv.hint"), 10, 230, 298, 90, { size = 13, color = Theme.inkSoft, wrap = true })
end

function Economy.Missions.open(ctx: any): any
	return Economy.screen(ctx, {
		title = t("menu.missions"),
		icon = "calendar",
		reset = true,
		tab = "daily",
		tabs = { "daily", "achievements" },
		prefix = "missions.tab",
		key = function(_, save)
			local day = Clock.today()
			local key = `{day}|{Daily.allMissionsState(save, day, balance).claimed}`
			for _, a in ipairs(Achievements.list(save)) do
				key ..= `|{a.id},{a.tier},{a.progress}`
			end
			for _, m in ipairs(Daily.missionList(save, day, balance)) do
				key ..= `|{m.progress},{m.claimed}`
			end
			return key
		end,
		build = function(self, save, body)
			if self.tab == "achievements" then
				buildAchievements(self, save, body)
				return
			end
			local day = Clock.today()
			local list = Kit.panel(body, 14, TOP, 902, 620)
			for i, m in ipairs(Daily.missionList(save, day, balance)) do
				local y = 4 + (i - 1) * 119
				Kit.frame(list, 4, y + 4, 872, 106, Theme.ink, 0.8)
				local _, row = Kit.box(list, 4, y, 872, 106, 3, if m.claimable then hex("eef8e2") else hex("fff6e0"))
				if m.claimable then
					Kit.recolor(row.Parent, Theme.basilDark)
				end
				local look = MISSION_LOOK[m.id] or { icon = "star", style = "gold" }
				local _, tile = Kit.slab(row, 10, 12, 74, 76, look.style)
				if look.pack then
					Kit.packIcon(tile, look.pack, 11, 7, 46)
				else
					Kit.icon(tile, look.icon, 11, 7, 46)
				end
				Kit.text(row, t(`missions.{m.id}`, { n = m.goal }), 100, 18, 512, 26, { size = 17, align = LEFT })
				progress(row, 100, 54, 516, m.progress, m.goal, if m.done then Theme.basil else Theme.aqua)
				Kit.icon(row, "gem", 630, 32, 38)
				Kit.text(row, tostring(m.gems), 674, 37, 56, 28, { size = 22, align = LEFT, bold = true })
				if m.claimed then
					Kit.text(row, "OK", 736, 30, 116, 40, { size = 24, color = Theme.basilDark, bold = true })
					Kit.frame(row, 0, 0, 866, 100, Theme.cream, 0.5).ZIndex = 5
				else
					Kit.button(row, t("missions.claim"), 732, 24, 122, 54, if m.claimable then "primary" else "off", function()
						local r = self:ask("claimMission", m.id)
						if r.ok then
							Sfx.play("claim")
							Kit.toast(t("missions.got", { n = r.gems }), true)
						end
					end)
				end
			end

			local all = Daily.allMissionsState(save, day, balance)
			local bonus = Kit.panel(body, 926, TOP, 340, 620)
			local chest = Kit.icon(bonus, "chest", 99, 16, 120)
			if all.ready then
				table.insert(self.ticks, function(time: number)
					chest.Rotation = math.floor(math.sin(time * 8) * 2 + 0.5) * 3
				end)
			end
			Kit.text(bonus, t("missions.bonusTitle"), 0, 148, 318, 30, { size = 22, bold = true })
			progress(bonus, 10, 190, 298, all.count, all.total, Theme.gold)
			Kit.rewards(bonus, 30, 226, 280, balance.missions.allDone)
			Kit.button(bonus, t(if all.claimed then "missions.bonusDone" else "missions.claim"), 64, 300, 190, 50, if all.ready then "primary" else "off", function()
				local r = self:ask("claimAll")
				if r.ok then
					Sfx.play("win")
					Kit.toast(t("missions.bonusGot", { n = r.gems }), true)
				end
			end)
			Kit.text(bonus, t("missions.total"), 10, 366, 298, 60, { size = 12, color = Theme.inkSoft, wrap = true })
		end,
	})
end

return Economy
