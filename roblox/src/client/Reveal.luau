--!nonstrict
-- Revelação da invocação: a caixa cai, treme na cor da raridade, abre, mostra as cartas e termina no resumo.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Game = require(Shared.Game)
local Gacha = require(Shared.Core.Gacha)
local Roster = require(Shared.Core.Roster)
local Util = require(Shared.Core.Util)
local Skills = require(Shared.Data.Skills)
local Text = require(Shared.Text)
local Console = require("./Console")
local Images = require("./Images")
local Kit = require("./Kit")
local Sprite = require("./Sprite")
local Sfx = require("./Sfx")
local Stage = require("./Stage")
local Theme = require("./Theme")
local Variant = require("./Variant")

local t = Text.t
local hex = Theme.hex
local LEFT = Enum.TextXAlignment.Left
local CENTER = Vector2.new(0.5, 0.5)
local DROP, SHAKE, OPEN = 0.7, 2.6, 0.45 -- segundos de cada fase
local MAX_CARDS = 100 -- a automática pode juntar centenas: o resumo mostra os melhores

local Reveal = {}
Reveal.__index = Reveal

-- "2× Pergaminho Pequeno" ou "60 Moedas de Brainrot"
function Reveal.fallbackLabel(fb: any): string
	local parts = {}
	for id, n in pairs(fb.items or {}) do
		table.insert(parts, `{if n > 1 then `{n}× ` else ""}{t(`item.{id}`)}`)
	end
	local coins = fb.brainCoins or fb.coins or 0
	if coins > 0 then
		table.insert(parts, `{coins} {t("item.brainCoins")}`)
	end
	return table.concat(parts, " + ")
end

local function heroOf(r: any): any
	return if r.heroId then Roster.findHero(Game.roster, r.heroId) else nil
end

local function disc(parent: Instance, x: number, y: number, size: number, color: Color3): Frame
	local f = Kit.frame(parent, x, y, size, size, color)
	Kit.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = f })
	return f
end

local function art(parent: Instance, name: string, size: number, color: Color3, transparency: number): ImageLabel
	return Kit.make("ImageLabel", {
		AnchorPoint = CENTER,
		Position = UDim2.fromOffset(640, 330),
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		Image = Images.get(name),
		ImageColor3 = color,
		ImageTransparency = transparency,
		Parent = parent,
	})
end

------------------------------------------------------------ fundo da carta: raios e confete, mais fortes nas raras

local function rarityStage(parent: Instance, rarity: string): (number) -> ()
	local level = Roster.rarityIndex(rarity)
	local color = Theme.rarity[rarity]
	local mythic = rarity == "Mitico"
	local name = if mythic then "ui_rays_mythic" else "ui_rays"
	local tint = if mythic then Theme.white else color
	local rays, back
	if level >= 1 then
		rays = art(parent, name, 1700 * Stage.spread(), tint, 1 - ({ 0.22, 0.4, 0.55, 0.7 })[level])
	end
	if level >= 3 then
		back = art(parent, name, 1700 * Stage.spread(), tint, 0.75)
	end
	local spin = 360 / ({ 40, 40, 28, 20, 14 })[level + 1]
	local bits = {}
	local mx, my = Stage.fillX, Stage.fillY
	local fall = 780 + 2 * my
	for i = 1, ({ 0, 10, 22, 40, 64 })[level + 1] do
		local s = 4 + math.random(0, 2) * 3
		local c = if mythic then Color3.fromHSV(math.random(0, 11) / 12, 0.6, 1) elseif rarity == "Lendario" and i % 3 == 0 then hex("fff3b0") else color
		bits[i] = { f = Kit.frame(parent, 0, 0, s, s, c), x = math.random() * (1280 + 2 * mx) - mx, v = fall / (2.2 + math.random() * 2.6), y = math.random() * fall }
	end
	local waves = {}
	for i = 1, math.max(0, math.min(2, level - 1)) do
		local ring = disc(parent, 640, 330, 200, Theme.white)
		ring.AnchorPoint = CENTER
		ring.BackgroundTransparency = 1
		local stroke = Kit.make("UIStroke", { Color = if i == 1 then color else Theme.white, Thickness = 14, Parent = ring })
		waves[i] = { ring = ring, stroke = stroke, delay = (i - 1) * 0.18 }
	end
	return function(time: number)
		if rays then
			rays.Rotation = time * spin % 360
		end
		if back then
			back.Rotation = -time * 12 % 360
		end
		for _, b in ipairs(bits) do
			b.f.Position = UDim2.fromOffset(b.x, (b.y + time * b.v) % fall - 20 - my)
			b.f.Rotation = time * b.v * 0.4 % 360
		end
		for _, w in ipairs(waves) do
			local k = math.clamp((time - w.delay) / 0.7, 0, 1)
			w.ring.Visible = k > 0 and k < 1
			w.ring.Size = UDim2.fromOffset(200 * (0.4 + 6.6 * k), 200 * (0.4 + 6.6 * k))
			w.stroke.Transparency = k
		end
	end
