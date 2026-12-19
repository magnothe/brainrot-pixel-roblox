--!nonstrict
-- Tela de Heróis: 3 times de 4 vagas (arrastar ou tocar), lista com filtros, detalhe e coleção.
-- Evoluir e Detalhes ficam em HeroModals.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Game = require(Shared.Game)
local Heroes = require(Shared.Core.Heroes)
local Roster = require(Shared.Core.Roster)
local Save = require(Shared.Core.Save)
local Sell = require(Shared.Core.Sell)
local Skins = require(Shared.Core.Skins)
local Util = require(Shared.Core.Util)
local Variants = require(Shared.Core.Variants)
local Skills = require(Shared.Data.Skills)
local Text = require(Shared.Text)
local Console = require("./Console")
local HeroCard = require("./HeroCard")
local HeroModals = require("./HeroModals")
local Images = require("./Images")
local Kit = require("./Kit")
local ScreenFrame = require("./ScreenFrame")
local Sfx = require("./Sfx")
local Sprite = require("./Sprite")
local Stage = require("./Stage")
local Theme = require("./Theme")
local Variant = require("./Variant")
local WeaponView = require("./WeaponView")

local t = Text.t
local hex = Theme.hex
local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
local balance = Game.balance

local LEFT_W, DETAIL_W = 862, 380
local TOP = ScreenFrame.TOP
local SLOT_W, SLOT_H = 305, 90
-- na tela como na arena: trás à esquerda, frente à direita
local SLOT_AT = { [2] = { 0, 0 }, [0] = { 1, 0 }, [3] = { 0, 1 }, [1] = { 1, 1 } }
local SLOTS_X, SLOTS_Y = 25, TOP + 11 + 60 -- canto da primeira vaga, em medidas do palco
local ANIMS = { "idle", "walk", "attack", "ultimate", "hurt", "death", "victory", "summon", "stun" }
local HOLD = 0.25 -- no toque, segurar o card este tempo começa a arrastar (antes disso, é rolagem)

local HeroesScreen = {}
HeroesScreen.__index = HeroesScreen

-- Desenho e tinta de um herói do jogador: a skin, se ele usa uma, ou a variante
local function lookOf(id: string, own: any): (string, string?)
	local skin = Skins.worn(own)
	if skin then
		return skin, nil
	end
	return id, own and own.variant
end

local function heroOf(id: any): any
	return if id then Roster.findHero(Game.roster, id) else nil
end

-- ctx = { root, visual, save = () → save, ask, shop, onClose }
function HeroesScreen.open(ctx: any): any
	local self: any = setmetatable({}, HeroesScreen)
	local save = ctx.save()
	self.ctx = ctx
	self.tab = "team"
	self.team = save.activeTeam
	self.filters = { search = "", sort = "power" }
	self.time, self.animStart, self.anim = 0, 0, "idle"
	self.cards = {}
	self.ticks, self.slotTicks = {}, {}
	for _, id in ipairs(save.teams[self.team + 1].slots) do
		self.selected = self.selected or (heroOf(id) and id) or nil
	end

	local frame = ScreenFrame.new(ctx.root, {
		title = t("menu.heroes"),
		tabs = { { id = "team", text = t("heroes.tab.team") }, { id = "collection", text = t("heroes.tab.collection") } },
		onTab = function(id)
			if id ~= self.tab then
				self.tab = id
				self.placing = nil
				self:buildLeft()
				self:refresh()
			end
		end,
		onClose = function()
			self:close()
		end,
	})
	local screen = frame.screen
	self.screen, self.setTab = screen, frame.setTab
	self.owned = Kit.text(frame.head, "", 800, 4, 360, 34, { size = 14, color = Theme.inkSoft, align = RIGHT })

	self.leftRoot = Kit.frame(screen, 0, 0, 1280, 720)
	self.detail = Kit.panel(screen, 886, TOP, DETAIL_W, 620)
	self.connections = {
		UserInputService.InputChanged:Connect(function(input)
			self:dragMove(input)
		end),
		UserInputService.InputEnded:Connect(function(input)
			self:dragEnd(input)
		end),
	}
	self.offMode = Console.onMode(function()
		if self.dragHintLabel and self.dragHintLabel.Parent then
			self.dragHintLabel.Text = t(if Console.isGamepad() then "heroes.gamepadHint" else "heroes.dragHint")
		end
	end)
	self:buildLeft()
	self:refresh()
	return self
