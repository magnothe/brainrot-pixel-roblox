--!nonstrict
-- Janela de Invocação: abre sobre a batalha, que continua por trás. O sorteio é feito no servidor.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Game = require(Shared.Game)
local Gacha = require(Shared.Core.Gacha)
local Roster = require(Shared.Core.Roster)
local Util = require(Shared.Core.Util)
local Wallet = require(Shared.Core.Wallet)
local Text = require(Shared.Text)
local Clock = require("./Clock")
local Console = require("./Console")
local HeroCard = require("./HeroCard")
local Images = require("./Images")
local Kit = require("./Kit")
local Reveal = require("./Reveal")
local Sprite = require("./Sprite")
local Theme = require("./Theme")
local Variant = require("./Variant")

local t = Text.t
local hex = Theme.hex
local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
local W, H = 1026, 560
local BODY_H = 404
local AUTO_WAIT = 0.7

local Summon = {}
Summon.__index = Summon

-- 3.5 → "3,5"
local function pct(n: number): string
	return (string.gsub(tostring(Util.round(n * 100) / 100), "%.", ","))
end

local function countdown(ms: number): string
	local s = math.max(0, math.floor(ms / 1000))
	local d = s // 86400
	return `{if d > 0 then `{d}d ` else ""}{string.format("%02d:%02d:%02d", s % 86400 // 3600, s % 3600 // 60, s % 60)}`
end

-- ctx = { root, visual, save = () → save, ask, shop, onClose }
function Summon.open(ctx: any): any
	local self: any = setmetatable({}, Summon)
	self.ctx = ctx
	self.tab, self.luck, self.auto = "featured", 1, false
	self.currency = "gems" -- ou "gold": mais caro, só ×1 e ×10
	self.time = 0
	self.pool = Roster.summonablePool(Game.roster, Game.manifestIds)
	local body, close = Kit.modal(ctx.root, t("summon.title"), W, H, function()
		self.closed = true
		self:closeReveal()
		ctx.onClose()
	end)
	self.body, self.close = body, close
	local tabs = {}
	for i, id in ipairs({ "featured", "standard", "list" }) do
		tabs[i] = { id = id, text = t(`summon.tab.{id}`) }
	end
	self.setTab = Kit.tabs(body, tabs, 0, 18, 176, 44, 16, function(id)
		if id ~= self.tab then
			self.tab = id
			self:buildTab()
		end
	end)

	-- garantias, que valem para todas as abas
	local _, pity = Kit.box(body, W - 340, 0, 340, 60, 3, Theme.ink)
	local function line(y: number, key: string, size: number, color: Color3): TextLabel
		Kit.text(pity, t(key, { n = "" }), 8, y, 270, 16, { size = size, color = color, align = LEFT })
		return Kit.text(pity, "", 250, y, 76, 16, { size = 14, color = Theme.gold, align = RIGHT })
	end
	self.pityM = line(3, "summon.pityMythic", 12, Theme.white)
	local fill
	self.pityBar, fill = Kit.bar(pity, 8, 21, 318, 12, Theme.white)
	self.pityRainbow = Kit.rainbow(fill)
	self.pityL = line(36, "summon.pityLegendary", 11, hex("e9cfa5"))

	-- bônus de iniciante: some depois do primeiro Mítico
	local tag, tagFace = Kit.box(body, 536, 14, 144, 48, 3, hex("8a3dd1"))
	Kit.text(tagFace, t("summon.beginner"), 2, 2, 136, 18, { size = 11, color = Theme.gold, bold = true })
	Kit.text(tagFace, t("summon.beginnerHint", { n = Game.balance.gacha.firstMythic.mult }), 2, 20, 136, 20, { size = 12, color = Theme.white, bold = true })
	self.beginnerTag = tag

	self:buildTab()
	return self
end

function Summon:state(): any
	return self.ctx.save()
end