end

------------------------------------------------------------ caixa de pizza

local function pizzaBox(parent: Instance, rarity: string): (string, number) -> ()
	local rare = Roster.rarityIndex(rarity) >= 3
	local glow = art(parent, "ui_glow", 560, Theme.rarity[rarity], 1)
	if rarity == "Mitico" then
		Kit.rainbow(glow)
		glow.ImageColor3 = Theme.white
		glow.BackgroundTransparency = 1
	end
	local holder = Kit.frame(parent, 640, 360, 300, 260)
	holder.AnchorPoint = CENTER
	local box = Kit.frame(holder, 150, 160, 240, 160)
	box.AnchorPoint = CENTER
	local _, base = Kit.box(box, 0, 40, 240, 120, 4, hex("b87d40"))
	Kit.make("UIGradient", { Rotation = 90, Color = ColorSequence.new(hex("ffffff"), hex("d8c0a0")), Parent = base })
	Kit.frame(base, 0, 104, 232, 8, hex("7f4f24"))
	local lid = Kit.frame(box, -6, 0, 252, 70, Theme.ink)
	lid.ZIndex = 2
	local lidIn = Kit.frame(lid, 4, 4, 244, 62, hex("ddaa68"))
	Kit.frame(lidIn, 0, 0, 244, 5, hex("fff0c8"), 0.5)
	Kit.frame(lidIn, 0, 56, 244, 6, hex("b07a3e"))
	local logo = disc(lid, 84, 1, 84, Theme.ink)
	disc(logo, 4, 4, 76, Theme.tomato)
	Kit.icon(logo, "pizza", 10, 10, 64)
	local flash = Stage.fill(Kit.make("Frame", { BackgroundColor3 = Theme.white, BackgroundTransparency = 1, ZIndex = 9, Parent = parent }))

	return function(phase: string, k: number) -- k = segundos na fase
		local y, sx, rot = 0, 0, 0
		if phase == "drop" then
			local p = math.min(1, k / DROP)
			y = if p < 0.7 then -560 * (1 - (p / 0.7) ^ 2) elseif p < 0.85 then -24 * (p - 0.7) / 0.15 else -24 * (1 - p) / 0.15
		elseif phase == "shake" then
			local side = if k % (if rare then 0.12 else 0.18) < (if rare then 0.06 else 0.09) then -1 else 1
			sx, rot = side * (if rare then 9 else 4), side * (if rare then 3 else 1)
			local g = 0.5 - 0.5 * math.cos(k / 0.9 * math.pi * 2)
			glow.ImageTransparency = 1 - (0.25 + 0.6 * g)
			glow.Size = UDim2.fromOffset(560 * (0.9 + 0.2 * g), 560 * (0.9 + 0.2 * g))
		else
			local p = math.min(1, k / OPEN)
			glow.ImageTransparency = 0
			glow.Size = UDim2.fromOffset(900, 900)
			lid.Position = UDim2.fromOffset(-6, -140 * p)
			lid.Rotation = -28 * p
			flash.BackgroundTransparency = 0.05 + 0.95 * p
		end
		holder.Position = UDim2.fromOffset(640, 360 + y)
		box.Position = UDim2.fromOffset(150 + sx, 160)
		box.Rotation = rot
	end