end

function HeroesScreen:close()
	if self.offMode then
		self.offMode()
	end
	if self.evolve then
		self.evolve.close()
	end
	for _, c in ipairs(self.connections) do
		c:Disconnect()
	end
	self.screen:Destroy()
	self.ctx.onClose()
end

function HeroesScreen:save(): any
	return self.ctx.save()
end

function HeroesScreen:slots(): { any }
	return self:save().teams[self.team + 1].slots
end

------------------------------------------------------------ pedidos

-- Um pedido por vez; a tela se atualiza quando o save novo chega
function HeroesScreen:ask(name: string, value: any): any
	if self.busy then
		return { ok = false, busy = true }
	end
	self.busy = true
	local r = self.ctx.ask(name, value)
	self.busy = false
	return r
end

function HeroesScreen:place(slot: number, id: string)
	self.placing = nil
	self:select(id)
	self:ask("assignSlot", { team = self.team, slot = slot, id = id })
end

function HeroesScreen:remove(slot: number)
	local r = self:ask("clearSlot", { team = self.team, slot = slot })
	if not r.ok and not r.busy then
		Kit.toast(t("heroes.cantEmpty"))
	end
end

function HeroesScreen:add(id: string)
	local free = Heroes.firstFreeSlot(self:save(), self.team)
	if free >= 0 then
		self:place(free, id)
	else
		self.placing = id
		Kit.toast(t("heroes.pickSlot"))
	end
end

-- Vender por gemas: confere as regras antes (para explicar o porquê) e pede confirmação
function HeroesScreen:sell(hero: any)
	local why = Sell.block(self:save(), hero.id, balance)
	if why then
		Kit.toast(t(`sell.no.{why}`, { n = balance.sell.minKeep }))
		return
	end
	local own = self:save().heroes[hero.id]
	local price = Sell.price(hero, balance, own)
	local W = 460
	local body, close = Kit.modal(self.ctx.root, t("sell.title"), W, 200)
	local box = Kit.frame(body, 0, 0, 130, 120)
	local look, tint = lookOf(hero.id, own)
	Images.loadHero(look, Variant.special(tint) ~= nil)
	Sprite.view(box, look, 130, 120, { variant = tint })(0)
	Kit.text(body, hero.name, 140, 0, W - 140, 26, { size = Kit.fit(hero.name, 19, W - 140), align = LEFT, bold = true })
	Kit.icon(body, "gem", 140, 30, 26)
	Kit.text(body, `+{Text.number(price)}`, 172, 28, 130, 30, { size = 24, color = hex("2a8ca0"), align = LEFT, bold = true })
	local vx = if balance.sell.variantMult and own.variant then balance.sell.variantMult[own.variant] or 1 else 1
	if vx > 1 then
		Kit.text(body, t("sell.variant", { name = t(`variant.{own.variant}`), x = vx }), 306, 33, W - 306, 22, { size = 12, color = Theme.inkSoft, align = LEFT, bold = true })
	end
	local warn = t("sell.warn", { lv = own.level, seals = own.seals or 0 })
	Kit.text(body, warn, 140, 62, W - 140, 34, { size = 11, color = Theme.inkSoft, align = LEFT, wrap = true })
	Kit.text(body, t("sell.once"), 140, 98, W - 140, 34, { size = 11, color = Theme.inkSoft, align = LEFT, wrap = true })
	Kit.button(body, t("common.cancel"), 0, 156, 150, 40, "neutral", close)
	Kit.button(body, t("sell.confirm", { n = Text.number(price) }), 160, 156, W - 160, 40, "danger", function()
		local r = self:ask("sellHero", hero.id)
		if r.busy then
			return
		end
		close()
		if r.ok then
			Sfx.play("buy")
			Kit.toast(t("sell.done", { name = hero.name, n = Text.number(r.gems) }), true)
			self.selected = nil
			self:refresh()
		elseif r.reason then
			Kit.toast(t(`sell.no.{r.reason}`, { n = balance.sell.minKeep }))
		end
	end)
end

function HeroesScreen:select(id: string)
	if self.selected ~= id then
		self.selected = id
		self.anim, self.animStart = "idle", self.time
		self:refresh()
	end
end

------------------------------------------------------------ arrastar

