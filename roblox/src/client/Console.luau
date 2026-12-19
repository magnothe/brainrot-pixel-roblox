--!nonstrict
-- Suporte a consoles (PS4, PS5 e Xbox) e controles: cursor virtual, foco por camada, botão Voltar (Bolinha / B),
-- troca de abas (L1 / R1), atalhos na batalha (Input Action System) e nomes dos botões conforme o controle.
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local okGamepadService, GamepadService = pcall(game.GetService, game, "GamepadService")
if not okGamepadService then
	GamepadService = nil
end

local Theme = require("./Theme")

local Console = {}

export type LayerOptions = {
	onBack: (() -> ())?,
	onConfirm: (() -> ())?,
	default: GuiObject?,
}

type LayerEntry = {
	layer: GuiObject,
	z: number,
	onBack: (() -> ())?,
	onConfirm: (() -> ())?,
	onTabStep: ((number) -> ())?,
	default: GuiObject?,
	prev: GuiObject?,
}

export type HudBindings = {
	canAct: () -> boolean,
	summon: () -> (),
	heroes: () -> (),
	speed: () -> (),
	auto: () -> (),
	pause: () -> (),
	ult: () -> (),
}

local stack: { LayerEntry } = {}
local baseRoot: GuiObject? = nil
local baseDefault: (() -> GuiObject?)? = nil
local hudBindings: HudBindings? = nil
local modeListeners: { (boolean) -> () } = {}
local lastGamepad = false
local forcedGamepad: boolean? = nil -- usado apenas se PreferredInput não existir no ambiente

------------------------------------------------------------ detecção do controle e nomes dos botões

local function isGamepadInput(t: Enum.UserInputType?): boolean
	if not t then
		return false
	end
	local name = t.Name
	return string.sub(name, 1, 7) == "Gamepad"
end

function Console.isGamepad(): boolean
	local ok, pref = pcall(function()
		return (UserInputService :: any).PreferredInput
	end)
	if ok and pref ~= nil then
		return pref == Enum.PreferredInput.Gamepad or pref == Enum.PreferredInput.MicroGamepad
	end
	if forcedGamepad ~= nil then
		return forcedGamepad
	end
	local tenFoot = false
	pcall(function()
		tenFoot = GuiService:IsTenFootInterface()
	end)
	return tenFoot
		or ((UserInputService :: any).GamepadEnabled == true and not UserInputService.KeyboardEnabled and not UserInputService.TouchEnabled)
end

function Console.isConsole(): boolean
	local tenFoot = false
	pcall(function()
		tenFoot = GuiService:IsTenFootInterface()
	end)
	return tenFoot
end

-- Nome legível nas fontes do jogo (Silkscreen e Fredoka não têm símbolos Unicode especiais)
function Console.buttonName(key: Enum.KeyCode): string
	local raw = ""
	pcall(function()
		raw = UserInputService:GetStringForKeyCode(key)
	end)
	if key == Enum.KeyCode.ButtonA then
		return if raw == "ButtonCross" then "X" else "A"
	elseif key == Enum.KeyCode.ButtonB then
		return if raw == "ButtonCircle" then "Bolinha" else "B"
	elseif key == Enum.KeyCode.ButtonX then
		return if raw == "ButtonSquare" then "Quadrado" else "X"
	elseif key == Enum.KeyCode.ButtonY then
		return if raw == "ButtonTriangle" then "Triângulo" else "Y"
	elseif key == Enum.KeyCode.ButtonL1 then
		return if raw == "ButtonL1" or Console.buttonName(Enum.KeyCode.ButtonA) == "X" then "L1" else "LB"
	elseif key == Enum.KeyCode.ButtonR1 then
		return if raw == "ButtonR1" or Console.buttonName(Enum.KeyCode.ButtonA) == "X" then "R1" else "RB"
	end
	return if raw ~= "" then raw else key.Name
end

function Console.onMode(fn: (boolean) -> ()): () -> ()
	table.insert(modeListeners, fn)
	return function()
		local idx = table.find(modeListeners, fn)
		if idx then
			table.remove(modeListeners, idx)
		end
	end
end

local function checkModeChanged()
	local now = Console.isGamepad()
	if now ~= lastGamepad then
		lastGamepad = now
		for _, fn in ipairs(table.clone(modeListeners)) do
			fn(now)
		end
		if now then
			Console.focusTop()
		end
	end
end

------------------------------------------------------------ moldura dourada de seleção para TV (10-foot UI)

local selectionTemplate: Frame? = nil