end

------------------------------------------------------------ carta grande

local PAD = { 7, 7, 9, 11, 12 }
local ART_BACK = {
	Epico = { "a86bd4", "4a1a6e" },
	Lendario = { "8a3a0c", "ffe08a" },
	Mitico = { "0e0620", "7a3fc0" },
}

local function bigCard(parent: Instance, r: any): (number) -> ()
	local level = Roster.rarityIndex(r.rarity)
	local color = Theme.rarity[r.rarity]
	local hero = heroOf(r)
	local variant = if hero then Variant.special(r.variant) else nil
	local pad = PAD[level + 1]
	local W = 400
	local iw = W - pad * 2 - 6

	-- textos primeiro, para saber a altura da carta
	local special = if hero then Skills[hero.id] and Skills[hero.id].special else nil
	local title = if hero then hero.name else Reveal.fallbackLabel(r.fallback)
	local head = if special then `{t("summon.special")}: {special.name}` else ""
	local desc = if special then special.desc elseif hero then "" else t("summon.fallbackHint", { rarity = t(`rarity.{r.rarity}`) })
	local tw = iw - 48
	local headH = if head == "" then 0 else Kit.lines(head, 13, tw) * 15
	local descH = Kit.lines(desc, 12, tw) * 14
	local infoH = 10 + 26 + 16 + headH + descH + 18 + (if hero then 36 else 0) + 10
	local H = pad * 2 + 6 + 45 + 293 + infoH

	local root = Kit.frame(parent, 640, 328, W, H)
	root.AnchorPoint = CENTER
	local scale = Kit.make("UIScale", { Parent = root })
	if level >= 2 then
		local glow = Kit.make("ImageLabel", {
			AnchorPoint = CENTER,
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1.9, 1.6),
			BackgroundTransparency = 1,
			Image = Images.get("ui_glow"),
			ImageColor3 = if level == 2 then color elseif level == 3 then hex("ffc629") else hex("ff6bd6"),
			ImageTransparency = 0.25,
			Parent = root,
		})
		glow.ZIndex = 0
	end
	Kit.frame(root, 0, 6, W, H, Theme.ink, 0.4)
	local frame = Kit.frame(root, 0, 0, W, H, color)
	local shine: UIGradient? = nil
	if r.rarity == "Mitico" then
		shine = Kit.rainbow(frame)
	elseif r.rarity == "Lendario" then
		frame.BackgroundColor3 = Theme.white
		shine = Variant.gradient(frame, { "b8740f", "ffd84a", "fff7cf", "ffd84a", "b8740f" }, 25)
	elseif r.rarity == "Epico" then
		frame.BackgroundColor3 = Theme.white
		Variant.gradient(frame, { "a24fd6", "7d3c98", "a24fd6", "7d3c98", "a24fd6" }, 45)
	end
	local _, inner = Kit.box(root, pad, pad, W - pad * 2, H - pad * 2, 3, Theme.cream)

	-- faixa da raridade
	local banner = Kit.frame(inner, 0, 0, iw, 42, if r.rarity == "Mitico" then hex("1d1030") else color)
	local name = string.upper(t(`rarity.{r.rarity}`))
	local nw, sw = Kit.textWidth(name, 22), (level + 1) * 21
	Kit.text(banner, name, 0, 0, iw, 41, { size = 22, color = Theme.white, outline = 2 })
	Kit.stars(banner, iw / 2 - nw / 2 - 10 - sw, 11, r.rarity, 20)
	Kit.stars(banner, iw / 2 + nw / 2 + 10, 11, r.rarity, 20)
	Kit.frame(inner, 0, 42, iw, 3, Theme.ink)

	-- desenho
	local area = Kit.frame(inner, 0, 45, iw, 290, Theme.white)
	area.ClipsDescendants = true
	local colors = Variant.artColors(variant) or ART_BACK[r.rarity]
	if colors then
		Variant.gradient(area, colors, 90)
	else
		Kit.make("UIGradient", { Rotation = 90, Color = ColorSequence.new(color:Lerp(Theme.white, 0.5), color:Lerp(Theme.cream, 0.75)), Parent = area })
	end
	local halo = Kit.make("ImageLabel", {
		AnchorPoint = CENTER,
		Position = UDim2.fromScale(0.5, 0.62),
		Size = UDim2.fromOffset(460, 400),
		BackgroundTransparency = 1,
		Image = Images.get("ui_glow"),
		ImageColor3 = if level < 2 then Theme.white else color:Lerp(Theme.white, 0.45),
		ImageTransparency = if level < 2 then 0.35 else 0.5,
		Parent = area,
	})
	halo.ZIndex = 0
	local sprite = function(_: number) end
	if hero then
		sprite = Sprite.view(area, hero.id, iw, 290, { anim = "summon", next = "idle", variant = variant, pad = 14 })
	else
		local fid = next(r.fallback.items or {})
		Kit.icon(area, if fid then Kit.itemIconOf(fid) else "brainCoin", iw / 2 - 60, 85, 120)
	end
	local sweep: Frame? = nil
	if level >= 3 then
		sweep = Kit.frame(area, -100, -80, 46, 460, Theme.white, 0.55)
		sweep.Rotation = 25
		sweep.ZIndex = 4
	end
	if r.featured then
		local text = t("summon.featuredTag")
		local tag, tagIn = Kit.box(inner, 8, 52, Kit.textWidth(text, 11) + 12, 20, 2, Theme.gold)
		tag.ZIndex = 7
		Kit.text(tagIn, text, 0, 0, Kit.textWidth(text, 11) + 8, 16, { size = 11 })
	end
	local fresh: TextLabel? = nil
	if variant then
		local _, vw = Variant.tag(inner, variant, 8, 306, 13)
		if r.newVariant then
			fresh = Kit.text(inner, t("variant.new"), 16 + vw, 304, 190, 22, { size = 15, color = Theme.gold, outline = 1.5, align = LEFT })
			fresh.ZIndex = 7
		end
	end
	Kit.frame(inner, 0, 335, iw, 3, Theme.ink)

	-- textos
	local y = 348
	Kit.text(inner, title, 14, y, iw - 28, 26, { size = Kit.fit(title, 22, iw - 28), align = LEFT, bold = true })
	y += 26
	Kit.text(inner, if hero then t(`class.{hero.class}`) else t("summon.fallbackTitle"), 14, y, iw - 28, 14, { size = 11, color = Theme.inkSoft, align = LEFT })
	y += 18
	local _, skill = Kit.box(inner, 14, y, iw - 28, headH + descH + 14, 2, Theme.creamDark)
	if headH > 0 then
		Kit.text(skill, head, 8, 5, tw, headH, { size = 13, align = LEFT, wrap = true, bold = true })
	end
	Kit.text(skill, desc, 8, 5 + headH, tw, descH, { size = 12, align = LEFT, wrap = true })
	y += headH + descH + 20
	local status: Frame? = nil
	if hero then
		local text = if r.isNew then t("summon.new") elseif r.seal then t("summon.dupSeal", { n = r.seal }) else t("summon.dupCoins", { n = r.coins })
		local size = Kit.fit(text, 16, iw - 52)
		local w = Kit.textWidth(text, size) + 20
		local st, stIn = Kit.box(inner, 14, y, w, 30, 3, if r.isNew then Theme.basil else Theme.aqua)
		Kit.text(stIn, text, 0, 0, w - 6, 24, { size = size, color = Theme.white, outline = 1.5 })
		status = if r.isNew then st else nil
	end

	local from = ({ 0.6, 0.6, 0.6, 0.6, 0.3 })[level + 1]
	local dur = ({ 0.35, 0.35, 0.55, 0.75, 0.9 })[level + 1]
	return function(time: number)
		local p = math.min(1, time / dur)
		local s, dx = 1, 0
		if level >= 4 then -- Mítico: cresce além do tamanho e cai com tudo
			s = if p < 0.35 then from + (1.45 - from) * (p / 0.35) elseif p < 0.58 then 1.45 - 0.1 * (p - 0.35) / 0.23 elseif p < 0.72 then 1.35 - 0.41 * (p - 0.58) / 0.14 else 0.94 + 0.06 * (p - 0.72) / 0.28
			dx = if p > 0.7 and p < 1 then (if p * 30 % 2 < 1 then -9 else 9) * (1 - p) / 0.3 else 0
		elseif p < 1 then
			local peak = if level >= 2 then 1.08 else 1
			s = if p < 0.7 then from + (peak - from) * (p / 0.7) else peak + (1 - peak) * (p - 0.7) / 0.3
		end
		scale.Scale = s
		root.Position = UDim2.fromOffset(640 + dx, 328)
		if shine then
			shine.Offset = Vector2.new((time / 1.6) % 1 * 1.6 - 0.8, 0)
		end
		if sweep then
			sweep.Position = UDim2.fromOffset(-100 + (time % 2.6) / 1.3 * (iw + 200), -80)
		end
		if fresh then
			fresh.TextTransparency = if time % 1 < 0.75 then 0 else 0.5
		end
		if status then
			status.Visible = time % 0.8 < 0.62
		end
		sprite(time)
	end