function HeroesScreen:grab(target: GuiObject, id: string, from: number?)
	target.InputBegan:Connect(function(input)
		local touch = input.UserInputType == Enum.UserInputType.Touch
		if (not touch and input.UserInputType ~= Enum.UserInputType.MouseButton1) or self.drag then
			return
		end
		self.drag = { id = id, from = from, input = input, touch = touch, x = input.Position.X, y = input.Position.Y, at = self.time }
	end)
end

function HeroesScreen:dragStart()
	local d = self.drag
	d.active = true
	self.grid.ScrollingEnabled = false
	local ghost = Kit.frame(self.screen, 0, 0, 110, 96)
	ghost.AnchorPoint = Vector2.new(0.5, 0.7)
	ghost.ZIndex = 800
	local own = self:save().heroes[d.id]
	d.ghost = ghost
	local look, tint = lookOf(d.id, own)
	d.tick = Sprite.view(ghost, look, 110, 96, { anim = "walk", variant = tint })
	self:dragTo(d.x, d.y)
end

function HeroesScreen:dragTo(x: number, y: number)
	local d = self.drag
	local corner = self.ctx.root.AbsolutePosition
	d.sx = (x - corner.X) / Stage.scale
	d.sy = (y - corner.Y) / Stage.scale
	d.ghost.Position = UDim2.fromOffset(d.sx, d.sy)
end

-- É o mesmo dedo (ou o mouse) que pegou o card?
local function sameInput(d: any, input: InputObject, mouse: Enum.UserInputType): boolean
	return if d.touch then input == d.input else input.UserInputType == mouse
end

function HeroesScreen:dragMove(input: InputObject)
	local d = self.drag
	if not d or not sameInput(d, input, Enum.UserInputType.MouseMovement) then
		return
	end
	local p = input.Position
	if not d.active then
		if math.abs(p.X - d.x) + math.abs(p.Y - d.y) < 8 then
			return
		end
		if d.touch and d.from == nil then -- o dedo andou antes de segurar: está rolando a lista
			self.drag = nil
			return
		end
		self:dragStart()
	end
	self:dragTo(p.X, p.Y)
end

function HeroesScreen:dragEnd(input: InputObject)
	local d = self.drag
	if not d or not sameInput(d, input, Enum.UserInputType.MouseButton1) then
		return
	end
	self.drag = nil
	if not d.active then
		return
	end
	d.ghost:Destroy()
	self.grid.ScrollingEnabled = true
	for slot, at in pairs(SLOT_AT) do
		local x, y = SLOTS_X + at[1] * (SLOT_W + 8), SLOTS_Y + at[2] * (SLOT_H + 8)
		if d.sx >= x and d.sx <= x + SLOT_W and d.sy >= y and d.sy <= y + SLOT_H then
			if slot ~= d.from then
				self:place(slot, d.id)
			end
			return
		end
	end
	if d.from and d.sx < 14 + LEFT_W and d.sy > SLOTS_Y + 2 * (SLOT_H + 8) + 10 then
		self:remove(d.from) -- soltou na lista: sai do time
	end
end

------------------------------------------------------------ lado esquerdo