function Console.selectionBox(): Frame
	if selectionTemplate then
		return selectionTemplate
	end
	local box = Instance.new("Frame")
	box.Name = "SelecaoControle"
	box.Size = UDim2.fromScale(1, 1)
	box.BackgroundTransparency = 1
	box.BorderSizePixel = 0

	local outer = Instance.new("UIStroke")
	outer.Color = Theme.gold
	outer.Thickness = 3.5
	outer.LineJoinMode = Enum.LineJoinMode.Miter
	outer.Parent = box

	local inner = Instance.new("Frame")
	inner.Position = UDim2.fromOffset(-3, -3)
	inner.Size = UDim2.new(1, 6, 1, 6)
	inner.BackgroundTransparency = 1
	inner.BorderSizePixel = 0
	inner.Parent = box

	local shadow = Instance.new("UIStroke")
	shadow.Color = Theme.ink
	shadow.Thickness = 1.5
	shadow.LineJoinMode = Enum.LineJoinMode.Miter
	shadow.Parent = inner

	selectionTemplate = box
	return box
end

------------------------------------------------------------ pilha de camadas e foco automático

local function isAlive(o: Instance?): boolean
	if not o then
		return false
	end
	local cur: Instance? = o
	while cur do
		if cur:IsA("LayerCollector") then
			return (cur :: LayerCollector).Enabled ~= false
		end
		if not cur.Parent then
			return false
		end
		cur = cur.Parent
	end
	return false
end

local function isVisibleChain(o: GuiObject, stopAt: Instance?): boolean
	local cur: Instance? = o
	while cur and cur ~= stopAt do
		if cur:IsA("GuiObject") and not (cur :: GuiObject).Visible then
			return false
		end
		cur = cur.Parent
	end
	return true
end

local function pruneStack()
	for i = #stack, 1, -1 do
		local e = stack[i]
		if not isAlive(e.layer) then
			table.remove(stack, i)
		end
	end
end

local function topEntry(): LayerEntry?
	pruneStack()
	local best: LayerEntry? = nil
	for _, e in ipairs(stack) do
		if isVisibleChain(e.layer, baseRoot) then
			if not best or e.z >= best.z then
				best = e
			end
		end
	end
	return best
end

function Console.hasLayer(): boolean
	return topEntry() ~= nil
end

-- Procura o melhor botão selecionável visível dentro de uma camada (prefere botões de ação antes do "X" de fechar)
local function findBestButton(root: GuiObject, preferred: GuiObject?): GuiObject?
	if preferred then
		if preferred:IsA("GuiButton") and preferred.Selectable and preferred.Active and isVisibleChain(preferred, root) then
			return preferred
		end
		for _, d in ipairs(preferred:GetDescendants()) do
			if d:IsA("GuiButton") and d.Selectable and d.Active and isVisibleChain(d, root) then
				return d
			end
		end
	end
	local fallbackClose: GuiObject? = nil
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("GuiButton") and d.Selectable and d.Active and d.Name ~= "Veu" and isVisibleChain(d, root) then
			local parent = d.Parent
			local isClose = false
			if parent then
				for _, sib in ipairs(parent:GetDescendants()) do
					if sib:IsA("TextLabel") and sib.Text == "X" then
						isClose = true
						break
					end
				end
			end
			if isClose then
				fallbackClose = fallbackClose or d
			else
				return d
			end
		end
	end
	return fallbackClose
end

local function cursorEnabled(): boolean
	if not GamepadService then
		return false
	end
	local ok, on = pcall(function()
		return GamepadService.GamepadCursorEnabled
	end)
	return ok and on == true
end

function Console.enableCursor(target: GuiObject?)
	if not GamepadService or not Console.isGamepad() then
		return
	end
	pcall(function()
		GamepadService:EnableGamepadCursor(target)
	end)
end

function Console.focusTop(forceSelect: boolean?)
	if not Console.isGamepad() then
		return
	end
	local top = topEntry()
	if top and top.onConfirm and not top.default and not forceSelect then
		pcall(function()
			GuiService.SelectedObject = nil
		end)
		return
	end
	local target: GuiObject? = nil
	if top then
		target = findBestButton(top.layer, top.default)
	elseif baseRoot then
		local pref = if baseDefault then baseDefault() else nil
		target = findBestButton(baseRoot, pref)
	end
	if not target then
		return
	end
	-- No console sem personagem 3D, liga o cursor virtual na primeira tela; se estiver em navegação por setas, foca o botão
	if GamepadService and not forceSelect then
		if not cursorEnabled() then
			Console.enableCursor(target)
		end
	end
	if forceSelect or not cursorEnabled() then
		pcall(function()
			GuiService.SelectedObject = target
		end)
	end
end

-- Se a tela redesenhou e destruiu o botão que estava focado nas setas, escolhe outro válido
function Console.ensureFocus()
	if not Console.isGamepad() or cursorEnabled() then
		return
	end
	local sel: GuiObject? = nil
	pcall(function()
		sel = GuiService.SelectedObject
	end)
	if not sel or not isAlive(sel) then
		task.delay(0, function()
			local now: GuiObject? = nil
			pcall(function()
				now = GuiService.SelectedObject
			end)
			if not now or not isAlive(now) then
				Console.focusTop()
			end
		end)
	end