end

------------------------------------------------------------ carta pequena do resumo (reaproveitada quando a lista muda)

local function miniCard(parent: Instance, w: number, artH: number, dense: boolean): any
	local h = 6 + artH + (if dense then 29 else 28 + 14)
	local root = Kit.frame(parent, 0, 0, w, h, Theme.white)
	local rainbow = Kit.rainbow(root)
	local iw = w - 6
	local _, pic = Kit.box(root, 3, 3, iw, artH, 2, Theme.cream)
	pic.ClipsDescendants = true
	local fill = Kit.make("UIGradient", { Rotation = 90, Parent = pic })
	local img = Kit.make("ImageLabel", { BackgroundTransparency = 1, Parent = pic })
	local tint: UIGradient? = nil
	local item = Kit.icon(pic, "scroll", (iw - 4 - 36) / 2, (artH - 4 - 36) / 2, 36)
	local _, nameBox = Kit.box(root, 3, 3 + artH - 2, iw, 30, 2, Theme.cream)
	local name = Kit.text(nameBox, "", 1, 0, iw - 6, 26, { size = 9, wrap = true })
	local tagBox, tagIn = Kit.box(root, 0, -6, 30, 17, 2, Theme.aqua)
	tagBox.ZIndex = 7
	local tag = Kit.text(tagIn, "", 0, 0, 26, 13, { size = 9, color = Theme.white })
	local coin = Kit.icon(tagIn, "brainCoin", 0, 1, 11)
	local extra: { Instance } = {}

	return {
		root = root,
		set = function(r: any)
			for _, e in ipairs(extra) do
				e:Destroy()
			end
			extra = {}
			if tint then
				tint:Destroy()
				tint = nil
			end
			local hero = heroOf(r)
			local color = Theme.rarity[r.rarity]
			rainbow.Enabled = r.rarity == "Mitico"
			root.BackgroundColor3 = if r.rarity == "Mitico" then Theme.white else color
			local variant = if hero then Variant.special(r.variant) else nil
			local back = Variant.artColors(variant) or ART_BACK[r.rarity]
			fill.Color = if back
				then ColorSequence.new(hex(back[1]):Lerp(Theme.white, 0.35), hex(back[2]):Lerp(Theme.white, 0.35))
				else ColorSequence.new(Theme.cream)
			item.Visible = hero == nil
			img.Visible = hero ~= nil
			if hero then
				-- retrato cobrindo a área, mostrando mais a parte de cima
				local sw, sh = Sprite.still(img, hero.id, variant)
				sw, sh = sw or 1, sh or 1
				local aw, ah = iw - 4, artH - 4
				local k = if dense then math.max(aw / sw, ah / sh) else math.min(aw / sw, ah / sh)
				local pw, ph = sw * k, sh * k
				img.Size = UDim2.fromOffset(pw, ph)
				img.Position = UDim2.fromOffset((aw - pw) / 2, if dense then (ah - ph) * 0.2 else ah - ph)
				tint = Variant.tint(img, variant)
				name.Text = hero.name
				if variant then
					table.insert(extra, (Variant.tag(root, variant, 4, 4, 7)))
				end
			else
				local id = next(r.fallback.items or {})
				item.ImageRectOffset = Kit.iconOffset(if id then Kit.itemIconOf(id) else "brainCoin")
				name.Text = if id then t(`itemShort.{id}`) else `+{r.fallback.coins or 0}`
			end
			if not dense then
				local row = Kit.frame(root, (w - (Roster.rarityStars(r.rarity)) * 10) / 2, h - 13, 60, 10)
				Kit.stars(row, 0, 0, r.rarity, 9)
				table.insert(extra, row)
			end
			tagBox.Visible = hero ~= nil
			if hero then
				local coins = not r.isNew and not r.seal
				tag.Text = if r.isNew then t("summon.new") elseif r.seal then t("summon.sealShort") else `+{r.coins}`
				local tw = Kit.textWidth(tag.Text, 9) + 6
				local bw = tw + (if coins then 13 else 0) + 4
				tagBox.Size = UDim2.fromOffset(bw, 17)
				tagBox.Position = UDim2.fromOffset(w - bw + 6, -6)
				tagIn.Size = UDim2.fromOffset(bw - 4, 13)
				tagIn.BackgroundColor3 = if r.isNew then Theme.basil else Theme.aqua
				tag.Size = UDim2.fromOffset(tw, 13)
				coin.Visible = coins
				coin.Position = UDim2.fromOffset(tw - 1, 1)
			end
		end,
	}
