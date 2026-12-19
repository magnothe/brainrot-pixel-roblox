--!nonstrict
-- Peças no estilo do pacote "Steal with Spider Arms · Refined" e da tela "Daily Rewards" (Intelfy; desenhos próprios
-- deles, inspirados no jogo). Painel grafite com moldura, faixa laranja no topo com ícone saindo da borda, cartas com
-- degradê e borda acetinada, etiqueta escura com texto dourado, fita inclinada e o botão verde-limão grande.
-- Cores de roblox/assets/ui-modern/tokens.json.
local TweenService = game:GetService("TweenService")

local Console = require("./Console")
local Images = require("./Images")
local Kit = require("./Kit")
local Theme = require("./Theme")

local hex = Theme.hex

local Modern = {}

Modern.C = {
	panel = hex("2a2d34"),
	frame = hex("444850"),
	ink = hex("06060d"),
	title = hex("fffdfb"),
	cream = hex("fff7dd"),
	banner = { hex("ffbe52"), hex("fd7c15") },
	button = { hex("e6fb00"), hex("85e300") },
	buttonLip = hex("4f8a00"),
	reward = { hex("fff5c8"), hex("ffe498"), hex("ffa44d") },
	label = { hex("4d4f63"), hex("23243e") },
	close = { hex("ff534d"), hex("d61a3c") },
	closeLip = hex("7d0120"),
	off = { hex("8d909c"), hex("5a5d68") },
	offLip = hex("34363e"),
}

-- Cartas: claro em cima, forte embaixo
Modern.CARDS = {
	today = { hex("ffebb8"), hex("ff9a2e") },
	pink = { hex("ffdaf4"), hex("ee5fc8") },
	blue = { hex("e2f6ff"), hex("2eb1ee") },
	purple = { hex("eadfff"), hex("7c4dff") },
	done = { hex("b9bcc6"), hex("6e717d") },
}

Modern.titleFont = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Heavy, Enum.FontStyle.Normal)
Modern.font = Theme.font -- Fredoka, a mesma do pacote de ícones

local ICONS = { present = 0, basket = 1, book = 2, calendar = 3, legs = 4, flame = 5, glint = 6, stripes = 7 }
local FALLBACK = { present = "chest", basket = "shop", book = "scroll", calendar = "star", legs = "heroes", flame = "star", glint = "star", stripes = "star" }

------------------------------------------------------------ básicos

function Modern.corner(obj: GuiObject, r: number): UICorner
	return Kit.make("UICorner", { CornerRadius = UDim.new(0, r), Parent = obj })
end

function Modern.stroke(obj: GuiObject, color: Color3, thickness: number, transparency: number?): UIStroke
	local s = Kit.make("UIStroke", {
		Color = color,
		Thickness = thickness,
		Transparency = transparency or 0,
		LineJoinMode = Enum.LineJoinMode.Round,
		Parent = obj,
	})
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	return s
end

