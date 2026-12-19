--!nonstrict
-- Prêmio diário: cartão fidelidade da pizzaria. Cada dia pego ganha um carimbo; o 7º é o prêmio grande.
-- Visual no estilo "Daily Rewards" do pacote Steal with Spider Arms (Intelfy): cartas coloridas numa fileira,
-- o dia 7 maior com fita de JACKPOT, faixa da sequência com a chama e o botão verde-limão grande.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DailyGift = require(Shared.Core.DailyGift)
local Items = require(Shared.Core.Items)
local Text = require(Shared.Text)
local Clock = require("./Clock")
local Console = require("./Console")
local Images = require("./Images")
local Kit = require("./Kit")
local Modern = require("./Modern")
local Sfx = require("./Sfx")
local Theme = require("./Theme")

local t = Text.t
local hex = Theme.hex
local LEFT = Enum.TextXAlignment.Left
local W, H = 1150, 452
local CARD_W, CARD_H, GAP, TOP = 146, 250, 10, 78
local BIG_X = (CARD_W + GAP) * 6
local BIG_W = W - BIG_X
local BOTTOM = TOP + CARD_H + 22
local SLAM = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

local GiftScreen = {}

-- O que o prêmio é, na ordem de mostrar: { ícone, texto }
local function parts(reward: any): { { string } }
	local out = {}
	if reward.freeSummons then
		table.insert(out, { "pizza", t(if reward.freeSummons == 1 then "gift.spin" else "gift.spins", { n = reward.freeSummons }) })
	end
	if reward.gems then
		table.insert(out, { "gem", t("gift.gems", { n = Text.number(reward.gems) }) })
	end
	if reward.gold then
		table.insert(out, { "coin", t("gift.gold", { n = Text.number(reward.gold) }) })
	end
	for _, def in ipairs(Items.ITEMS) do
		local n = (reward.items or {})[def.id]
		if n then
			table.insert(out, { Kit.itemIcon(def), `{n}× {t(`item.{def.id}`)}` })
		end
	end
	return out
end

local function rewardText(reward: any): string
	local names = {}
	for i, p in ipairs(parts(reward)) do
		names[i] = p[2]
	end
	return table.concat(names, " + ")
end

local function image(parent: Instance, name: string, cx: number, cy: number, size: number, clear: number): ImageLabel
	return Kit.make("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(cx, cy),
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		Image = Images.get(name),
		ImageTransparency = clear,
		Parent = parent,
	})
end

-- Círculo em degraus de pixel: uma faixa por linha
local function disc(parent: Instance, cx: number, cy: number, r: number, px: number, color: Color3, clear: number?)
	for y = -r, r - px, px do
		local mid = y + px / 2
		local half = math.floor(math.sqrt(r * r - mid * mid) / px + 0.5) * px
		Kit.frame(parent, cx - half, cy + y, half * 2, px, color, clear)
	end
end

