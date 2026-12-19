--!nonstrict
-- Primeira tela de uma conta nova: três caixas de pizza fechadas. O que sair delas é o time inicial.
-- O sorteio é do servidor (Core/Starter); aqui só se abre caixa.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Game = require(Shared.Game)
local Roster = require(Shared.Core.Roster)
local Starter = require(Shared.Core.Starter)
local Text = require(Shared.Text)
local Console = require("./Console")
local Images = require("./Images")
local Kit = require("./Kit")
local Reveal = require("./Reveal")
local Sfx = require("./Sfx")
local Sprite = require("./Sprite")
local Stage = require("./Stage")
local Theme = require("./Theme")
local Variant = require("./Variant")

local t = Text.t
local hex = Theme.hex
local TOTAL = Game.balance.start.starterSpins
local CARD_W, CARD_H, GAP, CARD_Y = 280, 356, 40, 178

local StarterScreen = {}

local function glow(parent: Instance, cx: number, cy: number, size: number, clear: number): ImageLabel
	return Kit.make("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(cx, cy),
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		Image = Images.get("ui_glow"),
		ImageTransparency = clear,
		Parent = parent,
	})
end

-- Caixa fechada. isNext = é a próxima a abrir: pula e tem o botão em vermelho
local function closedBox(self: any, parent: Instance, i: number, isNext: boolean)
	local _, lid = Kit.slab(parent, 0, 0, CARD_W, CARD_H, if isNext then "gold" else "night")
	for k = 0, 1 do -- abas do papelão
		Kit.frame(lid, if k == 0 then 14 else CARD_W - 28, 14, 8, CARD_H - 60, hex("a8650f"), if isNext then 0.7 else 0.9)
	end
	glow(lid, CARD_W / 2 - 3, 136, 250, if isNext then 0.1 else 0.8)
	local pizza = Kit.icon(lid, "pizza", CARD_W / 2 - 78, 60, 150)
	if not isNext then
		pizza.ImageColor3 = hex("8a6470")
	end
	local label = Kit.ribbon(parent, if isNext then t("starter.open") else tostring(i), 10, CARD_H - 84, CARD_W - 20, 60, 25, if isNext then "danger" else "off")
	label.TextSize = 25
	if isNext then
		Kit.click(parent, self.spin)
		table.insert(self.ticks, function(time: number)
			parent.Position = UDim2.fromOffset(parent:GetAttribute("X"), CARD_Y - math.floor(math.abs(math.sin(time * 3)) * 4 + 0.5) * 3)
			pizza.Rotation = math.sin(time * 6) * 6
		end)
	end
end

-- Herói que saiu
local function heroCard(self: any, parent: Instance, r: any)
	local hero = Roster.findHero(Game.roster, r.heroId)
	local color = Theme.rarity[r.rarity]
	local _, border = Kit.box(parent, 0, 0, CARD_W, CARD_H, 3, color)
	if r.rarity == "Mitico" then
		Kit.rainbow(border)
	end
	local iw = CARD_W - 18
	local paper = Kit.frame(border, 6, 6, iw, CARD_H - 18, Theme.cream)
	local art = Kit.frame(paper, 0, 0, iw, 226, Theme.white)
	art.ClipsDescendants = true
	local special = Variant.special(if hero then r.variant else nil)
	local back = Variant.artColors(special)
	if back then
		Variant.gradient(art, back, 90)
	else
		Kit.shade(art, color:Lerp(Theme.white, 0.35), color:Lerp(Theme.cream, 0.8))
	end
	glow(art, iw / 2, 130, 280, 0.35)
	Kit.frame(paper, 0, 226, iw, 4, Theme.ink)
	if not hero then -- não havia herói livre nessa raridade: veio um item
		Kit.icon(art, "scroll", iw / 2 - 60, 50, 120)
		Kit.text(paper, Reveal.fallbackLabel(r.fallback), 8, 240, iw - 16, 60, { size = 16, wrap = true })
		return
	end
	Images.loadHero(hero.id, special ~= nil)
	local box = Kit.frame(art, 10, 12, iw - 20, 208)
	table.insert(self.ticks, Sprite.view(box, hero.id, iw - 20, 208, { variant = r.variant }))
	if special then
		Variant.tag(art, special, 8, 8, 12)
	end
	Kit.text(paper, hero.name, 8, 234, iw - 16, 32, { size = 19, pixel = false })
	local stars = Roster.rarityStars(r.rarity) * 21
	local tag = Kit.textWidth(t(`rarity.{r.rarity}`), 11) + 14
	local x = (iw - stars - 8 - tag) / 2
	Kit.stars(paper, x, 270, r.rarity, 20)
	Kit.rarityTag(paper, x + stars + 8, 270, r.rarity)
	Kit.text(paper, t(`class.{hero.class}`), 8, 302, iw - 16, 24, { size = 14, color = Theme.inkSoft, pixel = false })
