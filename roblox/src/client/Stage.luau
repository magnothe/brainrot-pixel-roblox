--!strict
-- Palco de 1280×720, igual ao da web: tudo é desenhado nessas medidas e o palco inteiro cresce ou encolhe para
-- caber na tela. Quase nenhuma tela é 16:9, então sempre sobra espaço dos lados ou em cima e embaixo. Esse espaço é
-- usado assim: Stage.fill estica fundos e véus até a borda, e Stage.edge empurra botões para as bordas.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")

local Theme = require("./Theme")

local Stage = {}

Stage.WIDTH = 1280
Stage.HEIGHT = 720

Stage.root = nil :: Frame?
Stage.scale = 1
Stage.changed = Instance.new("BindableEvent")

-- Espaço que sobra além do palco, em medidas dele: em cada lado e em cima/embaixo.
Stage.marginX, Stage.marginY = 0, 0 -- dentro da área segura (sem o recorte da câmera do celular)
Stage.fillX, Stage.fillY = 0, 0 -- até a borda de verdade da tela

-- A posição é refeita quando a tela muda de tamanho: quem precisa disso leva um atributo, e o palco procura por ele
local function layout(o: GuiObject)
	if o:GetAttribute("Fill") then
		o.Position = UDim2.fromOffset(-Stage.fillX, -Stage.fillY)
		o.Size = UDim2.fromOffset(Stage.WIDTH + 2 * Stage.fillX, Stage.HEIGHT + 2 * Stage.fillY)
	else
		local x, y = o:GetAttribute("EdgeX"), o:GetAttribute("EdgeY")
		if x and y then
			o.Position = UDim2.fromOffset(x * Stage.marginX, y * Stage.marginY)
		end
	end
end

-- Estica um objeto (filho de algo do tamanho do palco) até as bordas da tela
function Stage.fill<T>(o: T): T
	(o :: any):SetAttribute("Fill", true)
	layout(o :: any)
	return o
end

-- Camada do tamanho do palco encostada numa borda: x -1 esquerda, 1 direita; y -1 em cima, 1 embaixo; 0 no meio.
-- O que estiver dentro continua usando as medidas de 1280×720.
function Stage.edge(parent: Instance, x: number, y: number): Frame
	local f = Instance.new("Frame")
	f.Name = "Beirada"
	f.Size = UDim2.fromOffset(Stage.WIDTH, Stage.HEIGHT)
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f:SetAttribute("EdgeX", x)
	f:SetAttribute("EdgeY", y)
	layout(f)
	f.Parent = parent
	return f
end

-- Quantas vezes a tela é maior que o palco (para brilhos e raios que precisam alcançar os cantos)
function Stage.spread(): number
	return 1 + 2 * math.max(Stage.fillX / Stage.WIDTH, Stage.fillY / Stage.HEIGHT)
end

-- Botões do Roblox no canto de cima: até onde vão, a partir do canto da tela (0, 0 = não há)
function Stage.topbar(): (number, number)
	local free = GuiService.TopbarInset
	if free.Min.X <= 0 or free.Max.Y <= 0 then
		return 0, 0
	end
	return free.Min.X / Stage.scale, free.Max.Y / Stage.scale
end

-- Primeiro x livre (em medidas do palco) depois dos botões do próprio Roblox, no canto de cima
function Stage.topbarRight(): number
	local root = Stage.root
	if not root then
		return 0
	end
	local free = GuiService.TopbarInset
	if root.AbsolutePosition.Y >= free.Max.Y then
		return 0 -- o palco começa abaixo da barra
	end
	return math.max(0, (free.Min.X - root.AbsolutePosition.X) / Stage.scale)
end

local function screen(name: string, order: number, insets: Enum.ScreenInsets): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.DisplayOrder = order
	gui.ScreenInsets = insets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return gui
end

function Stage.init(): Frame
	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BorderSizePixel = 0
	back.BackgroundColor3 = Theme.back
	back.Parent = screen("Fundo", 0, Enum.ScreenInsets.None)

	local gui = screen("Jogo", 1, Enum.ScreenInsets.DeviceSafeInsets)
	gui.ClipToDeviceSafeArea = false -- o cenário passa por trás do recorte da câmera
	local root = Instance.new("Frame")
	root.Name = "Palco"
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.fromScale(0.5, 0.5)
	root.Size = UDim2.fromOffset(Stage.WIDTH, Stage.HEIGHT)
	root.BackgroundTransparency = 1
	root.Parent = gui
	local uiScale = Instance.new("UIScale")
	uiScale.Parent = root
	Stage.root = root

	local function fit()
		local size = gui.AbsoluteSize
		local full = back.AbsoluteSize
		if size.X < 1 or size.Y < 1 then
			return
		end
		Stage.scale = math.min(size.X / Stage.WIDTH, size.Y / Stage.HEIGHT)
		uiScale.Scale = Stage.scale
		Stage.marginX = (size.X / Stage.scale - Stage.WIDTH) / 2
		Stage.marginY = (size.Y / Stage.scale - Stage.HEIGHT) / 2
		-- o recorte da câmera pode ficar de um lado só: conta a diferença inteira nos dois
		Stage.fillX = Stage.marginX + math.max(0, full.X - size.X) / Stage.scale + 2 -- e uma folga, para o arredondamento não deixar um risco na borda
		Stage.fillY = Stage.marginY + math.max(0, full.Y - size.Y) / Stage.scale + 2
		for _, o in ipairs(root:GetDescendants()) do
			if o:IsA("GuiObject") then
				layout(o)
			end
		end
		Stage.changed:Fire()
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	back:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	-- no celular, sempre deitado
	pcall(function()
		(Players.LocalPlayer:WaitForChild("PlayerGui") :: any).ScreenOrientation = Enum.ScreenOrientation.LandscapeSensor
	end)
	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(fit)
	fit()

	for _, kind in ipairs({ Enum.CoreGuiType.Health, Enum.CoreGuiType.Backpack, Enum.CoreGuiType.EmotesMenu, Enum.CoreGuiType.PlayerList }) do
		pcall(StarterGui.SetCoreGuiEnabled, StarterGui, kind, false)
	end
	GuiService.TouchControlsEnabled = false -- sem boneco: nada de direcional e botão de pulo no celular
	-- no console (PS4, PS5, Xbox) o Roblox pede o jogo sem janela de chat
	local tenFoot = false
	pcall(function()
		tenFoot = GuiService:IsTenFootInterface()
	end)
	if tenFoot then
		pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.Chat, false)
	end
	-- a janela do chat fica por cima do HUD e engole os toques: começa fechada, e o botão dela continua na barra.
	-- O Roblox a abre um pouco depois de o jogo carregar, por isso fechar uma vez só não basta.
	task.spawn(function()
		for _ = 1, 40 do
			pcall(function()
				if StarterGui:GetCore("ChatActive") then
					StarterGui:SetCore("ChatActive", false)
				end
			end)
			task.wait(0.25)
		end
	end)
	return root
end

return Stage