end

function Console.setBase(root: GuiObject, defaultGetter: (() -> GuiObject?)?)
	baseRoot = root
	baseDefault = defaultGetter
	task.delay(0, function()
		if Console.isGamepad() then
			Console.focusTop()
		end
	end)
end

function Console.bindHud(bindings: HudBindings)
	hudBindings = bindings
end

function Console.layer(layer: GuiObject, o: LayerOptions?): any
	pruneStack()
	local opts = o or {} :: LayerOptions
	pcall(function()
		layer.SelectionGroup = true
		layer.SelectionBehaviorUp = Enum.SelectionBehavior.Stop
		layer.SelectionBehaviorDown = Enum.SelectionBehavior.Stop
		layer.SelectionBehaviorLeft = Enum.SelectionBehavior.Stop
		layer.SelectionBehaviorRight = Enum.SelectionBehavior.Stop
	end)
	local prev: GuiObject? = nil
	pcall(function()
		prev = GuiService.SelectedObject
	end)
	local entry: LayerEntry = {
		layer = layer,
		z = layer.ZIndex,
		onBack = opts.onBack,
		onConfirm = opts.onConfirm,
		onTabStep = nil,
		default = opts.default,
		prev = prev,
	}
	table.insert(stack, entry)

	local popped = false
	local function pop()
		if popped then
			return
		end
		popped = true
		local idx = table.find(stack, entry)
		if idx then
			table.remove(stack, idx)
		end
		if Console.isGamepad() then
			task.delay(0, function()
				if entry.prev and isAlive(entry.prev) and isVisibleChain(entry.prev, baseRoot) then
					if not cursorEnabled() then
						pcall(function()
							GuiService.SelectedObject = entry.prev
						end)
					end
				else
					Console.focusTop()
				end
			end)
		end
	end

	pcall(function()
		layer.AncestryChanged:Connect(function(_, parent)
			if not parent then
				pop()
			end
		end)
	end)

	task.delay(0, function()
		if not popped and isAlive(layer) and Console.isGamepad() then
			local target = findBestButton(layer, entry.default)
			if target then
				if GamepadService and cursorEnabled() then
					-- reposiciona o cursor virtual suavemente na janela recém-aberta se for um modal menor
					if entry.z >= 500 then
						Console.enableCursor(target)
					end
				else
					Console.focusTop()
				end
			end
		end
	end)

	return {
		entry = entry,
		pop = pop,
		setDefault = function(btn: GuiObject?)
			entry.default = btn
		end,
		setConfirm = function(fn: (() -> ())?)
			entry.onConfirm = fn
		end,
		setTabs = function(stepFn: (number) -> ())
			if not entry.onTabStep then
				entry.onTabStep = stepFn
			end
		end,
	}
end

-- Registra troca de abas por L1 / R1 na camada mais próxima que envolve `holder`
function Console.registerTabs(holder: Instance, stepFn: (number) -> ())
	pruneStack()
	local best: LayerEntry? = nil
	for _, e in ipairs(stack) do
		if holder == e.layer or holder:IsDescendantOf(e.layer) then
			if not best or e.z >= best.z then
				best = e
			end
		end
	end
	if best and not best.onTabStep then
		best.onTabStep = stepFn
	end
end

------------------------------------------------------------ ações do controle (Input Action System + fallback)

local function focusedTextBox(): boolean
	local ok, tb = pcall(function()
		return UserInputService:GetFocusedTextBox()
	end)
	return ok and tb ~= nil
end

function Console.triggerBack(): boolean
	if focusedTextBox() then
		return false
	end
	local top = topEntry()
	if top and top.onBack then
		top.onBack()
		return true
	end
	return false
end

function Console.triggerConfirm(): boolean
	if focusedTextBox() then
		return false
	end
	local top = topEntry()
	if top and top.onConfirm then
		-- Se o jogador estiver com o botão "Pular" selecionado nas setas, deixa o próprio botão agir
		local sel: GuiObject? = nil
		pcall(function()
			sel = GuiService.SelectedObject
		end)
		if sel and sel:IsDescendantOf(top.layer) then
			return false
		end
		top.onConfirm()
		return true
	end
	return false
end

function Console.triggerTab(delta: number): boolean
	if focusedTextBox() then
		return false
	end
	local top = topEntry()
	if top then
		if top.onTabStep then
			top.onTabStep(delta)
			return true
		end
		return false
	end
	local hud = hudBindings
	if hud and hud.canAct() then
		if delta < 0 then
			hud.auto()
		else
			hud.speed()
		end
		return true
	end
	return false
end

