--!strict
-- Peças de interface da web (painel, botão, texto com contorno, ícone, janela, avisos) em medidas do palco.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Icons = require(Shared.Data.Icons)
local ItemsData = require(Shared.Data.Items)
local Text = require(Shared.Text)
local Console = require("./Console")
local Images = require("./Images")
local Sfx = require("./Sfx")
local Stage = require("./Stage")
local Theme = require("./Theme")

local Kit = {}
local hex = Theme.hex

type Props = { [string]: any }

-- Cria um objeto com as propriedades dadas. Parent por último, como manda o bom uso.
function Kit.make(class: string, props: Props): any
	local o: any = Instance.new(class :: any)
	if o:IsA("GuiObject") then
		o.BorderSizePixel = 0
	end
	local parent = props.Parent
	for k, v in pairs(props) do
		if k ~= "Parent" then
			o[k] = v
		end
	end
	o.Parent = parent
	return o
end

function Kit.frame(parent: Instance?, x: number, y: number, w: number, h: number, color: Color3?, transparency: number?): Frame
	return Kit.make("Frame", {
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = color or Theme.white,
		BackgroundTransparency = if color then transparency or 0 else 1,
		Parent = parent,
	})
end

local NOTCH = 3 -- canto de pixel: um quadradinho a menos em cada ponta

-- Caixa com borda escura de b pixels. Devolve a caixa e o miolo.
function Kit.box(parent: Instance?, x: number, y: number, w: number, h: number, b: number, color: Color3, transparency: number?): (Frame, Frame)
	local outer = Kit.frame(parent, x, y, w, h, Theme.ink)
	if b >= NOTCH and w >= 26 and h >= 26 then
		outer.BackgroundTransparency = 1
		for i = 0, 1 do
			Kit.make("Frame", {
				Name = "Borda",
				Position = UDim2.fromOffset(NOTCH * i, NOTCH * (1 - i)),
				Size = UDim2.new(1, -2 * NOTCH * i, 1, -2 * NOTCH * (1 - i)),
				BackgroundColor3 = Theme.ink,
				Parent = outer,
			})
		end
	end
	local inner = Kit.frame(outer, b, b, w - b * 2, h - b * 2, color, transparency)
	return outer, inner
end

-- Troca a cor da borda de uma caixa do Kit.box
function Kit.recolor(outer: GuiObject, color: Color3)
	outer.BackgroundColor3 = color
	for _, c in ipairs(outer:GetChildren()) do
		if c.Name == "Borda" then
			(c :: Frame).BackgroundColor3 = color
		end
	end
end

-- Degradê de cima para baixo
function Kit.shade(frame: GuiObject, top: Color3, bottom: Color3): UIGradient
	frame.BackgroundColor3 = Theme.white
	return Kit.make("UIGradient", { Rotation = 90, Color = ColorSequence.new(top, bottom), Parent = frame })
end

local GLOSS = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.42, 1),
	NumberSequenceKeypoint.new(0.421, 0.82),
	NumberSequenceKeypoint.new(0.58, 0.82),
	NumberSequenceKeypoint.new(0.581, 1),
	NumberSequenceKeypoint.new(0.63, 1),
	NumberSequenceKeypoint.new(0.631, 0.82),
	NumberSequenceKeypoint.new(0.68, 0.82),
	NumberSequenceKeypoint.new(0.681, 1),
	NumberSequenceKeypoint.new(1, 1),
})

-- Peça em relevo: borda de pixel, cor viva em degradê, brilho atravessado e base escura que "afunda" no toque.
-- Devolve a peça, a face (sem a base) e a função que troca a cor.
function Kit.slab(parent: Instance?, x: number, y: number, w: number, h: number, style: string): (Frame, Frame, (string) -> ())
	local outer, base = Kit.box(parent, x, y, w, h, 3, Theme.ink)
	local iw, ih = w - 6, h - 6
	local lip = math.clamp(math.floor(h * 0.13), 4, 10)
	local face = Kit.frame(base, 0, 0, iw, ih - lip, Theme.white)
	local colors = Kit.make("UIGradient", { Rotation = 90, Parent = face })
	if w >= 60 and h >= 34 then
		local gloss = Kit.frame(face, 0, 0, iw, ih - lip, Theme.white, 0)
		Kit.make("UIGradient", { Rotation = 18, Transparency = GLOSS, Parent = gloss })
	end
	Kit.frame(face, 0, 0, iw, 3, Theme.white, 0.45)
	Kit.frame(face, 0, 3, 3, ih - lip - 3, Theme.white, 0.78)
	Kit.frame(face, iw - 3, 3, 3, ih - lip - 3, Theme.ink, 0.82)
	local function paint(name: string)
		local c = Theme.slab[name]
		colors.Color = ColorSequence.new(c[1], c[2])
		base.BackgroundColor3 = c[3]
	end
	paint(style)
	return outer, face, paint