function Summon:buildTab()
	if self.main then
		self.main:Destroy()
	end
	self.setTab(self.tab)
	self.ticks = {}
	self.timer, self.blink = nil, nil
	local main = Kit.frame(self.body, 0, 62, W, H - 62)
	self.main = main
	if self.tab == "list" then
		local _, inner = Kit.box(main, 0, 0, W, H - 62, 3, Theme.creamDark)
		self:buildList(inner, W - 6, H - 68)
	else
		local _, inner = Kit.box(main, 0, 0, W, BODY_H, 3, Theme.white)
		inner.ClipsDescendants = true
		self:buildBanner(inner, W - 6, BODY_H - 6)
		self.foot = nil
	end
	self:refresh(true)
end

------------------------------------------------------------ destaque e padrão

function Summon:buildBanner(parent: Frame, w: number, h: number)
	local featured = self.tab == "featured"
	local colors = if featured then { "3d140c", "8a2e1c", "c8592f", "ffb862" } else { "173847", "2b6a87", "4e98b6", "d8ecc8" }
	Variant.gradient(parent, colors, 90)
	for x = 24, w, 48 do
		Kit.frame(parent, x, 0, 24, h, Theme.white, 0.95)
	end
	local infoW = 300
	local left = w - infoW
	-- forno: arco de tijolos atrás dos heróis
	local arch = Kit.frame(parent, 70, 60, left - 140, 560)
	Kit.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = arch })
	Kit.make("UIStroke", { Color = hex("3c140a"), Transparency = 0.55, Thickness = 14, Parent = arch })

	local banner = if featured then Gacha.featuredBanner(self.pool, Clock.now(), Game.balance) else nil
	local heroes = if banner then banner.heroes else { unpack(self.pool, 1, 4) }
	local cell = left / math.max(1, #heroes)
	for i, hero in ipairs(heroes) do
		local sw, sh = math.min(320, cell - 10), if featured then 270 else 230
		local x = (i - 1) * cell + (cell - sw) / 2
		local top = h - 78 - sh
		local box = Kit.frame(parent, x, top, sw, sh)
		Images.loadHero(hero.id)
		table.insert(self.ticks, Sprite.view(box, hero.id, sw, sh))
		local name = Kit.text(parent, hero.name, (i - 1) * cell, h - 74, cell, 28, { size = Kit.fit(hero.name, if featured then 20 else 13, cell - 16), color = Theme.white, outline = 2 })
		name.ZIndex = 3
		if featured then
			local stars = (Roster.rarityIndex(hero.rarity) + 1) * 17
			local tw = Kit.textWidth(t(`rarity.{hero.rarity}`), 11) + 14
			local x0 = (i - 0.5) * cell - (stars + 8 + tw) / 2
			Kit.stars(parent, x0, h - 40, hero.rarity, 16)
			Kit.rarityTag(parent, x0 + stars + 8, h - 42, hero.rarity)
		end
	end

	-- lado direito: título, Sorte e prazo
	local info = Kit.frame(parent, left, 0, infoW, h, hex("1e0c06"), 0.4)
	info.ZIndex = 4
	Kit.frame(info, 0, 0, 3, h, Theme.ink)
	Kit.text(info, t(if featured then "summon.featuredTitle" else "summon.standardTitle"), 20, 14, 264, 54, { size = 23, color = Theme.gold, outline = 2, align = LEFT, wrap = true, bold = true })
	Kit.text(info, t(if featured then "summon.featuredHint" else "summon.standardHint"), 20, 72, 264, 48, { size = 13, color = Theme.white, align = LEFT, wrap = true })
	local _, luck = Kit.box(info, 18, 128, 266, 128, 2, hex("2a120a"), 0.25)
	Kit.text(luck, t("luck.title"), 10, 6, 200, 20, { size = 16, color = hex("7fe08a"), align = LEFT })
	self.luckKeys = {}
	for i, l in ipairs(Game.balance.gacha.luck) do
		local outer, inner = Kit.box(luck, 8 + (i - 1) * 62, 32, 58, 36, 2, Theme.cream)
		local edge = Kit.frame(inner, 0, 28, 54, 4, Theme.creamDeep)
		local label = Kit.text(inner, `×{l.mult}`, 0, 0, 54, 29, { size = 17, pixel = true })
		Kit.click(outer, function()
			self.luck = l.mult
			self:refresh(true)
		end)
		self.luckKeys[l.mult] = { inner = inner, edge = edge, label = label }
	end
	self.rates = {}
	for i, r in ipairs({ "Mitico", "Lendario" }) do
		Kit.text(luck, t(`rarity.{r}`), 10, 74 + (i - 1) * 22, 130, 20, { size = 14, color = Theme.white, align = LEFT })
		self.rates[r] = Kit.text(luck, "", 120, 74 + (i - 1) * 22, 132, 20, { size = 17, color = Theme.gold, align = RIGHT })
	end
	if banner then
		local _, timer = Kit.box(info, 18, h - 80, 266, 64, 2, hex("2a120a"), 0.25)
		Kit.text(timer, t("summon.endsIn"), 10, 6, 200, 16, { size = 12, color = Theme.white, align = LEFT })
		self.timer = Kit.text(timer, "", 10, 24, 246, 30, { size = 22, color = Theme.gold, align = LEFT })
		self.endsAt = banner.endsAt
	end
end

-- Botões de baixo: chances, automática e invocar
function Summon:buildFoot()
	local save = self:state()
	local balance = Game.balance
	local currency = self.currency
	local funds = Wallet.funds(save, currency, balance)
	if self.foot then
		self.foot:Destroy()
	end
	local foot = Kit.frame(self.main, 0, BODY_H + 12, W, 74)
	self.foot = foot
	self.blink = nil
	Kit.button(foot, t("summon.odds"), 0, 16, 128, 36, "neutral", function()
		self:openOdds()
	end)
	local _, checkIn = Kit.box(foot, 142, 20, 28, 28, 3, if self.auto then Theme.basil else Theme.cream)
	if self.auto then
		Kit.frame(checkIn, 5, 5, 12, 12, Theme.white)
	end
	local zone = Kit.frame(foot, 138, 8, 160, 52)
	Kit.text(zone, t("summon.auto"), 40, 10, 120, 32, { size = 14, align = LEFT })
	Kit.click(zone, function()
		self.auto = not self.auto
		if self.auto then
			Kit.toast(t("summon.autoHint"))
		end
		self:refresh(true)
	end)
	-- pagar com gemas ou com ouro
	Kit.text(foot, t("summon.payWith"), 300, 0, 156, 18, { size = 13, color = Theme.white, outline = 1 })
	for i, c in ipairs({ { id = "gems", icon = "gem" }, { id = "gold", icon = "coin" } }) do
		local on = currency == c.id
		local x = 304 + (i - 1) * 76
		local outer, inner = Kit.box(foot, x, 22, 70, 44, 3, if on then Theme.basil else Theme.cream)
		Kit.icon(inner, c.icon, 20, 4, 30)
		if on then
			local stroke = Kit.make("UIStroke", { Color = Theme.gold, Thickness = 3, Parent = outer })
			stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		end
		Kit.click(outer, function()
			if self.currency ~= c.id then
				self.currency = c.id
				self:refresh(true)
			end
		end)
	end

	local function pull(i: number, label: string, cost: number?, sub: string?, variant: string, onClick: () -> ()): Frame
		local b = Kit.button(foot, "", W - (4 - i) * 190 + 10, 0, 180, 68, variant, onClick)
		local top = if cost and sub then 4 else 10
		Kit.text(b, label, 0, top, 180, 22, { size = if string.find(label, "^×") then 25 else 19, color = Theme.white, outline = 1.5 })
		if cost then
			local text = Text.number(cost)
			local cw = Kit.textWidth(text, 17)
			local x = 90 - (cw + 24) / 2
			Kit.icon(b, if currency == "gold" then "coin" else "gem", x, top + 22, 20)
			Kit.text(b, text, x + 24, top + 22, cw + 4, 20, { size = 17, color = if funds < cost then hex("ffb3a8") else Theme.white, align = LEFT, outline = 1 })
		end
		if sub then
			Kit.text(b, sub, 0, if cost then top + 40 else top + 24, 180, 14, { size = 10, color = hex("fff4c8"), outline = 1 })
		end
		return b
	end
	if save.freeSummons > 1 and self.luck == 1 then
		-- mais de uma grátis: a vaga divide em duas, uma de cada vez ou todas de uma vez
		local x = W - 3 * 190 + 10
		Kit.button(foot, t("summon.free"), x, 0, 180, 33, "primary", function()
			self:pull(1, true)
		end)
		self.blink = Kit.button(foot, `{t("summon.freeAll")} ({Text.number(Gacha.freeBatch(save))})`, x, 35, 180, 33, "primary", function()
			self:pull(Gacha.freeBatch(self:state()), true)
		end)
	elseif save.freeSummons > 0 and self.luck == 1 then
		self.blink = pull(1, t("summon.free"), nil, t("summon.freeLeft", { n = save.freeSummons }), "primary", function()
			self:pull(1, true)
		end)
	else
		pull(1, t("summon.x1"), Gacha.pullCost(1, balance, self.luck, currency), nil, "neutral", function()
			self:pull(1)
		end)
	end
	pull(2, t("summon.x10"), Gacha.pullCost(10, balance, self.luck, currency), t("summon.tenGuarantee"), "primary", function()
		self:pull(10)
	end)
	local cost50 = Gacha.pullCost(50, balance, self.luck, currency)
	if cost50 == math.huge then
		pull(3, t("summon.x50"), nil, t("summon.goldOnly"), "off", function()
			Kit.toast(t("summon.goldOnly"))
		end)
	else
		pull(3, t("summon.x50"), cost50, nil, "danger", function()
			self:pull(50)
		end)
	end
end

------------------------------------------------------------ lista completa e chances

function Summon:buildList(parent: Frame, w: number, h: number)
	local area, setHeight = Kit.scroll(parent, 10, 8, w - 14, h - 16)
	Kit.text(area, t("summon.listHint"), 0, 0, 900, 22, { size = 13, color = Theme.inkSoft, align = LEFT })
	local heroes = Util.stableSort(self.pool, function(a, b)
		return Roster.rarityIndex(b.rarity) - Roster.rarityIndex(a.rarity)
	end)
	local cols = 7
	for i, hero in ipairs(heroes) do
		local card = HeroCard.full(area, (i - 1) % cols * 140, 30 + (i - 1) // cols * 178, 130, hero, {})
		table.insert(self.ticks, card.tick)
	end
	local y = 30 + math.ceil(#heroes / cols) * 178 + 8
	Kit.text(area, t("summon.listRates"), 0, y, 900, 26, { size = 18, align = LEFT, bold = true })
	y += 34
	local odds = Gacha.oddsTable(self.pool, Game.balance, "standard", Clock.now(), 1, Gacha.isBeginner(self:state(), Game.roster))
	for i = #odds, 1, -1 do
		local o = odds[i]
		Kit.rarityTag(area, 0, y, o.rarity, 96)
		Kit.text(area, `{pct(o.rate)}%`, 106, y, 80, 20, { size = 14, align = LEFT, bold = true })
		local names = {}
		for _, hero in ipairs(o.heroes) do
			table.insert(names, hero.name)
		end
		local text = if o.fallback then t("summon.oddsNone", { item = Reveal.fallbackLabel(o.fallback) }) else table.concat(names, ", ")
		local lines = Kit.lines(text, 12, w - 240) * 15 + 6
		Kit.text(area, text, 190, y, w - 230, lines, { size = 12, color = Theme.inkSoft, align = LEFT, wrap = true }).TextYAlignment = Enum.TextYAlignment.Top
		y += math.max(26, lines + 4)
	end
	setHeight(y)
end

function Summon:openOdds()
	local title = if self.luck > 1 then t("luck.oddsTitle", { n = self.luck }) else t("summon.oddsTitle")
	local body = Kit.modal(self.ctx.root, title, 600, 530)
	Kit.text(body, t("summon.oddsRarity"), 0, 0, 120, 22, { size = 14, align = LEFT, bold = true })
	Kit.text(body, t("summon.oddsRate"), 120, 0, 100, 22, { size = 14, align = LEFT, bold = true })
	Kit.frame(body, 0, 24, 600, 3, Theme.ink)
	local area, setHeight = Kit.scroll(body, 0, 30, 600, 440)
	local odds = Gacha.oddsTable(self.pool, Game.balance, self.tab, Clock.now(), self.luck, Gacha.isBeginner(self:state(), Game.roster))
	local y = 4
	for i = #odds, 1, -1 do
		local o = odds[i]
		Kit.rarityTag(area, 0, y, o.rarity, 96)
		Kit.text(area, `{pct(o.rate)}%`, 120, y, 80, 20, { size = 14, align = LEFT, bold = true })
		if o.fallback then
			Kit.text(area, t("summon.oddsNone", { item = Reveal.fallbackLabel(o.fallback) }), 210, y, 370, 34, { size = 11, color = Theme.inkSoft, align = LEFT, wrap = true })
			y += 18
		end
		for _, hero in ipairs(o.heroes) do
			Kit.text(area, hero.name, 210, y, 290, 18, { size = 12, align = LEFT })
			if hero.featured then
				local text = t("summon.featuredTag")
				local x = 216 + Kit.textWidth(hero.name, 12)
				local tw = Kit.textWidth(text, 8) + 8
				local _, tag = Kit.box(area, math.min(x, 515 - tw), y + 1, tw, 15, 2, Theme.gold)
				Kit.text(tag, text, 0, 0, tw - 4, 11, { size = 8 })
			end
			Kit.text(area, `{pct(hero.rate)}%`, 500, y, 78, 18, { size = 12, align = RIGHT })
			y += 19
		end
		y += 10
		Kit.frame(area, 0, y - 6, 580, 2, Theme.creamDeep)
	end
	setHeight(y)
	Kit.text(body, t("summon.oddsPity"), 0, 478, 600, 50, { size = 12, color = Theme.inkSoft, align = LEFT, wrap = true })
end

------------------------------------------------------------ invocar

function Summon:needFunds(currency: string, missing: number)
	local gold = currency == "gold"
	local body, close = Kit.modal(self.ctx.root, t("need.title"), 470, 250)
	Kit.icon(body, if gold then "coin" else "gem", 199, 0, 72)
	Kit.text(body, t(if gold then "need.gold" else "need.gems", { n = Text.number(missing) }), 0, 78, 470, 28, { size = 20, bold = true })
	Kit.text(body, t(if gold then "need.gold.free" else "need.gems.free"), 0, 112, 470, 76, { size = 13, color = Theme.inkSoft, wrap = true })
	Kit.button(body, t("need.later"), 45, 200, 180, 46, "neutral", close)
	Kit.button(body, t("need.get"), 245, 200, 180, 46, "primary", function()
		close()
		self.ctx.shop(if gold then "gold" else "gems")
	end)
end

function Summon:pull(count: number, free: boolean?)
	if self.busy then
		return
	end
	local save = self:state()
	local luck = if free then 1 else self.luck
	local currency = self.currency
	local err = Gacha.canSummon(save, { count = count, free = free, luck = luck, currency = currency }, Game.balance)
	if err == "noGems" or err == "noGold" then
		self:needFunds(currency, Gacha.pullCost(count, Game.balance, luck, currency) - Wallet.funds(save, currency, Game.balance))
		return
	elseif err then
		Kit.toast(t("summon.noFree"))
		return
	end
	if self.auto and count == 10 and not free then
		self:runAuto()
		return
	end
	self.busy = true
	local r = self.ctx.ask("summon", { banner = self.tab, count = count, free = free == true, luck = luck, currency = currency })
	self.busy = false
	if not r.ok or self.closed then
		return
	end
	local function again()
		self:closeReveal()
		local left = self:state().freeSummons
		if free and count > 1 then -- "Abrir todas" de novo: as grátis que sobraram (acima de 50 por vez)
			if left > 0 then
				self:pull(Gacha.freeBatch(self:state()), true)
			end
			return
		end
		self:pull(count, free and left > 0)
	end
	self.reveal = Reveal.new(self.ctx.root, {
		results = r.results,
		onAgain = if free and count > 1 and self:state().freeSummons == 0 then nil else again,
		onClose = function()
			self:closeReveal()
		end,
	})
end

-- Automática: ×10 em sequência até sair Lendário ou melhor, ou acabarem as gemas
function Summon:runAuto()
	local o: any = { results = {}, auto = true, running = true, rounds = 0 }
	o.onStop = function()
		o.running = false
		if self.reveal then
			self.reveal:update()
		end
	end
	o.onClose = function()
		self:closeReveal()
	end
	self.autoRun = o
	self.busy = true
	local banner, luck, currency = self.tab, self.luck, self.currency
	while o.running and not self.closed do
		local r = self.ctx.ask("summon", { banner = banner, count = 10, free = false, luck = luck, currency = currency })
		if not r.ok then
			o.running = false
		else
			o.rounds += 1
			for _, x in ipairs(r.results) do
				table.insert(o.results, x)
			end
			if r.stop then
				o.running = false
				Kit.toast(t(if r.stop == "gotRare" then "summon.autoStopRare" elseif r.stop == "noGold" then "summon.autoStopGold" else "summon.autoStopGems"), r.stop == "gotRare")
			end
		end
		if self.closed or self.autoRun ~= o then
			break -- a janela foi fechada enquanto o servidor respondia
		end
		if self.reveal then
			self.reveal:update()
		elseif #o.results > 0 then
			self.reveal = Reveal.new(self.ctx.root, o)
		end
		if o.running then
			task.wait(AUTO_WAIT)
		end
	end
	self.busy = false
end

function Summon:closeReveal()
	if self.autoRun then
		self.autoRun.running = false
		self.autoRun = nil
	end
	if self.reveal then
		self.reveal:destroy()
		self.reveal = nil
	end
end

------------------------------------------------------------ atualização

-- Chamado quando chega save novo; all = também mudou algo nesta janela
function Summon:refresh(all: boolean?)
	local save = self:state()
	local balance = Game.balance
	local beginner = Gacha.isBeginner(save, Game.roster)
	self.beginnerTag.Visible = beginner
	local cfg = if beginner then Gacha.beginnerCfg(balance.gacha) else balance.gacha
	self.pityM.Text = tostring(cfg.pityMythic - save.gacha.pityMythic)
	self.pityL.Text = tostring(cfg.pityLegendary - save.gacha.pityLegendary)
	self.pityBar(save.gacha.pityMythic / cfg.pityMythic)
	if self.tab == "list" then
		return
	end
	local rates = Gacha.oddsRates(balance, self.luck, beginner)
	for r, label in pairs(self.rates) do
		label.Text = `{pct(rates[r])}%`
	end
	for mult, key in pairs(self.luckKeys) do
		local on = mult == self.luck
		key.inner.BackgroundColor3 = if on then Theme.basil else Theme.cream
		key.label.TextColor3 = if on then Theme.white else Theme.ink
		key.edge.BackgroundColor3 = if on then Theme.basilDark else Theme.creamDeep
	end
	local funds = Wallet.funds(save, self.currency, balance)
	local key = `{save.freeSummons}{self.currency}`
	for _, n in ipairs(Gacha.PULL_COUNTS) do
		key ..= if funds < Gacha.pullCost(n, balance, self.luck, self.currency) then "-" else "+"
	end
	if all or key ~= self.footKey then
		self.footKey = key
		self:buildFoot()
	end
	Console.ensureFocus()
end

function Summon:tick(dt: number)
	self.time += dt
	local time = if self.ctx.visual.motion then self.time else 0
	if self.reveal then
		self.reveal:tick(dt)
		return
	end
	for _, f in ipairs(self.ticks) do
		f(time)
	end
	self.pityRainbow.Offset = Vector2.new((time / 1.6) % 1 - 0.5, 0)
	if self.timer then
		local left = self.endsAt - Clock.now()
		self.timer.Text = countdown(left)
		if left <= 0 then
			self:buildTab()
		end
	end
	if self.blink then
		Kit.recolor(self.blink, if time % 0.8 < 0.4 then Theme.gold else Theme.ink)
	end
end

return Summon