local function triggerHudAction(which: string): boolean
	if focusedTextBox() or topEntry() ~= nil then
		return false
	end
	local hud = hudBindings
	if not hud or not hud.canAct() then
		return false
	end
	if which == "summon" then
		hud.summon()
	elseif which == "heroes" then
		hud.heroes()
	elseif which == "pause" then
		hud.pause()
	elseif which == "ult" then
		hud.ult()
	end
	return true
end

local initialized = false

function Console.init()
	if initialized then
		return
	end
	initialized = true
	lastGamepad = Console.isGamepad()

	pcall(function()
		UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(checkModeChanged)
	end)

	-- Tenta registrar via Input Action System moderno (InputContext -> InputAction -> InputBinding)
	local iasOk = pcall(function()
		local ctx = Instance.new("InputContext")
		ctx.Name = "ConsoleInputContext"
		ctx.Enabled = true
		ctx.Sink = false
		local probe = Instance.new("InputAction")
		local _ = (probe :: any).Pressed:Connect(function() end)
		probe:Destroy()

		local function bindAction(name: string, keys: { Enum.KeyCode }, fn: () -> ())
			local act = Instance.new("InputAction")
			act.Name = name
			act.Type = Enum.InputActionType.Bool
			act.Enabled = true
			for i, key in ipairs(keys) do
				local b = Instance.new("InputBinding")
				b.Name = `Bind{i}`
				b.KeyCode = key
				b.Parent = act
			end
			act.Parent = ctx
			;(act :: any).Pressed:Connect(fn)
		end

		bindAction("Back", { Enum.KeyCode.ButtonB }, function()
			Console.triggerBack()
		end)
		bindAction("ConfirmOverlay", { Enum.KeyCode.ButtonA }, function()
			Console.triggerConfirm()
		end)
		bindAction("PrevTabOrAuto", { Enum.KeyCode.ButtonL1 }, function()
			Console.triggerTab(-1)
		end)
		bindAction("NextTabOrSpeed", { Enum.KeyCode.ButtonR1 }, function()
			Console.triggerTab(1)
		end)
		bindAction("OpenSummon", { Enum.KeyCode.ButtonY }, function()
			triggerHudAction("summon")
		end)
		bindAction("OpenHeroes", { Enum.KeyCode.ButtonX }, function()
			triggerHudAction("heroes")
		end)
		bindAction("BattlePause", { Enum.KeyCode.ButtonL2 }, function()
			triggerHudAction("pause")
		end)
		bindAction("BattleUlt", { Enum.KeyCode.ButtonR2 }, function()
			triggerHudAction("ult")
		end)
		-- a documentação do Input Action System guarda os contextos numa pasta Inputs do ReplicatedStorage
		-- (criada aqui pelo cliente, ela só existe para este jogador)
		local ReplicatedStorage = game:GetService("ReplicatedStorage")
		local folder = ReplicatedStorage:FindFirstChild("Inputs")
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = "Inputs"
			folder.Parent = ReplicatedStorage
		end
		ctx.Parent = folder
	end)

	-- Monitora entradas para acordar o foco nas setas/analógico e servir de fallback onde IAS não existe (ex.: Lune)
	UserInputService.InputBegan:Connect(function(input: InputObject)
		local gp = isGamepadInput(input.UserInputType)
		if gp and forcedGamepad ~= true then
			forcedGamepad = true
			checkModeChanged()
		elseif not gp and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			if forcedGamepad ~= nil then
				forcedGamepad = false
				checkModeChanged()
			end
		end

		local key = input.KeyCode
		if key == Enum.KeyCode.DPadUp or key == Enum.KeyCode.DPadDown or key == Enum.KeyCode.DPadLeft or key == Enum.KeyCode.DPadRight then
			local sel: GuiObject? = nil
			pcall(function()
				sel = GuiService.SelectedObject
			end)
			if not sel or not isAlive(sel) then
				Console.focusTop(true)
			end
		end

		if not iasOk then
			if key == Enum.KeyCode.ButtonB then
				Console.triggerBack()
			elseif key == Enum.KeyCode.ButtonA then
				Console.triggerConfirm()
			elseif key == Enum.KeyCode.ButtonL1 then
				Console.triggerTab(-1)
			elseif key == Enum.KeyCode.ButtonR1 then
				Console.triggerTab(1)
			elseif key == Enum.KeyCode.ButtonY then
				triggerHudAction("summon")
			elseif key == Enum.KeyCode.ButtonX then
				triggerHudAction("heroes")
			elseif key == Enum.KeyCode.ButtonL2 then
				triggerHudAction("pause")
			elseif key == Enum.KeyCode.ButtonR2 then
				triggerHudAction("ult")
			end
		end
	end)
end

-- Permite aos testes forçarem o modo controle sem depender de hardware conectado
function Console._setTestGamepad(on: boolean?)
	forcedGamepad = on
	checkModeChanged()
end

return Console