function HeroesScreen:buildLeft()
	self.leftRoot:ClearAllChildren()
	self.setTab(self.tab)
	self.ticks, self.slotTicks, self.cards, self.slotFrames = {}, {}, {}, {}
	self.listKey, self.slotKey = nil, nil
	if self.tab == "collection" then
		local panel = Kit.panel(self.leftRoot, 14, TOP, LEFT_W, 620)
		self.grid, self.setHeight = Kit.scroll(panel, 0, 0, LEFT_W - 14, 602)
		return
	end

	-- time
	local panel = Kit.panel(self.leftRoot, 14, TOP, LEFT_W, 276)
	local tabs = {}
	for i = 1, Save.TEAM_COUNT do
		tabs[i] = { id = tostring(i - 1), text = t("heroes.team", { n = i }) }
	end
	self.setTeam = Kit.tabs(panel, tabs, 0, 0, 110, 34, 13, function(id)
		self.team = tonumber(id)
		self.placing = nil
		self:refresh()
	end)
	self.dot = Kit.frame(panel, 0, 5, 9, 9, Theme.ink)
	self.dot.ZIndex = 60
	Kit.frame(self.dot, 2, 2, 5, 5, Theme.basil)
	Kit.frame(panel, 0, 34, LEFT_W - 22, 3, Theme.ink)
	self.useZone = Kit.frame(panel, 0, 0, LEFT_W - 22, 34)
	Kit.text(panel, t("heroes.back"), 0, 41, SLOT_W, 16, { size = 12, color = Theme.inkSoft })
	Kit.text(panel, t("heroes.front"), SLOT_W + 8, 41, SLOT_W, 16, { size = 12, color = Theme.inkSoft })
	self.slotZone = Kit.frame(panel, 0, 60, SLOT_W * 2 + 8, SLOT_H * 2 + 8)
	local _, power = Kit.box(panel, 630, 45, 210, 203, 3, hex("3b2a22"))
	Kit.text(power, t("heroes.teamPower"), 0, 14, 204, 22, { size = 14, color = Theme.white })
	self.teamPower = Kit.text(power, "", 0, 38, 204, 36, { size = 28, color = Theme.gold, bold = true })
	self.dragHintLabel = Kit.text(power, t(if Console.isGamepad() then "heroes.gamepadHint" else "heroes.dragHint"), 12, 80, 180, 46, { size = 11, color = hex("e9cfa5"), wrap = true })
	Kit.button(power, t("heroes.best"), 12, 140, 180, 40, "primary", function()
		local r = self:ask("bestTeam", self.team)
		if r.ok and r.changed then
			self.placing = nil
			Sfx.play("buy")
			Kit.toast(t("heroes.bestDone"), true)
		elseif r.ok then
			Kit.toast(t("heroes.bestAlready"))
		end
	end, "star")

	-- lista
	local list = Kit.panel(self.leftRoot, 14, TOP + 286, LEFT_W, 334)
	local _, search = Kit.box(list, 0, 0, 244, 34, 3, hex("fff6e0"))
	local input = Kit.make("TextBox", {
		Position = UDim2.fromOffset(6, 0),
		Size = UDim2.fromOffset(226, 28),
		BackgroundTransparency = 1,
		FontFace = Theme.font,
		TextSize = 16,
		TextColor3 = Theme.ink,
		PlaceholderText = t("heroes.search"),
		PlaceholderColor3 = Theme.inkSoft,
		Text = self.filters.search,
		TextXAlignment = LEFT,
		ClearTextOnFocus = false,
		Parent = search,
	})
	input:GetPropertyChangedSignal("Text"):Connect(function()
		self.filters.search = string.sub(input.Text, 1, 30)
		self:refreshList()
	end)
	local function field(x: number, w: number, name: string, all: string?, ids: { string }, prefix: string)
		local options = {}
		if all then
			options[1] = { id = "", text = t(all) }
		end
		for _, id in ipairs(ids) do
			table.insert(options, { id = id, text = t(`{prefix}.{id}`) })
		end
		Kit.select(self.screen, list, x, 0, w, options, function(id)
			self.filters[name] = if id == "" then nil else id
			self:refreshList()
		end)
	end
	self.filters.cls, self.filters.rarity, self.filters.sort = nil, nil, "power"
	field(252, 206, "cls", "heroes.allClasses", Roster.CLASSES, "class")
	field(466, 222, "rarity", "heroes.allRarities", Roster.RARITIES, "rarity")
	field(696, 144, "sort", nil, Heroes.SORTS, "heroes.sort")
	self.grid, self.setHeight = Kit.scroll(list, 0, 42, LEFT_W - 14, 272)
end

function HeroesScreen:listItems(): { any }
	local save = self:save()
	local items = {}
	if self.tab == "collection" then
		local all = Util.stableSort(Game.roster, function(a, b)
			return a.num - b.num
		end)
		for i, hero in ipairs(all) do
			local own = save.heroes[hero.id]
			local sold = not own and Sell.wasSold(save, hero.id) -- já teve: aparece, com a marca de vendido
			items[i] = {
				hero = hero,
				level = own and own.level,
				variant = own and own.variant,
				skin = Skins.worn(own),
				locked = not own and not sold,
				sold = sold,
				foot = `#{hero.num}`,
			}
		end
	else
		local slots = self:slots()
		for i, h in ipairs(Heroes.listOwned(save, Game.roster, balance, self.filters)) do
			items[i] = {
				hero = h.hero,
				level = h.level,
				seals = h.seals,
				variant = h.variant,
				skin = Skins.worn(h.owned),
				weapon = h.weapon and h.weapon.kind,
				foot = Text.number(h.power),
				inTeam = table.find(slots, h.hero.id) ~= nil,
			}
		end
	end
	return items