end

-- ctx = { root, visual, save, ask, onClose }
function StarterScreen.open(ctx: any): any
	local self: any = { ticks = {}, time = 0 }
	local veil = Kit.veil(ctx.root, 400, hex("1c0810"), 0.12)
	local handle = Console.layer(veil)
	local rays = Kit.make("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(640, 350),
		Size = UDim2.fromOffset(1500 * Stage.spread(), 1500 * Stage.spread()),
		BackgroundTransparency = 1,
		Image = Images.get("ui_rays"),
		ImageColor3 = hex("ffb24a"),
		ImageTransparency = 0.8,
		Parent = veil,
	})

	function self.spin()
		if self.busy or self.reveal then
			return
		end
		self.busy = true -- o herói novo só aparece na mesa depois que a caixa abre
		local r = ctx.ask("spinStarter")
		self.busy = false
		if self.closed then
			return
		end
		if not r.ok then
			self:draw()
			return
		end
		self.reveal = Reveal.new(ctx.root, {
			results = { r.result },
			closeLabel = t(if r.left == 0 then "starter.seeTeam" else "starter.next"),
			onClose = function()
				self.reveal:destroy()
				self.reveal = nil
				self:draw()
			end,
		})
	end

	function self.start()
		if self.busy then
			return
		end
		self.busy = true
		local r = ctx.ask("finishStarter")
		self.busy = false
		if r.ok then
			Sfx.play("win")
		end
	end

	function self:draw()
		if self.zone then
			self.zone:Destroy()
		end
		self.ticks = {}
		local results = ctx.save().starter.results
		local left = TOTAL - #results
		local zone = Kit.frame(veil, 0, 0, 1280, 720)
		self.zone = zone
		Kit.ribbon(zone, string.upper(t(if left > 0 then "starter.title" else "starter.ready")), 240, 36, 800, 72, 30).TextSize = 30
		local hint = if left == 0 then t("starter.readyHint") elseif left == 1 then t("starter.hintLast") else t("starter.hint", { n = left })
		Kit.text(zone, hint, 0, 122, 1280, 34, { size = 18, color = Theme.white, outline = 2, pixel = false })
		local x0 = (1280 - TOTAL * CARD_W - (TOTAL - 1) * GAP) / 2
		for i = 1, TOTAL do
			local x = x0 + (i - 1) * (CARD_W + GAP)
			Kit.frame(zone, x + 6, CARD_Y + 14, CARD_W - 12, CARD_H, Theme.ink, 0.55)
			local spot = Kit.frame(zone, x, CARD_Y, CARD_W, CARD_H)
			spot:SetAttribute("X", x)
			if results[i] then
				heroCard(self, spot, results[i])
			else
				closedBox(self, spot, i, i == #results + 1)
			end
		end
		local mainBtn: GuiObject
		if left > 0 then
			mainBtn = Kit.button(zone, t("starter.spin", { n = left }), 440, 582, 400, 76, "primary", self.spin)
		else
			mainBtn = Kit.button(zone, t("starter.play"), 440, 582, 400, 76, "play", self.start)
		end
		handle.setDefault(mainBtn)
		Console.ensureFocus()
	end

	function self:refresh()
		if not Starter.needed(ctx.save()) then
			self:close()
		elseif not self.busy and not self.reveal then
			self:draw()
		end
	end

	function self:tick(dt: number)
		self.time += dt
		if self.reveal then
			self.reveal:tick(dt)
			return
		end
		local time = if ctx.visual.motion then self.time else 0
		rays.Rotation = time * 6 % 360
		for _, f in ipairs(self.ticks) do
			f(time)
		end
	end

	function self:close()
		if self.closed then
			return
		end
		self.closed = true
		handle.pop()
		if self.reveal then
			self.reveal:destroy()
		end
		veil:Destroy()
		ctx.onClose()
	end

	self:draw()
	return self
end

return StarterScreen