end

-- Faixa de título com as pontas dobradas para trás
function Kit.ribbon(parent: Instance?, title: string, x: number, y: number, w: number, h: number, size: number, style: string?): TextLabel
	local c = Theme.slab[style or "danger"]
	local holder = Kit.frame(parent, x, y, w, h)
	for i = 0, 1 do
		local _, fold = Kit.box(holder, if i == 0 then 0 else w - 34, 9, 34, h - 9, 3, c[3])
		Kit.frame(fold, if i == 0 then 18 else 0, 0, 10, h - 15, Theme.ink, 0.6) -- sombra da dobra
	end
	local _, plate = Kit.box(holder, 16, 0, w - 32, h - 5, 3, c[2])
	local iw, ih = w - 38, h - 11
	Kit.shade(plate, c[1], c[2])
	Kit.frame(plate, 0, 0, iw, 3, Theme.white, 0.5)
	Kit.frame(plate, 0, ih - 6, iw, 2, Theme.rail)
	Kit.frame(plate, 0, ih - 4, iw, 4, c[3])
	return Kit.text(plate, title, 6, 0, iw - 12, ih - 5, { size = Kit.fit(title, size, iw - 20), color = Theme.white, outline = 2.5, bold = true })
end

export type TextProps = {
	size: number?,
	color: Color3?,
	outline: number?,
	align: Enum.TextXAlignment?,
	bold: boolean?,
	wrap: boolean?,
	pixel: boolean?, -- força a fonte de pixel (true) ou a redonda (false); sem isso, só números saem em pixel
}

local function isNumber(text: string): boolean
	return not string.find(string.gsub(text, "×", ""), "[%a\128-\255]")
end