end

------------------------------------------------------------ janela

-- o = { results, auto?, onAgain?, onStop?, onClose, closeLabel? }
function Reveal.new(root: GuiObject, o: any): any
	local self: any = setmetatable({}, Reveal)
	self.o = o
	self.best = Gacha.bestRarity(o.results)
	-- no ×50, só os bons ganham carta própria, para não cansar
	self.singles = if #o.results <= 10
		then o.results
		else Util.filter(o.results, function(r)
			return Roster.rarityIndex(r.rarity) >= 2 or r.isNew or Variant.special(r.variant) ~= nil
		end)
	local veil, back = Kit.veil(root, 700, hex("120804"), 0.08)
	self.veil = veil
	self.back = back
	self.top = Stage.edge(veil, 1, -1) -- canto do "Pular"
	self.top.ZIndex = 20
	back.Activated:Connect(function()
		self:advance()
	end)
	self.consoleHandle = Console.layer(veil, {
		onConfirm = function()
			self:advance()
		end,
		onBack = function()
			if self.phase ~= "done" and self.phase ~= "summary" then
				self:setPhase(if #self.o.results == 1 then "done" else "summary")
			elseif self.o.auto and self.o.running and self.o.onStop then
				self.o.onStop()
			else
				self.o.onClose()
			end
		end,
	})
	self.keyConn = UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.Return then
			self:advance()
		end
	end)
	self.glow = art(self.veil, "ui_glow", 1150, Theme.rarity[self.best], 0.55)
	self.cards = {}
	self.clock = 0
	self.index = 1
	self:setPhase(if o.auto then "summary" else "drop")
	return self