-- Carimbo de pizza por cima do prêmio já pego. slam = acabou de ser pego: cai com força.
local function stamp(parent: Instance, cx: number, cy: number, size: number, slam: boolean)
	local r = size // 2
	local mark = Kit.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(cx, cy),
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		Rotation = -9,
		ZIndex = 8,
		Parent = parent,
	})
	disc(mark, r, r, r, 4, Theme.tomatoDark)
	disc(mark, r, r, r - 4, 4, hex("fff6e0"))
	disc(mark, r, r, r - 10, 4, Theme.tomato)
	local s = math.floor(size * 0.62)
	Kit.icon(mark, "pizza", r - s // 2, r - s // 2, s).ZIndex = 2
	if slam then
		local scale = Kit.make("UIScale", { Scale = 2.4, Parent = mark })
		TweenService:Create(scale, SLAM, { Scale = 1 }):Play()
	end
end

-- Valor curto do prêmio, para a etiqueta escura da carta
local function short(reward: any): string
	local list = parts(reward)
	local names = {}
	for i, p in ipairs(list) do
		names[i] = p[2]
	end
	return table.concat(names, " + ")
end

-- Um dos 6 primeiros dias. look: "done", "today" ou "next"
local function card(self: any, parent: Instance, n: number, look: string, slam: boolean)
	local today, done = look == "today", look == "done"
	local grow = if today then 14 else 0
	local x, y = (n - 1) * (CARD_W + GAP), TOP - grow
	local h = CARD_H + grow
	local face = Modern.card(parent, x, y, CARD_W, h, if today then "today" elseif done then "done" else "blue")
	local iw = CARD_W - 6
	Modern.text(face, if today then t("gift.today") else t("gift.day", { n = n }), 4, 8, iw - 8, 34, { size = if today then 30 else 26, stroke = 3, font = Modern.titleFont, fit = true })
	local part = parts(DailyGift.LIST[n])[1]
	if not done then
		image(face, "ui_glow", iw / 2, 104 + grow / 2, 150, if today then 0.1 else 0.55)
	end
	local size = 92
	local art = Kit.icon(face, part[1], iw / 2 - size / 2, 58 + grow / 2, size)
	Modern.label(face, short(DailyGift.LIST[n]), 6, h - 74, iw - 12, 62, 17)
	if done then
		art.ImageTransparency = 0.55
		stamp(face, iw / 2, 104, 96, slam)
	elseif today then
		Kit.click(face.Parent, self.claim)
		table.insert(self.ticks, function(time: number)
			art.Position = UDim2.fromOffset(iw / 2 - size / 2, 58 + grow / 2 - math.floor(math.abs(math.sin(time * 4)) * 4 + 0.5) * 2)
		end)
	end
end

-- O 7º dia: maior, roxo, com raios girando, as pizzas e a fita de JACKPOT
local function grand(self: any, parent: Instance, look: string, slam: boolean)
	local today, done = look == "today", look == "done"
	local h = CARD_H + 20
	local face = Modern.card(parent, BIG_X, TOP - 20, BIG_W, h, if today then "today" elseif done then "done" else "purple")
	face.ClipsDescendants = true
	local iw = BIG_W - 6
	local rays = image(face, "ui_rays", iw / 2, 118, 380, if done then 0.85 else 0.45)
	image(face, "ui_glow", iw / 2, 118, 240, if done then 0.7 else 0.05)
	Modern.text(face, if today then t("gift.today") else t("gift.day", { n = DailyGift.DAYS }), 4, 8, iw - 8, 36, { size = 30, stroke = 3, font = Modern.titleFont, fit = true })
	local big = Kit.icon(face, "pizza", iw / 2 - 52, 58, 104)
	big.ZIndex = 3
	for i = 0, 1 do
		local side = Kit.icon(face, "pizza", if i == 0 then 6 else iw - 70, 90, 64)
		side.Rotation = if i == 0 then -14 else 14
		side.ZIndex = 2
	end
	for i, at in ipairs({ { 0.5, 150, 40 }, { 0.26, 146, 32 }, { 0.74, 146, 32 } }) do
		Kit.icon(face, "gem", iw * at[1] - at[3] / 2, at[2], at[3]).ZIndex = if i == 1 then 5 else 4
	end
	local label = Modern.label(face, short(DailyGift.LIST[DailyGift.DAYS]), 6, h - 84, iw - 12, 72, 18)
	label.ZIndex = 6
	Modern.tag(parent, t("gift.jackpot"), BIG_X + BIG_W - 132, TOP - 42, 140, 36, { hex("ffe488"), hex("ffb21f") }, 12)
	if done then
		stamp(face, iw / 2, 118, 150, slam)
		return
	end
	table.insert(self.ticks, function(time: number)
		rays.Rotation = time * 14 % 360
		if today then
			big.Rotation = math.sin(time * 5) * 5
		end
	end)
	if today then
		Kit.click(face.Parent, self.claim)
	end
end

-- ctx = { root, visual, save, ask, onClose }
function GiftScreen.open(ctx: any): any
	local self: any = { ticks = {}, time = 0 }
	local body, close = Modern.window(ctx.root, t("gift.title"), "calendar", W, H, ctx.onClose)

	function self.claim()
		if self.busy or not DailyGift.state(ctx.save(), Clock.today()).ready then
			return
		end
		self.busy = true
		local r = ctx.ask("claimGift")
		self.busy = false
		if r.ok then
			Sfx.play(if r.day == DailyGift.DAYS then "win" else "claim")
			Kit.toast(t("gift.got", { what = rewardText(DailyGift.LIST[r.day]) }), true)
		end
	end

	function self:refresh()
		local s = DailyGift.state(ctx.save(), Clock.today())
		local key = `{s.ready}|{s.stamps}`
		if key == self.key then
			return
		end
		local slam = self.key ~= nil and not s.ready and ctx.visual.motion -- carimbou com a tela aberta
		self.key = key
		self.ticks = {}
		self.wait = nil
		if self.zone then
			self.zone:Destroy()
		end
		local zone = Kit.frame(body, 0, 0, W, H)
		self.zone = zone
		Modern.text(zone, t("gift.intro"), 0, 0, W, 30, { size = 24, color = Modern.C.cream, stroke = 2.5, font = Modern.titleFont, fit = true })
		Modern.text(zone, t("gift.rule"), 0, 30, W, 22, { size = 16, color = hex("c9ccd6"), stroke = 0 })
		for n = 1, DailyGift.DAYS do
			local look = if n <= s.stamps then "done" elseif n == s.next then "today" else "next"
			local last = slam and n == s.stamps
			if n == DailyGift.DAYS then
				grand(self, zone, look, last)
			else
				card(self, zone, n, look, last)
			end
		end
		local half = 560
		Modern.streak(zone, 0, BOTTOM + 6, half, 74, t("gift.streak", { n = s.stamps, of = DailyGift.DAYS }), s.stamps, DailyGift.DAYS)
		if s.ready then
			Modern.button(zone, t("gift.claim"), half + 24, BOTTOM, W - half - 24, 92, "go", self.claim)
		else
			Modern.button(zone, t("gift.tomorrow"), half + 24, BOTTOM, W - half - 24, 66, "off")
			self.wait = Modern.text(zone, Clock.resetIn(), half + 24, BOTTOM + 70, W - half - 24, 24, { size = 16, color = Modern.C.cream, stroke = 0 })
		end
		Console.ensureFocus()
	end

	function self:tick(dt: number)
		self.time += dt
		if self.wait then
			self.wait.Text = Clock.resetIn()
			if DailyGift.state(ctx.save(), Clock.today()).ready then -- virou o dia com a tela aberta
				self:refresh()
				return
			end
		end
		if ctx.visual.motion then
			for _, f in ipairs(self.ticks) do
				f(self.time)
			end
		end
	end

	function self:close()
		close()
	end

	self:refresh()
	return self
end

return GiftScreen