end

-- Cards da lista (ou da coleção). Só refaz quando algo que aparece neles mudou.
function HeroesScreen:refreshList()
	local collection = self.tab == "collection"
	local items = self:listItems()
	local todo = if collection then {} else (Heroes.todo(self:save(), Game.balance))
	local key = self.tab
	for _, it in ipairs(items) do
		key ..= `|{it.hero.id},{it.level},{it.seals},{it.variant},{it.inTeam},{it.skin},{it.weapon},{todo[it.hero.id]},{it.sold}`
	end
	if key ~= self.listKey then
		self.listKey = key
		self.grid:ClearAllChildren()
		self.ticks, self.cards = {}, {}
		local cols = if collection then 7 else 6
		local cell = if collection then 119 else 138
		local w = if collection then 111 else 126
		for i, it in ipairs(items) do
			local id = it.hero.id
			local card = HeroCard.full(self.grid, 2 + (i - 1) % cols * cell, 4 + (i - 1) // cols * 180, w, it.hero, it)
			local fw = Kit.textWidth(it.foot, 11) + 10
			local foot = Kit.frame(card.root, (w - fw) / 2, HeroCard.FULL_HEIGHT - 8, fw, 15, Theme.ink)
			foot.ZIndex = 8
			Kit.text(foot, it.foot, 0, 0, fw, 15, { size = 11, color = if collection then Theme.white else Theme.gold })
			if it.inTeam or it.sold then
				local text = t(if it.sold then "sell.soldTag" else "heroes.inTeam")
				local tw = Kit.textWidth(text, 9) + 8
				local tag, tagIn = Kit.box(card.root, w - tw - 6, 22, tw, 17, 2, if it.sold then Theme.tomato else Theme.basil)
				tag.ZIndex = 8
				Kit.text(tagIn, text, 0, 0, tw - 4, 13, { size = 9, color = Theme.white })
			end
			if todo[id] then -- já pode subir de nível
				local mark, red = Kit.box(card.root, w - 32, 44, 26, 26, 3, Theme.tomato)
				mark.ZIndex = 9
				Kit.text(red, "!", 0, 0, 20, 20, { size = 16, color = Theme.white, bold = true }).ZIndex = 10
			end
			local button = Kit.click(card.root, function()
				self:select(id)
			end)
			if not collection then
				self:grab(button, id, nil)
			end
			self.cards[id] = card
			table.insert(self.ticks, card.tick)
		end
		if #items == 0 then
			Kit.text(self.grid, t("heroes.none"), 0, 20, 800, 24, { size = 14, color = Theme.inkSoft })
		end
		self.setHeight(8 + math.ceil(#items / cols) * 180)
	end
	for id, card in pairs(self.cards) do
		card.select(id == self.selected)
	end
end

function HeroesScreen:refreshTeam()
	local save = self:save()
	local slots = self:slots()
	self.setTeam(tostring(self.team))
	self.dot.Position = UDim2.fromOffset(save.activeTeam * 114 + 97, 5)
	self.teamPower.Text = Text.number(Heroes.teamPowerOf(save, Game.roster, self.team, balance))
	local key = `{self.team}|{save.activeTeam}|{self.selected}`
	for _, id in ipairs(slots) do
		local own = id and save.heroes[id]
		key ..= `|{id},{own and own.level},{own and own.variant},{own and own.skin}`
	end
	if key == self.slotKey then
		return
	end
	self.slotKey = key
	self.useZone:ClearAllChildren()
	if save.activeTeam == self.team then
		local text = t("heroes.active")
		local w = Kit.textWidth(text, 13) + 20
		local _, tag = Kit.box(self.useZone, LEFT_W - 22 - w, 4, w, 24, 2, Theme.basil)
		Kit.text(tag, text, 0, 0, w - 4, 20, { size = 13, color = Theme.white })
	else
		Kit.button(self.useZone, t("heroes.useTeam"), LEFT_W - 22 - 190, 0, 190, 32, "primary", function()
			local n = self.team
			local r = self:ask("useTeam", n)
			if r.ok then
				Kit.toast(t("heroes.teamActive", { n = n + 1 }), true)
			elseif not r.busy then
				Kit.toast(t("heroes.teamEmpty"))
			end
		end)
	end

	self.slotZone:ClearAllChildren()
	self.slotTicks, self.slotFrames = {}, {}
	for slot, at in pairs(SLOT_AT) do
		local id = slots[slot + 1]
		local hero = heroOf(id)
		local own = hero and save.heroes[id]
		local x, y = at[1] * (SLOT_W + 8), at[2] * (SLOT_H + 8)
		local base = if hero and id == self.selected then Theme.gold elseif hero then Theme.ink else Theme.creamDeep
		local outer = Kit.frame(self.slotZone, x, y, SLOT_W, SLOT_H, base)
		local inner = Kit.frame(outer, 3, 3, SLOT_W - 6, SLOT_H - 6, if hero then hex("f8ecd0") else hex("e2d0ae"))
		self.slotFrames[slot] = { outer = outer, base = base }
		local place = t(`heroes.slot.{Heroes.SLOT_KEYS[slot + 1]}`)
		Kit.text(inner, place, 6, 3, 150, 14, { size = 10, color = Theme.inkSoft, align = LEFT }).ZIndex = 3
		if hero then
			local box = Kit.frame(inner, 4, 6, 104, 76)
			local look, tint = lookOf(id, own)
			Images.loadHero(look, Variant.special(tint) ~= nil)
			table.insert(self.slotTicks, Sprite.view(box, look, 104, 76, { variant = tint }))
			Kit.text(inner, hero.name, 114, 18, SLOT_W - 126, 36, { size = 13, align = LEFT, wrap = true })
			Kit.text(inner, t("common.level", { n = own.level }), 114, 56, 120, 16, { size = 11, color = Theme.inkSoft, align = LEFT })
		else
			Kit.text(inner, "+", 0, 0, SLOT_W - 6, SLOT_H - 6, { size = 34, color = Theme.creamDeep })
		end
		local button = Kit.click(outer, function()
			if self.placing then
				if self.placing == id then
					self.placing = nil
				else
					self:place(slot, self.placing)
				end
			elseif hero then
				if self.selected == id then
					self.placing = id
					Kit.toast(t("heroes.moveSlot"))
				else
					self:select(id)
				end
			elseif self.selected and save.heroes[self.selected] then
				self:place(slot, self.selected)
			end
		end)
		if hero then
			self:grab(button, id, slot)
		end
	end
end

------------------------------------------------------------ detalhe

function HeroesScreen:refreshDetail()
	local save = self:save()
	local hero = heroOf(self.selected)
	local own = hero and save.heroes[hero.id]
	local slot = if hero and self.tab == "team" then (table.find(self:slots(), hero.id) or 0) - 1 else -1
	local key = `{self.selected}|{self.tab}|{slot}|{self.anim}|{self.animStart}|{hero and Sell.wasSold(save, hero.id)}`
	if own then
		key ..= `|{own.level}|{own.xp}|{own.seals}|{own.variant}|{own.weapon}|{own.skin}`
		for _, v in ipairs(Variants.VARIANT_IDS) do
			key ..= tostring(own.variants and own.variants[v])
		end
	end
	if key == self.detailKey then
		return
	end
	self.detailKey = key
	self.detailTick = nil
	local d = self.detail
	d:ClearAllChildren()
	if not hero then
		Kit.text(d, t("heroes.pick"), 0, 40, DETAIL_W - 22, 24, { size = 14, color = Theme.inkSoft })
		return
	end
	local W = DETAIL_W - 22
	local info = Heroes.heroInfo(save, hero, balance)
	self:detailStage(hero, own, W)

	-- nome, raridade e classe
	Kit.text(d, hero.name, 0, 202, W, 26, { size = Kit.fit(hero.name, 21, W), align = LEFT, bold = true })
	local sw = Kit.stars(d, 0, 231, hero.rarity, 14)
	local _, tw = Kit.rarityTag(d, sw + 8, 228, hero.rarity)
	Kit.text(d, t(`class.{hero.class}`), sw + tw + 18, 228, 150, 20, { size = 12, color = Theme.inkSoft, align = LEFT })
	local y = 254
	if own then
		local max = Heroes.maxLevel(own, balance)
		local text = `{t("common.level", { n = own.level })}/{max}`
		local lw = Kit.textWidth(text, 13) + 8
		Kit.text(d, text, 0, y, lw, 16, { size = 13, align = LEFT })
		local set = Kit.bar(d, lw, y + 2, W - lw, 12, Theme.aqua)
		set(if own.level >= max then 0 else (own.xp or 0) / Heroes.heroXpToNext(own.level, balance))
		y += 21
	end

	-- status
	local half = (W - 10) / 2
	HeroModals.statRow(d, 0, y, half, "HP", Text.number(info.stats.hp))
	HeroModals.statRow(d, half + 10, y, half, "ATK", Text.number(info.stats.atk))
	HeroModals.statRow(d, 0, y + 23, half, "DEF", Text.number(info.stats.def))
	HeroModals.statRow(d, half + 10, y + 23, half, "VEL", Text.number(Util.round(info.stats.spd)))
	HeroModals.statRow(d, 0, y + 46, W, t("heroes.power"), Text.number(info.power), nil, true)
	y += 72

	-- selos e variantes: tocar no título explica
	local function titled(text: string, hint: string)
		local label = Kit.text(d, text, 0, y, 100, 22, { size = 12, align = LEFT })
		Kit.click(label, function()
			Kit.toast(t(hint))
		end)
	end
	titled(t("heroes.seals"), "heroes.sealsHint")
	for i = 1, balance.seals.max do
		local seal = Kit.frame(d, 104 + (i - 1) * 24, y + 4, 14, 14, Theme.ink)
		seal.Rotation = 45
		Kit.frame(seal, 2, 2, 10, 10, if i <= info.seals then Theme.gold else Theme.creamDark)
	end
	Kit.text(d, `+{info.seals}`, W - 60, y, 60, 22, { size = 13, align = RIGHT, bold = true })
	y += 24
	if own then
		titled(t("variant.title"), "variant.hint")
		for i, v in ipairs(Variants.VARIANT_IDS) do
			local has = v == "normal" or (own.variants ~= nil and own.variants[v] == true)
			local on = info.variant == v
			local x = 102 + (i - 1) * 28
			if on then
				Kit.frame(d, x - 3, y - 2, 26, 26, Theme.ink)
				Kit.frame(d, x - 1, y, 22, 22, Theme.white)
			end
			local swatch, swatchIn = Kit.box(d, x + 1, y + 2, 18, 18, 2, Theme.creamDark)
			if has then
				Variant.swatch(swatchIn, v)
			else
				Kit.text(swatchIn, "?", 0, 0, 14, 14, { size = 11, color = Theme.inkSoft })
			end
			Kit.click(swatch, function()
				Kit.toast(`{t(`variant.{v}`)} · {t("variant.mult", { n = Variants.variantDef(v, balance).mult })}`)
				if has and not on then
					self:ask("variant", { id = hero.id, variant = v })
				end
			end)
		end
		Kit.text(d, `×{Variants.variantDef(info.variant, balance).mult}`, W - 60, y, 60, 22, { size = 13, align = RIGHT, bold = true })
		y += 27
	end

	-- vender por gemas (só aparece para quem ainda pode ser vendido um dia)
	local sellRow = own ~= nil
	local bottom = if sellRow then 522 else 560

	-- habilidades
	local skills = Skills[hero.id]
	local area, setHeight = Kit.scroll(d, 0, y, W, bottom - y)
	local sy = 0
	for _, kind in ipairs(if skills then { "passive", "special" } else {}) do
		local s = skills[kind]
		local title = `{t(`summon.{kind}`)}: {s.name}`
		local th, dh = Kit.lines(title, 11, W - 28) * 13, Kit.lines(s.desc, 11, W - 28) * 13
		local _, inner = Kit.box(area, 0, sy, W - 10, th + dh + 10, 2, hex("fff6e0"))
		Kit.text(inner, title, 7, 3, W - 28, th, { size = 11, color = hex("7c3219"), align = LEFT, wrap = true, bold = true })
		Kit.text(inner, s.desc, 7, 3 + th, W - 28, dh, { size = 11, align = LEFT, wrap = true })
		sy += th + dh + 14
	end
	setHeight(sy)

	-- botões
	local buttons = {}
	if own and self.tab == "team" then
		if slot >= 0 then
			table.insert(buttons, { t("btn.remove"), "danger", function()
				self:remove(slot)
			end })
		else
			table.insert(buttons, { t("heroes.add"), "clay", function()
				self:add(hero.id)
			end })
		end
	end
	if own then
		table.insert(buttons, { t("btn.evolve"), "primary", function()
			self.evolve = HeroModals.evolve(self, hero, function()
				self.evolve = nil
			end)
		end })
	end
	if own then
		table.insert(buttons, { t("weapon.title"), "clay", function()
			WeaponView.pickFor(self, hero)
		end })
	end
	table.insert(buttons, { t("btn.details"), "neutral", function()
		HeroModals.details(self, hero)
	end })
	if sellRow then
		if Sell.wasSold(save, hero.id) then
			Kit.text(d, t("sell.no.soldBefore"), 0, 528, W, 32, { size = 11, color = Theme.inkSoft, wrap = true })
		else
			local price = Text.number(Sell.price(hero, balance, save.heroes[hero.id]))
			Kit.button(d, t("sell.confirm", { n = price }), 0, 527, W, 33, "neutral", function()
				self:sell(hero)
			end, "gem")
		end
	end
	local bw = (W - 6 * (#buttons - 1)) / math.max(3, #buttons)
	for i, b in ipairs(buttons) do
		Kit.button(d, b[1], (i - 1) * (bw + 6), 566, bw, 34, b[2], b[3])
	end
end

-- Palco do detalhe, com a animação escolhida nos botões de baixo
function HeroesScreen:detailStage(hero: any, own: any, W: number)
	local d = self.detail
	local border = if hero.rarity == "Mitico" then hex("c44fd0") elseif hero.rarity == "Lendario" then hex("d79a1d") else Theme.ink
	local stage = Kit.frame(Kit.frame(d, 0, 0, W, 152, border), 3, 3, W - 6, 146, Theme.white)
	stage.ClipsDescendants = true
	Variant.gradient(stage, { "fffdf4", "e6cfa3" }, 90)
	Kit.frame(stage, 0, 104, W - 6, 42, Theme.ink, 0.84)
	local look, variant = lookOf(hero.id, own)
	Images.loadHero(look, Variant.special(variant) ~= nil)
	self.detailTick = Sprite.view(stage, look, W - 6, 146, {
		anim = self.anim,
		next = if self.anim == "summon" then "idle" else nil,
		loopAfter = 0.5,
		variant = variant,
		pad = 6,
	})
	if not own then
		local text = t(if Sell.wasSold(self:save(), hero.id) then "sell.soldTag" else "heroes.notOwned")
		local tw = Kit.textWidth(text, 12) + 14
		local tag, tagIn = Kit.box(stage, 6, 6, tw, 22, 2, Theme.tomato)
		tag.ZIndex = 6
		Kit.text(tagIn, text, 0, 0, tw - 4, 18, { size = 12, color = Theme.white })
	end
	for i, a in ipairs(ANIMS) do
		local on = a == self.anim
		local chip, chipIn = Kit.box(d, (i - 1) % 5 * 72, 157 + (i - 1) // 5 * 22, 69, 20, 2, if on then Theme.aqua else Theme.creamDark)
		Kit.text(chipIn, t(`anim.{a}`), 0, 0, 65, 16, { size = 9, color = if on then Theme.white else Theme.ink })
		Kit.click(chip, function()
			self.anim, self.animStart = a, self.time
			self:refreshDetail()
		end)
	end
end

------------------------------------------------------------ atualização

function HeroesScreen:refresh()
	local save = self:save()
	local n = 0
	for _, hero in ipairs(Game.roster) do
		if save.heroes[hero.id] then
			n += 1
		end
	end
	self.owned.Text = t("heroes.owned", { n = n, total = #Game.roster })
	if self.tab == "team" then
		self:refreshTeam()
	end
	self:refreshList()
	self:refreshDetail()
	if self.evolve then
		self.evolve.refresh()
	end
	Console.ensureFocus()
end

function HeroesScreen:tick(dt: number)
	self.time += dt
	local time = if self.ctx.visual.motion then self.time else 0
	for _, list in ipairs({ self.ticks, self.slotTicks }) do
		for _, f in ipairs(list) do
			f(time)
		end
	end
	if self.detailTick then
		self.detailTick(self.time - self.animStart)
	end
	if self.evolve then
		self.evolve.tick(time)
	end
	for _, s in pairs(self.slotFrames) do
		Kit.recolor(s.outer, if self.placing and self.time % 0.6 < 0.3 then Theme.basil else s.base)
	end
	local d = self.drag
	if d then
		if d.active then
			d.tick(self.time)
		elseif d.touch and self.time - d.at > HOLD then
			self:dragStart()
		end
	end
end

return HeroesScreen