end

function Reveal:setPhase(phase: string)
	if self.layer then
		self.layer:Destroy()
	end
	self.phase = phase
	self.start = self.clock
	self.ticks = {}
	self.layer = Kit.frame(self.veil, 0, 0, 1280, 720)
	local layer = self.layer
	local single = #self.o.results == 1
	local shown = if phase == "card" then self.singles[self.index] elseif phase == "done" then self.o.results[1] else nil
	self.glow.ImageColor3 = Theme.rarity[if shown then shown.rarity else self.best]

	if phase ~= "done" and phase ~= "summary" then
		for i = self.index, math.min(#self.singles, self.index + 1) do -- adianta as folhas das próximas cartas
			local r = self.singles[i]
			if r.heroId then
				Images.loadHero(r.heroId, Variant.special(r.variant) ~= nil)
			end
		end
		if not self.skip then
			self.skip = Kit.button(self.top, `{t("summon.skip")} >`, 1152, 16, 110, 36, "neutral", function()
				self:setPhase(if single then "done" else "summary")
			end)
		end
	elseif self.skip then
		self.skip:Destroy()
		self.skip = nil
	end

	if phase == "drop" then
		Sfx.play("summonDrop")
	elseif phase == "open" then
		Sfx.open(self.best)
	elseif phase == "summary" then
		Sfx.play("claim")
	elseif shown then
		Sfx.play("star")
		if shown.heroId and Variant.special(shown.variant) then
			local layerNow = layer
			task.delay(0.35, function()
				if self.layer == layerNow and layerNow.Parent then
					Sfx.play("star")
				end
			end)
		end
	end
	if self.consoleHandle then
		if phase == "done" or phase == "summary" then
			self.consoleHandle.setConfirm(nil)
		else
			self.consoleHandle.setDefault(nil)
			self.consoleHandle.setConfirm(function()
				self:advance()
			end)
		end
	end
	if self.back then
		self.back.Selectable = false
	end
	if phase == "drop" or phase == "shake" or phase == "open" then
		local box = pizzaBox(layer, self.best)
		table.insert(self.ticks, function(k)
			box(phase, k)
		end)
		if phase == "shake" then
			local nextShake = 0
			table.insert(self.ticks, function(k)
				if k >= nextShake then
					nextShake += 0.8
					Sfx.play("summonShake")
				end
			end)
			local openText = if Console.isGamepad()
				then t("summon.gamepadOpen", { btn = Console.buttonName(Enum.KeyCode.ButtonA) })
				else t("summon.tapOpen")
			self:hint(openText)
		end
	elseif shown then
		table.insert(self.ticks, rarityStage(layer, shown.rarity))
		table.insert(self.ticks, bigCard(layer, shown))
		if phase == "card" then
			local tapText = if Console.isGamepad()
				then t("summon.gamepadTap", { btn = Console.buttonName(Enum.KeyCode.ButtonA) })
				else t("summon.tap")
			self:hint(`{tapText}{if #self.singles > 1 then `  {self.index}/{#self.singles}` else ""}`)
		end
	end
	if phase == "summary" then
		self:buildSummary()
	end
	self:buildActions()
end

function Reveal:hint(text: string)
	local label = Kit.text(self.layer, text, 0, 656, 1280, 28, { size = 20, color = Theme.white, outline = 2 })
	label.ZIndex = 8
	table.insert(self.ticks, function(k)
		label.TextTransparency = if k % 1 < 0.5 then 0 else 0.6
	end)
end

function Reveal:buildActions()
	if self.actions then
		self.actions:Destroy()
		self.actions = nil
	end
	if self.phase ~= "summary" and self.phase ~= "done" then
		return
	end
	local o = self.o
	local bar = Kit.frame(self.veil, 440, 644, 400, 50)
	bar.ZIndex = 20
	self.actions = bar
	local primaryBtn: GuiObject
	if o.auto and o.running then
		primaryBtn = Kit.button(bar, t("summon.stop"), 120, 0, 160, 46, "danger", o.onStop)
	elseif o.onAgain then
		primaryBtn = Kit.button(bar, t("summon.again"), 40, 0, 150, 46, "primary", o.onAgain)
		Kit.button(bar, t("summon.close"), 210, 0, 150, 46, "neutral", o.onClose)
	else
		primaryBtn = Kit.button(bar, o.closeLabel or t("summon.close"), if o.closeLabel then 80 else 120, 0, if o.closeLabel then 240 else 160, 46, if o.closeLabel then "primary" else "neutral", o.onClose)
	end
	if self.consoleHandle then
		self.consoleHandle.setDefault(primaryBtn)
	end
	Console.ensureFocus()
end

function Reveal:buildSummary()
	local o = self.o
	local dense = o.auto or #o.results > 10
	self.dense = dense
	self.cards = {}
	self.title = Kit.text(self.layer, "", 0, if dense then 34 else 150, 1280, 36, { size = 26, color = Theme.white, outline = 2 })
	if dense then
		self.grid, self.setHeight = Kit.scroll(self.layer, 94, 82, 1100, 548)
	else
		local cols = math.min(5, #o.results)
		self.grid = Kit.frame(self.layer, 640 - (cols * 122 - 10) / 2, 212, 600, 310)
	end
	self:fillSummary()
end

function Reveal:fillSummary()
	local o = self.o
	local dense = self.dense
	local list = o.results
	if dense then
		list = Util.stableSort(list, function(a, b) -- muitos resultados: os melhores primeiro
			return Roster.rarityIndex(b.rarity) - Roster.rarityIndex(a.rarity)
		end)
	end
	local n = math.min(#list, MAX_CARDS)
	local cw, ch = if dense then 108 else 122, if dense then 104 else 154
	local cols = if dense then 10 else 5
	for i = 1, n do
		local card = self.cards[i]
		if not card then
			card = miniCard(self.grid, if dense then 100 else 112, if dense then 58 else 76, dense)
			card.root.Position = UDim2.fromOffset((i - 1) % cols * cw + (if dense then 6 else 0), (i - 1) // cols * ch + 10)
			self.cards[i] = card
		end
		if card.result ~= list[i] then
			card.result = list[i]
			card.set(list[i])
		end
	end
	if self.setHeight and dense then
		self.setHeight(math.ceil(n / cols) * ch + 12)
	end
	local title = if o.auto and o.running then t("summon.autoRunning", { n = o.rounds or 0 }) else t("summon.summary")
	self.title.Text = if #list > n then `{title} (+{#list - n})` else title
end

-- Automática: chegou mais uma rodada, ou parou
function Reveal:update()
	self:fillSummary()
	self:buildActions()
end

function Reveal:advance()
	if self.phase == "shake" then
		self:setPhase("open")
	elseif self.phase == "card" then
		if self.index < #self.singles then
			self.index += 1
			self:setPhase("card")
		else
			self:setPhase("summary")
		end
	end
end

function Reveal:tick(dt: number)
	self.clock += dt
	local k = self.clock - self.start
	if self.phase == "drop" and k >= DROP then
		self:setPhase("shake")
	elseif self.phase == "shake" and k >= SHAKE then
		self:setPhase("open")
	elseif self.phase == "open" and k >= OPEN then
		-- espera a folha do primeiro herói (no máximo 5 s) para a carta não nascer vazia
		local first = self.singles[1]
		local ready = not first or not first.heroId or Images.heroReady(first.heroId, Variant.special(first.variant) ~= nil)
		if ready or k > 5 then
			self:setPhase(if #self.o.results == 1 then "done" elseif first then "card" else "summary")
		end
	end
	k = self.clock - self.start
	for _, f in ipairs(self.ticks) do
		f(k)
	end
end

function Reveal:destroy()
	if self.keyConn then
		self.keyConn:Disconnect()
	end
	if self.consoleHandle then
		self.consoleHandle.pop()
	end
	self.veil:Destroy()
end

return Reveal