function Kit.text(parent: Instance?, text: string, x: number, y: number, w: number, h: number, p: TextProps?): TextLabel
	local o = p or {} :: TextProps
	local pixel = if o.pixel ~= nil then o.pixel else o.bold == true or isNumber(text)
	local size = o.size or 16
	if not pixel then
		size = math.floor(size * Theme.ROUND + 0.5)
		if not o.wrap and w > 0 and text ~= "" then -- uma linha só: encolhe até caber
			size = math.max(8, math.min(size, math.floor(w / ((utf8.len(text) or #text) * 0.46))))
		end
	end
	if pixel and not o.bold and size < 18 and text ~= "" then -- números pequenos crescem um pouco, se couberem
		size = math.max(size, math.min(math.floor(size * 1.2 + 0.5), h + 2, math.floor(w / (math.max(1, utf8.len(text) or #text) * 0.68))))
	end
	local label = Kit.make("TextLabel", {
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h),
		BackgroundTransparency = 1,
		FontFace = if not pixel then Theme.font elseif o.bold then Theme.fontBold else Theme.pixel,
		Text = text,
		TextSize = size,
		TextColor3 = o.color or Theme.ink,
		TextXAlignment = o.align or Enum.TextXAlignment.Center,
		TextWrapped = o.wrap == true,
		Parent = parent,
	})
	if o.outline then
		Kit.outline(label, o.outline)
	end
	return label
end

function Kit.outline(label: TextLabel, thickness: number): UIStroke
	local round = label.FontFace.Family == Theme.font.Family
	return Kit.make("UIStroke", {
		Color = Theme.ink,
		Thickness = if round then thickness + 0.5 else thickness,
		LineJoinMode = if round then Enum.LineJoinMode.Round else Enum.LineJoinMode.Miter,
		Parent = label,
	})
end

-- Largura aproximada de um texto (a Silkscreen tem letras quase todas do mesmo tamanho)
function Kit.textWidth(text: string, size: number): number
	return math.ceil((utf8.len(text) or #text) * size * 0.66)
end

-- Maior tamanho de letra, até `size`, que cabe numa linha de largura w
function Kit.fit(text: string, size: number, w: number): number
	return math.min(size, math.floor(w / (math.max(1, utf8.len(text) or #text) * 0.66)))
end

-- Muda um número e encolhe a letra se ele ficar comprido demais para a caixa. size = tamanho normal.
function Kit.setNumber(label: TextLabel, text: string, size: number)
	label.Text = text
	label.TextSize = math.min(size, math.floor(label.Size.X.Offset / (math.max(1, utf8.len(text) or #text) * 0.6)))
end

-- Linhas que um texto com quebra ocupa numa largura w
function Kit.lines(text: string, size: number, w: number): number
	local n, cur = 1, 0
	for word in string.gmatch(text, "%S+") do
		local ww = Kit.textWidth(word, size)
		if cur > 0 and cur + size * 0.66 + ww > w then
			n += 1
			cur = ww
		else
			cur += (if cur > 0 then size * 0.66 else 0) + ww
		end
	end
	return n
end

-- Arco-íris dos Míticos. Mude o Offset para ele andar.
function Kit.rainbow(frame: GuiObject): UIGradient
	local keys = {}
	local n = #Theme.rainbow
	for i = 0, n do
		keys[i + 1] = ColorSequenceKeypoint.new(i / n, Theme.hex(Theme.rainbow[i % n + 1]))
	end
	frame.BackgroundColor3 = Theme.white
	return Kit.make("UIGradient", { Color = ColorSequence.new(keys), Parent = frame })
end

------------------------------------------------------------ ícones

local function cellOffset(i: number): Vector2
	return Vector2.new((i % Icons.cols) * Icons.cell, (i // Icons.cols) * Icons.cell)
end

function Kit.iconOffset(name: string): Vector2
	return cellOffset(Icons.names[name])
end

function Kit.icon(parent: Instance?, name: string, x: number, y: number, size: number): ImageLabel
	return Kit.make("ImageLabel", {
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		Image = Images.get("ui_icons"),
		ImageRectOffset = Kit.iconOffset(name),
		ImageRectSize = Vector2.new(Icons.cell, Icons.cell),
		Parent = parent,
	})
end

-- Ícones do pacote da interface (tools/roblox/ui_pack.py): nome → { posição, ícone antigo se a folha não foi enviada }
local PACK: { [string]: { any } } = {
	play = { 0, "play" },
	heroes = { 1, "heroes" },
	bag = { 2, "chest" },
	pets = { 3, "paw" },
	guild = { 4, "flag" },
	shop = { 6, "shop" },
	summon = { 7, "pizza" },
	turbo = { 9, "coffee" },
	missions = { 10, "mission" },
	gift = { 11, "chest" },
	trophy = { 12, "star" },
	gear = { 13, "gear" },
	sword = { 14, "swords" },
}

function Kit.packIcon(parent: Instance?, name: string, x: number, y: number, size: number): ImageLabel
	local p = PACK[name]
	if not Images.has("ui_pack") then
		return Kit.icon(parent, p[2], x, y, size)
	end
	return Kit.make("ImageLabel", {
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		Image = Images.get("ui_pack"),
		ImageRectOffset = Vector2.new(p[1] % 5 * 128, p[1] // 5 * 128),
		ImageRectSize = Vector2.new(128, 128),
		Parent = parent,
	})
end

-- Energia em forma de pizza (0 a 100)
function Kit.pizza(parent: Instance?, x: number, y: number, size: number): ImageLabel
	local label = Kit.make("ImageLabel", {
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(size, size),
		BackgroundTransparency = 1,
		Image = Images.get("ui_pizza"),
		ImageRectSize = Vector2.new(108, 108),
		Parent = parent,
	})
	Kit.setPizza(label, 0)
	return label
end

function Kit.setPizza(label: ImageLabel, energy: number)
	local q = math.floor(math.clamp(energy, 0, 100) / 2 + 0.5)
	label.ImageRectOffset = cellOffset(q) + Vector2.new(10, 10)
end

-- Fileira de 3 estrelas com n acesas (fases da História)
function Kit.starRow(parent: Instance?, x: number, y: number, n: number, size: number)
	for i = 1, 3 do
		local star = Kit.icon(parent, "star", x + (i - 1) * (size + 1), y, size)
		if i > n then
			star.ImageColor3 = Theme.starOff
		end
	end
end

-- Estrelas da raridade (1 a 5), coloridas no Mítico. Devolve a largura.
function Kit.stars(parent: Instance?, x: number, y: number, rarity: string, size: number): number
	local n = table.find(Theme.rarityOrder, rarity) or 1
	for i = 1, n do
		Kit.icon(parent, if rarity == "Mitico" then `star{i}` else "star", x + (i - 1) * (size + 1), y, size)
	end
	return n * (size + 1)
end

-- Etiqueta com o nome da raridade. Devolve a etiqueta e a largura.
function Kit.rarityTag(parent: Instance?, x: number, y: number, rarity: string, w: number?): (Frame, number)
	local text = Text.t(`rarity.{rarity}`)
	local width = w or Kit.textWidth(text, 11) + 14
	local box, inner = Kit.box(parent, x, y, width, 20, 2, Theme.rarity[rarity])
	if rarity == "Mitico" then
		Kit.rainbow(inner)
	end
	Kit.text(inner, text, 0, 0, width - 4, 16, { size = 11, color = Theme.white, outline = 1 })
	return box, width
end

-- Barra de progresso. Devolve a função que muda o valor (0 a 1).
function Kit.bar(parent: Instance?, x: number, y: number, w: number, h: number, color: Color3): ((number) -> (), Frame)
	local outer = Kit.frame(parent, x, y, w, h, Theme.ink)
	Kit.frame(outer, 2, 2, w - 4, h - 4, Theme.nightDark)
	local fill = Kit.frame(outer, 2, 2, 0, h - 4, color)
	fill.ClipsDescendants = true
	Kit.frame(fill, 0, 0, w, math.max(2, (h - 4) // 3), Theme.white, 0.6)
	Kit.frame(fill, 0, h - 6, w, 2, Theme.ink, 0.7)
	return function(p: number)
		fill.Size = UDim2.fromOffset((w - 4) * math.clamp(p, 0, 1), h - 4)
	end, fill
end

------------------------------------------------------------ botões

local PRESS = TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local RELEASE = TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local HOVER = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

-- Área de toque por cima de qualquer desenho: clareia com o mouse em cima, afunda 4 px apertada e volta com um pulinho.
function Kit.click(target: GuiObject, onClick: () -> ()): TextButton
	local button: TextButton = Kit.make("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 50,
		SelectionImageObject = Console.selectionBox(),
		Parent = target,
	})
	local glow = Kit.make("Frame", {
		Position = UDim2.fromOffset(3, 3),
		Size = UDim2.new(1, -6, 1, -6),
		BackgroundColor3 = Theme.white,
		BackgroundTransparency = 1,
		ZIndex = 49,
		Parent = target,
	})
	local home = target.Position
	local down = false
	local moving: Tween? = nil
	local function set(on: boolean)
		if on == down then
			return
		end
		down = on
		if moving then
			moving:Cancel()
		else
			home = target.Position -- em repouso: a posição pode ter mudado desde a última vez
		end
		local tween = TweenService:Create(target, if on then PRESS else RELEASE, { Position = if on then home + UDim2.fromOffset(0, 4) else home })
		moving = tween
		tween.Completed:Once(function()
			if moving == tween and not down then
				moving = nil
			end
		end)
		tween:Play()
	end
	local function light(to: number)
		TweenService:Create(glow, HOVER, { BackgroundTransparency = to }):Play()
	end
	button.MouseEnter:Connect(function()
		light(0.86)
	end)
	button.MouseButton1Down:Connect(function()
		set(true)
	end)
	button.MouseButton1Up:Connect(function()
		set(false)
	end)
	button.MouseLeave:Connect(function()
		set(false)
		light(1)
	end)
	pcall(function()
		button.SelectionGained:Connect(function()
			light(0.82)
		end)
		button.SelectionLost:Connect(function()
			set(false)
			light(1)
		end)
	end)
	button.Activated:Connect(function()
		Sfx.play("click")
		onClick()
	end)
	return button
end

-- Botão em relevo. variant = uma cor de Theme.slab; "off" = desligado.
function Kit.button(parent: Instance?, text: string, x: number, y: number, w: number, h: number, variant: string, onClick: () -> (), icon: string?): Frame
	local outer, face = Kit.slab(parent, x, y, w, h, variant)
	local iw, ih = face.Size.X.Offset, face.Size.Y.Offset
	local s = math.min(28, ih - 6)
	local size = if h < 36 then 14 elseif h < 50 then 17 else 19
	if text == "" then
		if icon then
			Kit.icon(face, icon, (iw - s) / 2, (ih - s) / 2, s)
		end
	elseif text == "X" then -- fechar: um X de pixel, e não a letra
		local n = math.floor(math.min(iw, ih) * 0.5 / 5)
		local ox, oy = (iw - n * 5) // 2, (ih - n * 5) // 2
		for pass = 0, 1 do
			for i = 0, 4 do
				for _, j in ipairs({ i, 4 - i }) do
					local grow = if pass == 0 then 2 else 0
					Kit.frame(face, ox + i * n - grow, oy + j * n - grow, n + grow * 2, n + grow * 2, if pass == 0 then Theme.ink else Theme.white)
				end
			end
		end
		Kit.make("TextLabel", { Text = "X", TextTransparency = 1, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = face })
	elseif icon then -- ícone e texto juntos, no meio
		size = Kit.fit(text, size, iw - s - 22)
		local tw = math.min(Kit.textWidth(text, size), iw - s - 18)
		local ix = (iw - tw - s - 6) / 2
		Kit.icon(face, icon, ix, (ih - s) / 2, s)
		Kit.text(face, text, ix + s + 6, 0, tw + 4, ih, { size = size, color = Theme.white, outline = 2 })
	else
		Kit.text(face, text, 4, 0, iw - 8, ih, { size = size, color = Theme.white, outline = 2 })
	end
	if variant ~= "off" then
		Kit.click(outer, onClick)
	end
	return outer
end

-- Abas lado a lado. Devolve a função que marca a ativa.
function Kit.tabs(parent: Instance?, items: { { id: string, text: string } }, x: number, y: number, w: number, h: number, size: number, onPick: (string) -> ()): (string) -> ()
	local all: { [string]: any } = {}
	local current = if items[1] then items[1].id else ""
	for i, it in ipairs(items) do
		local outer, inner = Kit.box(parent, x + (i - 1) * (w + 4), y, w, h + 3, 3, Theme.night)
		outer.ClipsDescendants = false
		local shade = Kit.make("UIGradient", { Rotation = 90, Parent = inner })
		inner.BackgroundColor3 = Theme.white
		Kit.frame(inner, 0, 0, w - 6, 3, Theme.white, 0.7)
		local line = Kit.frame(inner, 0, h - 8, w - 6, 5, Theme.rail)
		local label = Kit.text(inner, it.text, 2, 0, w - 10, h - 6, { size = size })
		Kit.outline(label, 2)
		Kit.click(outer, function()
			onPick(it.id)
		end)
		all[it.id] = { shade = shade, line = line, label = label }
	end
	if parent and #items > 1 then
		Console.registerTabs(parent, function(delta: number)
			local idx = 1
			for i, it in ipairs(items) do
				if it.id == current then
					idx = i
					break
				end
			end
			local nextIdx = (idx - 1 + delta) % #items + 1
			local nextId = items[nextIdx].id
			if nextId ~= current then
				Sfx.play("click")
				onPick(nextId)
			end
		end)
	end
	return function(active: string)
		current = active
		for id, tab in pairs(all) do
			local on = id == active
			local c = Theme.slab[if on then "danger" else "night"]
			tab.shade.Color = ColorSequence.new(c[1], c[2])
			tab.line.Visible = on
			tab.label.TextColor3 = if on then Theme.white else hex("d9a9a0")
		end
	end
end

-- Controle deslizante de 0 a 1, de 5 em 5% (com botões - e + de 10% para controle de console). onChange(valor, soltou?)
function Kit.slider(parent: Instance?, x: number, y: number, w: number, value: number, onChange: (number, boolean) -> ())
	local area = Kit.frame(parent, x, y, w, 28, Theme.ink, 1)
	area.Active = true
	local btnW = 28
	local tx, tw = btnW + 4, math.max(40, w - (btnW + 4) * 2)
	local track = Kit.frame(area, tx, 8, tw, 12, Theme.ink)
	local fill = Kit.frame(track, 2, 2, 0, 8, Theme.basil)
	local knob = Kit.box(area, tx, 0, 16, 28, 3, Theme.gold)
	local function draw()
		fill.Size = UDim2.fromOffset((tw - 4) * value, 8)
		knob.Position = UDim2.fromOffset(tx + (tw - 16) * value, 0)
	end
	draw()
	local function step(delta: number)
		local nextVal = math.clamp(math.floor((value + delta) * 20 + 0.5) / 20, 0, 1)
		if nextVal ~= value then
			value = nextVal
			draw()
			onChange(value, true)
		end
	end
	Kit.button(area, "-", 0, 0, btnW, 28, "neutral", function()
		step(-0.1)
	end)
	Kit.button(area, "+", w - btnW, 0, btnW, 28, "neutral", function()
		step(0.1)
	end)
	local function at(input: InputObject)
		local k = (input.Position.X - track.AbsolutePosition.X) / track.AbsoluteSize.X
		value = math.clamp(math.floor(k * 20 + 0.5) / 20, 0, 1)
		draw()
	end
	area.InputBegan:Connect(function(input)
		local touch = input.UserInputType == Enum.UserInputType.Touch
		if not touch and input.UserInputType ~= Enum.UserInputType.MouseButton1 then
			return
		end
		at(input)
		onChange(value, false)
		local moved: RBXScriptConnection, ended: RBXScriptConnection
		moved = UserInputService.InputChanged:Connect(function(m)
			if m == input or (not touch and m.UserInputType == Enum.UserInputType.MouseMovement) then
				at(m)
				onChange(value, false)
			end
		end)
		ended = UserInputService.InputEnded:Connect(function(e)
			if e == input or (not touch and e.UserInputType == Enum.UserInputType.MouseButton1) then
				moved:Disconnect()
				ended:Disconnect()
				onChange(value, true)
			end
		end)
	end)
end

-- Área com rolagem. Devolve a área e a função que define a altura do conteúdo.
function Kit.scroll(parent: Instance?, x: number, y: number, w: number, h: number): (ScrollingFrame, (number) -> ())
	local area = Kit.make("ScrollingFrame", {
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h),
		BackgroundTransparency = 1,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = Theme.terracotta,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ElasticBehavior = Enum.ElasticBehavior.Never,
		CanvasSize = UDim2.new(),
		Parent = parent,
	})
	return area, function(content: number)
		area.CanvasSize = UDim2.fromScale(0, content / h) -- proporção da área: não depende da escala do palco
	end
end

-- Moldura: borda de pixel, filete dourado e fio vinho em volta do miolo. Devolve o miolo (6 px para dentro de cada lado).
local function framed(parent: Instance?, x: number, y: number, w: number, h: number, color: Color3): Frame
	Kit.frame(parent, x + 3, y + 5, w - 6, h, Theme.ink, 0.5)
	local _, rail = Kit.box(parent, x, y, w, h, 3, Theme.rail)
	Kit.shade(rail, Theme.railLight, Theme.rail)
	Kit.frame(rail, 0, h - 8, w - 6, 2, Theme.railDark)
	local wine = Kit.frame(rail, 2, 2, w - 10, h - 10, Theme.night)
	return Kit.frame(wine, 2, 2, w - 14, h - 14, color)
end

-- Painel de papel com moldura. Devolve o miolo, com 11 px de respiro em cada lado.
function Kit.panel(parent: Instance?, x: number, y: number, w: number, h: number): Frame
	local paper = framed(parent, x, y, w, h, Theme.cream)
	Kit.frame(paper, 0, 0, w - 14, 4, Theme.creamDeep, 0.5) -- sombra da moldura no papel
	for i = 0, 3 do -- rebites
		Kit.frame(paper, if i % 2 == 0 then 3 else w - 22, if i < 2 then 3 else h - 22, 5, 5, Theme.creamDeep)
	end
	return Kit.frame(paper, 4, 4, w - 22, h - 22)
end

-- Título em faixa
function Kit.band(parent: Instance?, title: string, x: number, y: number, w: number, h: number, size: number): TextLabel
	return Kit.ribbon(parent, string.upper(title), x, y, w, h, size)
end

-- Placa escura com o ícone saindo pela esquerda (moedas). Devolve o texto.
function Kit.chip(parent: Instance?, icon: string, x: number, y: number, w: number): TextLabel
	local _, inner = Kit.box(parent, x, y, w, 36, 3, Theme.nightDark)
	Kit.frame(inner, 0, 0, w - 6, 2, Theme.rail)
	Kit.icon(inner, icon, -6, -2, 34).ZIndex = 2
	return Kit.text(inner, "", 32, 2, w - 42, 28, { size = 15, color = Theme.white, align = Enum.TextXAlignment.Left })
end

-- Etiquetas do que se ganha, quebrando linha na largura w. r = { gold, xp, gems, freeSummons, items }. Devolve a altura.
function Kit.rewards(parent: Instance?, x: number, y: number, w: number, r: any): number
	local px, py = 0, 0
	local function add(icon: string?, text: string)
		local cw = Kit.textWidth(text, 12) + (if icon then 36 else 14)
		if px > 0 and px + cw > w then
			px, py = 0, py + 30
		end
		local _, inner = Kit.box(parent, x + px, y + py, cw, 26, 2, Theme.hex("fff6e0"))
		if icon then
			Kit.icon(inner, icon, 3, 2, 18)
		end
		Kit.text(inner, text, if icon then 24 else 4, 0, cw - (if icon then 28 else 12), 22, { size = 12, align = Enum.TextXAlignment.Left })
		px += cw + 5
	end
	if (r.gold or 0) > 0 then
		add("coin", Text.number(r.gold))
	end
	if (r.xp or 0) > 0 then
		add(nil, `XP {Text.number(r.xp)}`)
	end
	if (r.gems or 0) > 0 then
		add("gem", Text.number(r.gems))
	end
	if (r.freeSummons or 0) > 0 then
		add("pizza", `+{r.freeSummons}`)
	end
	for _, def in ipairs(ItemsData.items) do -- sempre na mesma ordem
		local n = (r.items or {})[def.id]
		if n then
			add(Kit.itemIcon(def), `{Text.t(`itemShort.{def.id}`)}{if n > 1 then ` ×{n}` else ""}`)
		end
	end
	return py + 26
end

-- Desenho do item: os pergaminhos maiores têm cores próprias
function Kit.itemIcon(def: any): string
	return if Icons.names[def.id] then def.id else def.icon
end

-- O mesmo, pelo id do item (pergaminho se o item não existir)
function Kit.itemIconOf(id: string): string
	for _, def in ipairs(ItemsData.items) do
		if def.id == id then
			return Kit.itemIcon(def)
		end
	end
	return "scroll"
end

-- Balão do tutorial com a seta apontando para (tipX, tipY). right = de lado; senão, de cima.
function Kit.arrow(parent: Instance?, text: string, w: number, tipX: number, tipY: number, right: boolean, x: number?): Frame
	local group = Kit.frame(parent, 0, 0, 1280, 720)
	group.ZIndex = 40
	local shown = string.gsub(text, "→", ">")
	local h = Kit.lines(shown, 13, w - 24) * 16 + 18
	local bx = x or (if right then tipX - 26 - w else tipX - w / 2)
	local by = if right then tipY - h / 2 else tipY - 25 - h
	Kit.frame(group, bx, by + 4, w, h, Theme.ink, 0.6)
	local _, inner = Kit.box(group, bx, by, w, h, 3, Theme.hex("fff6e0"))
	Kit.text(inner, shown, 8, 0, w - 22, h - 6, { size = 13, wrap = true })
	for i = 0, 10 do -- triângulo em degraus
		local s = 3 * (11 - i)
		if right then
			Kit.frame(group, tipX - 22 + i * 2, tipY - s / 2, 2, s, Theme.gold)
		else
			Kit.frame(group, tipX - s / 2, tipY - 22 + i * 2, s, 2, Theme.gold)
		end
	end
	return group
end

-- Campo de escolha: mostra a opção atual e abre a lista por cima de tudo (em `root`)
function Kit.select(root: GuiObject, parent: Instance, x: number, y: number, w: number, options: { { id: string, text: string } }, onPick: (string) -> ())
	local box, inner = Kit.box(parent, x, y, w, 34, 3, Theme.hex("fff6e0"))
	local label = Kit.text(inner, options[1].text, 6, 0, w - 28, 28, { size = 11, align = Enum.TextXAlignment.Left })
	label.TextTruncate = Enum.TextTruncate.AtEnd
	Kit.text(inner, "v", w - 24, 0, 14, 28, { size = 12, color = Theme.terracotta })
	Kit.click(box, function()
		local veil, outside = Kit.veil(root, 600, Theme.ink, 1)
		local function closeDrop()
			veil:Destroy()
		end
		local at = (box.AbsolutePosition - root.AbsolutePosition) / Stage.scale
		local list = Kit.frame(veil, at.X, at.Y + 34, w, #options * 28 + 6, Theme.ink)
		local currentBtn: GuiObject? = nil
		for i, o in ipairs(options) do
			local active = o.text == label.Text
			local row = Kit.frame(list, 3, 3 + (i - 1) * 28, w - 6, 27, if active then Theme.hex("ffd36a") else Theme.cream)
			Kit.text(row, o.text, 6, 0, w - 14, 27, { size = 11, align = Enum.TextXAlignment.Left })
			local btn = Kit.click(row, function()
				label.Text = o.text
				closeDrop()
				onPick(o.id)
			end)
			if active then
				currentBtn = btn
			end
		end
		outside.Activated:Connect(closeDrop)
		Console.layer(veil, { onBack = closeDrop, default = currentBtn })
	end)
end

------------------------------------------------------------ janela

-- Cobre a tela inteira, até as bordas. Devolve a camada onde se desenha (nas medidas do palco) e o fundo dela, que é
-- um TextButton para o toque não passar para o que está atrás.
function Kit.veil(root: Instance, z: number, color: Color3, transparency: number): (Frame, TextButton)
	local layer = Kit.frame(root, 0, 0, Stage.WIDTH, Stage.HEIGHT)
	layer.ZIndex = z
	local back = Kit.make("TextButton", {
		Name = "Veu",
		BackgroundColor3 = color,
		BackgroundTransparency = transparency,
		AutoButtonColor = false,
		Selectable = false,
		Text = "",
		ZIndex = -10,
		Parent = layer,
	})
	return layer, Stage.fill(back)
end

local POP = TweenInfo.new(0.26, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local FADE = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

-- Janela: papel com moldura, título em faixa por cima da borda. Devolve o corpo (w × h) e a função de fechar. fixed = sem o X.
function Kit.modal(root: Instance, title: string, w: number, h: number, onClose: (() -> ())?, fixed: boolean?): (Frame, () -> ())
	local veil, shade = Kit.veil(root, 500, hex("16060c"), 1)
	TweenService:Create(shade, FADE, { BackgroundTransparency = 0.3 }):Play()
	local band = 43
	local frameW, frameH = w + 34, h + band + 34
	local x, y = (1280 - frameW) // 2, (720 - frameH) // 2 + 6
	local stage = Kit.make("Frame", { -- abre crescendo do centro
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(1280, 720),
		BackgroundTransparency = 1,
		Parent = veil,
	})
	local zoom = Kit.make("UIScale", { Scale = 0.86, Parent = stage })
	TweenService:Create(zoom, POP, { Scale = 1 }):Play()
	local night = framed(stage, x, y, frameW, frameH, Theme.nightDark)
	Kit.shade(night, Theme.nightLight, Theme.nightDark)
	local body = Kit.frame(night, 0, band - 4, frameW - 14, frameH - band - 10, Theme.cream)
	Kit.frame(body, 0, 0, frameW - 14, 3, Theme.rail)
	Kit.frame(body, 0, 3, frameW - 14, 4, Theme.creamDeep, 0.5)
	local size = math.floor(math.min(26, frameW / 16))
	local rw = math.clamp(Kit.textWidth(title, size) + 130, 260, frameW - (if fixed then 20 else 130))
	Kit.ribbon(stage, string.upper(title), x + (frameW - rw) // 2, y - 14, rw, 60, size)
	local content = Kit.frame(body, 10, 14, w, h)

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
		Kit.button(stage, "X", x + frameW - 44, y - 10, 54, 54, "danger", close)
	end
	return content, close
end

------------------------------------------------------------ avisos

local toastList: Frame? = nil

function Kit.initToasts(root: GuiObject)
	local list = Kit.frame(root, 0, 120, 1280, 300)
	list.ZIndex = 900
	Kit.make("UIListLayout", {
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 6),
		Parent = list,
	})
	toastList = list
end

function Kit.toast(text: string, good: boolean?)
	local list = toastList
	if not list then
		return
	end
	local all = {}
	for _, c in ipairs(list:GetChildren()) do
		if c:IsA("CanvasGroup") then
			table.insert(all, c)
		end
	end
	if #all >= 4 then
		all[1]:Destroy()
	end
	local group = Kit.make("CanvasGroup", {
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 38),
		BackgroundColor3 = Theme.nightDark,
		BackgroundTransparency = 0.05,
		GroupTransparency = 1,
		Parent = list,
	})
	Kit.make("Frame", { Size = UDim2.new(1, 32, 0, 3), Position = UDim2.fromOffset(-16, 0), BackgroundColor3 = if good then Theme.rail else Theme.tomato, Parent = group })
	Kit.make("UIPadding", { PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 16), Parent = group })
	local label = Kit.text(group, text, 0, 0, 0, 38, { size = 15, pixel = false, color = if good then Theme.gold else Theme.white })
	label.AutomaticSize = Enum.AutomaticSize.X
	TweenService:Create(group, TweenInfo.new(0.2), { GroupTransparency = 0 }):Play()
	task.delay(1.9, function()
		if group.Parent then
			TweenService:Create(group, TweenInfo.new(0.4), { GroupTransparency = 1 }):Play()
			task.wait(0.4)
			group:Destroy()
		end
	end)
end

return Kit