-- Degradê vertical (de cima para baixo) por cima da cor branca do objeto
function Modern.gradient(obj: GuiObject, colors: { Color3 }, rotation: number?): UIGradient
	obj.BackgroundColor3 = Theme.white
	local keys = {}
	for i, c in ipairs(colors) do
		keys[i] = ColorSequenceKeypoint.new((i - 1) / math.max(1, #colors - 1), c)
	end
	return Kit.make("UIGradient", { Color = ColorSequence.new(keys), Rotation = rotation or 90, Parent = obj })
end

function Modern.box(parent: Instance, x: number, y: number, w: number, h: number, color: Color3, radius: number?): Frame
	local f = Kit.frame(parent, x, y, w, h, color)
	Modern.corner(f, radius or 10)
	return f
end

-- Texto com contorno grosso. o = { size, color, stroke, strokeColor, align, font, gradient, wrap }
function Modern.text(parent: Instance, text: string, x: number, y: number, w: number, h: number, o: any?): TextLabel
	o = o or {}
	local label = Kit.make("TextLabel", {
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h),
		BackgroundTransparency = 1,
		FontFace = o.font or Modern.font,
		Text = text,
		TextSize = o.size or 20,
		TextColor3 = o.color or Modern.C.title,
		TextXAlignment = o.align or Enum.TextXAlignment.Center,
		TextWrapped = o.wrap == true,
		TextScaled = o.fit == true,
		Parent = parent,
	})
	if o.fit then
		Kit.make("UITextSizeConstraint", { MaxTextSize = o.size or 20, MinTextSize = 8, Parent = label })
	end
	if (o.stroke or 2) > 0 then
		Kit.make("UIStroke", {
			Color = o.strokeColor or Modern.C.ink,
			Thickness = o.stroke or 2,
			LineJoinMode = Enum.LineJoinMode.Round,
			Parent = label,
		})
	end
	if o.gradient then
		local keys = {}
		for i, c in ipairs(o.gradient) do
			keys[i] = ColorSequenceKeypoint.new((i - 1) / math.max(1, #o.gradient - 1), c)
		end
		label.TextColor3 = Theme.white
		Kit.make("UIGradient", { Color = ColorSequence.new(keys), Rotation = 90, Parent = label })
	end
	return label
end

-- Ícone do pacote (some no Studio sem imagens: usa um parecido do jogo)
function Modern.icon(parent: Instance, name: string, x: number, y: number, size: number, h: number?): ImageLabel
	if not Images.has("ui_modern") then
		return Kit.icon(parent, FALLBACK[name] or "star", x, y, size)
	end
	local i = ICONS[name]
	return Kit.make("ImageLabel", {
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(size, h or size),
		BackgroundTransparency = 1,
		Image = Images.get("ui_modern"),
		ImageRectOffset = Vector2.new(i % 4 * 256, i // 4 * 256),
		ImageRectSize = Vector2.new(256, 256),
		ScaleType = Enum.ScaleType.Stretch,
		Parent = parent,
	})
end

------------------------------------------------------------ peças

-- Botão em relevo com lábio embaixo. style = "go" (verde-limão), "close" (vermelho) ou "off"
function Modern.button(parent: Instance, text: string, x: number, y: number, w: number, h: number, style: string?, onClick: (() -> ())?): Frame
	local st = style or "go"
	local colors = if st == "close" then Modern.C.close elseif st == "off" then Modern.C.off else Modern.C.button
	local lipColor = if st == "close" then Modern.C.closeLip elseif st == "off" then Modern.C.offLip else Modern.C.buttonLip
	local outer = Modern.box(parent, x, y, w, h, Modern.C.ink, 14)
	local lip = Modern.box(outer, 3, 3, w - 6, h - 6, lipColor, 11)
	local face = Modern.box(lip, 0, 0, w - 6, h - 6 - math.max(5, h // 9), Theme.white, 11)
	Modern.gradient(face, colors)
	local shine = Modern.box(face, 8, 4, w - 22, math.max(6, (h - 16) // 3), Theme.white, 8)
	shine.BackgroundTransparency = 0.6
	local dark = st == "go"
	Modern.text(face, text, 6, 0, w - 18, h - 6 - math.max(5, h // 9), {
		size = math.min(math.floor(h * 0.48), 40),
		color = if dark then Modern.C.ink else Modern.C.title,
		strokeColor = if dark then Theme.white else Modern.C.ink,
		stroke = if dark then 2.5 else 3,
		font = Modern.titleFont,
		fit = true,
	})
	if onClick then
		Kit.click(outer, onClick)
	end
	return outer
end

-- Carta com degradê e borda acetinada. Devolve a carta (para pôr coisas dentro)
function Modern.card(parent: Instance, x: number, y: number, w: number, h: number, look: string): Frame
	local outer = Modern.box(parent, x, y, w, h, Modern.C.ink, 12)
	local face = Modern.box(outer, 3, 3, w - 6, h - 6, Theme.white, 10)
	Modern.gradient(face, Modern.CARDS[look] or Modern.CARDS.blue)
	local satin = Modern.box(face, 4, 4, w - 14, h - 14, Theme.white, 8)
	satin.BackgroundTransparency = 1
	Modern.stroke(satin, Theme.white, 2, 0.35)
	return face
end

-- Etiqueta escura com o texto em dourado (o valor do prêmio)
function Modern.label(parent: Instance, text: string, x: number, y: number, w: number, h: number, size: number?): Frame
	local outer = Modern.box(parent, x, y, w, h, Modern.C.ink, 9)
	local inner = Modern.box(outer, 2, 2, w - 4, h - 4, Theme.white, 7)
	Modern.gradient(inner, Modern.C.label)
	Modern.text(inner, text, 5, 2, w - 14, h - 8, { size = size or 18, gradient = Modern.C.reward, stroke = 2, font = Modern.titleFont, fit = true, wrap = true })
	return outer
end

-- Fita inclinada por cima de uma carta ("JACKPOT!")
function Modern.tag(parent: Instance, text: string, x: number, y: number, w: number, h: number, colors: { Color3 }, rotation: number?): Frame
	local outer = Modern.box(parent, x, y, w, h, Modern.C.ink, 6)
	outer.Rotation = rotation or 0
	outer.ZIndex = 20
	local face = Modern.box(outer, 2, 2, w - 4, h - 4, Theme.white, 5)
	face.ZIndex = 20
	Modern.gradient(face, colors)
	local label = Modern.text(face, text, 2, 0, w - 8, h - 4, { size = math.floor(h * 0.6), color = Modern.C.ink, strokeColor = Theme.white, stroke = 1.5, font = Modern.titleFont, fit = true })
	label.ZIndex = 21
	return outer
end

-- Faixa da sequência: chama, texto e as bolinhas dos dias
function Modern.streak(parent: Instance, x: number, y: number, w: number, h: number, text: string, filled: number, total: number): Frame
	local outer = Modern.box(parent, x, y, w, h, Modern.C.ink, 12)
	local inner = Modern.box(outer, 3, 3, w - 6, h - 6, Theme.white, 10)
	Modern.gradient(inner, { hex("3a3d4a"), hex("23243e") })
	Modern.icon(inner, "flame", 6, (h - 6) / 2 - 26, 52)
	local dot = math.min(30, h - 22)
	local dotsW = total * (dot + 6)
	Modern.text(inner, text, 64, 0, w - 6 - 64 - dotsW - 16, h - 6, { size = 20, gradient = Modern.C.reward, stroke = 2, font = Modern.titleFont, align = Enum.TextXAlignment.Left, fit = true })
	for i = 1, total do
		local d = Modern.box(inner, w - 6 - dotsW - 8 + (i - 1) * (dot + 6), (h - 6 - dot) / 2, dot, dot, if i <= filled then hex("ffe08a") else hex("4b4e5c"), dot)
		Modern.stroke(d, Modern.C.ink, 2)
	end
	return outer
end

------------------------------------------------------------ janela

local POP = TweenInfo.new(0.26, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

-- Janela: moldura grafite, faixa laranja com o título e o ícone saindo da borda, X vermelho.
-- Devolve o corpo (w × h, sobre o painel escuro) e a função de fechar.
function Modern.window(root: Instance, title: string, icon: string?, w: number, h: number, onClose: (() -> ())?, fixed: boolean?): (Frame, () -> ())
	local veil, shade = Kit.veil(root, 500, hex("0b0c12"), 1)
	TweenService:Create(shade, TweenInfo.new(0.16), { BackgroundTransparency = 0.35 }):Play()
	local HEAD = 86
	local fw, fh = w + 40, h + HEAD + 44
	local x, y = (1280 - fw) // 2, (720 - fh) // 2 + 8
	local stage = Kit.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(1280, 720),
		BackgroundTransparency = 1,
		Parent = veil,
	})
	local zoom = Kit.make("UIScale", { Scale = 0.86, Parent = stage })
	TweenService:Create(zoom, POP, { Scale = 1 }):Play()

	local housing = Modern.box(stage, x, y, fw, fh, Modern.C.ink, 20)
	local frame = Modern.box(housing, 4, 4, fw - 8, fh - 8, Modern.C.frame, 17)
	local inset = Modern.box(frame, 10, HEAD + 10, fw - 28, fh - HEAD - 28, Modern.C.panel, 12)
	Modern.stroke(inset, Modern.C.ink, 2, 0.4)

	-- faixa laranja
	local bandOuter = Modern.box(frame, 6, 6, fw - 20, HEAD, Modern.C.ink, 14)
	local band = Modern.box(bandOuter, 3, 3, fw - 26, HEAD - 6, Theme.white, 12)
	band.ClipsDescendants = true
	Modern.gradient(band, Modern.C.banner)
	local sun = Modern.box(band, 6, 4, fw - 38, (HEAD - 6) // 3, Theme.white, 10)
	sun.BackgroundTransparency = 0.72
	local stripes = Modern.icon(band, "stripes", fw - 300, -6, 170, HEAD + 6)
	stripes.ImageTransparency = 0.7
	local textX = 24
	if icon then
		local art = Modern.icon(stage, icon, x - 14, y - 26, 118)
		art.ZIndex = 30
		art.Rotation = -8
		textX = 108
	end
	Modern.text(band, title, textX, 0, fw - 26 - textX - 110, HEAD - 6, {
		size = 46,
		stroke = 5,
		font = Modern.titleFont,
		align = Enum.TextXAlignment.Left,
		fit = true,
	})

	local body = Kit.frame(inset, 16, 16, w, h)
	local handle: any
	local function close()
		if handle then
			handle.pop()
		end
		veil:Destroy()
		if onClose then
			onClose()
		end
	end
	handle = Console.layer(veil, if not fixed then { onBack = close } else nil)
	if not fixed then
		Modern.button(stage, "X", x + fw - 96, y + 8, 82, 76, "close", close)
	end
	return body, close
end

return Modern
