-- Liga o servidor e o cliente num Roblox de mentira (Instances do Lune, relógio e DataStore falsos).
-- Pega erro de execução e propriedade que não existe; não substitui o teste no Studio.
-- Uso (dentro de roblox/):  .tools/lune run tests/smoke [pasta para salvar as telas] [tamanho da tela, como 844x390] [largura dos botões do Roblox]
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local serde = require("@lune/serde")
local rbx = require("@lune/roblox")

local OUT = process.args[1]
local PHONE = process.env.CELULAR ~= nil
local TOPBAR = tonumber(process.args[3] or "110") :: number
local SCREEN_W, SCREEN_H = string.match(process.args[2] or "1280x720", "(%d+)x(%d+)")
local SCREEN = rbx.Vector2.new(tonumber(SCREEN_W), tonumber(SCREEN_H))
local SCALE = math.min(SCREEN.X / 1280, SCREEN.Y / 720)
local CORNER = (SCREEN - rbx.Vector2.new(1280, 720) * SCALE) / 2 -- canto do palco na tela
local clock = 1000
local problems = {}
local function check(name: string, ok: any, extra: any?)
	print(`{if ok then "ok  " else "ERRO"} {name}{if extra and not ok then `: {extra}` else ""}`)
	if not ok then
		table.insert(problems, name)
	end
end

------------------------------------------------------------ relógio e tarefas
local queue = {}
local function resume(co, ...)
	local ok, err = coroutine.resume(co, ...)
	if not ok then
		check("tarefa sem erro", false, tostring(err))
	end
end
local fakeTask = {}
function fakeTask.spawn(f, ...)
	local co = if type(f) == "thread" then f else coroutine.create(f)
	resume(co, ...)
	return co
end
function fakeTask.delay(s, f, ...)
	local args = table.pack(...)
	table.insert(queue, { at = clock + s, co = coroutine.create(f), args = args })
end
function fakeTask.wait(s)
	table.insert(queue, { at = clock + (s or 1 / 60), co = coroutine.running(), args = table.pack(s or 1 / 60) })
	return coroutine.yield()
end
local function runQueue()
	local due, later = {}, {}
	for _, q in ipairs(queue) do
		table.insert(if q.at <= clock then due else later, q)
	end
	queue = later
	for _, q in ipairs(due) do
		resume(q.co, table.unpack(q.args, 1, q.args.n))
	end
end

------------------------------------------------------------ sinais
local function signal()
	local s = { list = {} }
	function s:Connect(f)
		table.insert(s.list, f)
		return { Disconnect = function() end }
	end
	function s:Fire(...)
		for _, f in ipairs(table.clone(s.list)) do
			fakeTask.spawn(f, ...)
		end
	end
	return s
end
local extra = {} -- instância → sinais e valores falsos
local function slot(o, name, make)
	extra[o] = extra[o] or {}
	if extra[o][name] == nil then
		extra[o][name] = make()
	end
	return extra[o][name]
end
for _, p in ipairs({ { "GuiButton", "Activated" }, { "GuiButton", "MouseButton1Down" }, { "GuiButton", "MouseButton1Up" }, { "GuiObject", "MouseLeave" }, { "GuiObject", "MouseEnter" }, { "GuiObject", "InputBegan" }, { "BindableEvent", "Event" }, { "RemoteEvent", "OnClientEvent" } }) do
	rbx.implementProperty(p[1], p[2], function(o)
		return slot(o, p[2], signal)
	end)
end
rbx.implementMethod("Instance", "GetPropertyChangedSignal", function()
	return signal()
end)
rbx.implementMethod("Instance", "WaitForChild", function(o, name)
	return o:FindFirstChild(name)
end)
local played: { [string]: number } = {} -- trecho do arquivo (ou música) → vezes que tocou
rbx.implementMethod("Sound", "Play", function(o)
	local key = if o.Looped then o.SoundId else string.format("%.4f", o.TimePosition)
	played[key] = (played[key] or 0) + 1
end)
rbx.implementMethod("Sound", "Stop", function() end)
rbx.implementMethod("BindableEvent", "Fire", function(o, ...)
	slot(o, "Event", signal):Fire(...)
end)

-- o que passa pelos canais perde funções e metatables, como no Roblox; tabela com chaves misturadas é erro
local sent = { n = 0, bytes = 0 }
local function wire(v: any, path: string): any
	if type(v) ~= "table" then
		assert(type(v) ~= "function" and type(v) ~= "userdata", `{path}: {type(v)} não atravessa a rede`)
		return v
	end
	local out, n, strings = {}, 0, false
	for k, x in pairs(v) do
		if type(k) == "string" then
			strings = true
		else
			n += 1
		end
		out[k] = wire(x, `{path}.{k}`)
	end
	assert(not (strings and n > 0), `{path}: chaves misturadas`)
	assert(n == #v, `{path}: lista com buraco`)
	return out
end
rbx.implementMethod("RemoteEvent", "FireClient", function(o, _player, kind, data)
	local copy = wire(data, kind)
	sent.n += 1
	fakeTask.delay(0.06, function() -- atraso da internet
		slot(o, "OnClientEvent", signal):Fire(kind, copy)
	end)
end)
rbx.implementProperty("RemoteFunction", "OnServerInvoke", function(o)
	return slot(o, "invoke", function()
		return {}
	end).f
end, function(o, f)
	slot(o, "invoke", function()
		return {}
	end).f = f
end)

------------------------------------------------------------ serviços
local disk: { [string]: any } = {}
local storeDown = false
local kicked: string? = nil
local isStudio = false
local closing = {}
local market: any = { owned = {}, prompts = {}, policyDown = false, restricted = false } -- compras em Robux de mentira
local robuxIds = "return { gems_1 = 101, gems_2 = 102, speed3 = 201, vip = 202, op_tungtung = 103, skin_tralalero = 104 }"

local function newPlayer(): any
	local p = { UserId = 42, DisplayName = "Jogador", Parent = true, Idled = signal() }
	local gui = rbx.Instance.new("Folder")
	function p:Kick(msg)
		kicked = msg
		p.Parent = nil
	end
	function p:WaitForChild()
		return gui
	end
	p.attrs = {}
	function p:SetAttribute(k, v)
		p.attrs[k] = v
	end
	function p:GetAttribute(k)
		return p.attrs[k]
	end
	p.gui = gui
	return p
end

-- os arquivos são lidos antes: no Lune a leitura espera, e isso bagunçaria as tarefas falsas
local sources = {}
local function readAll(dir: string)
	for _, name in ipairs(fs.readDir(dir)) do
		local path = `{dir}/{name}`
		if fs.isDir(path) then
			readAll(path)
		else
			sources[string.match(path, "^[^%.]+") :: string] = fs.readFile(path)
		end
	end
end
readAll("src")

local imageIds = "return {"
for _, name in ipairs(fs.readDir("build/images")) do
	local id = string.match(name, "^(.+)%.png$")
	imageIds ..= `["{id}"]="img:{id}",`
end
imageIds ..= "}"

local caller: any = nil
-- Shared.Core.Save → src/shared/Core/Save
local function node(path: string): any
	return setmetatable({ path = path }, { __index = function(_, k)
		return node(`{path}/{k}`)
	end })
end
rbx.implementMethod("Folder", "WaitForChild", function(o, name)
	return if name == "Shared" then node("src/shared") else o:FindFirstChild(name)
end)
rbx.implementMethod("RemoteFunction", "InvokeServer", function(o, name, value)
	fakeTask.wait(0.06)
	local r = wire(slot(o, "invoke", function()
		return {}
	end).f(caller, name, value), "resposta")
	fakeTask.wait(0.06)
	return r
end)

local function newWorld(jobId: string, player: any): any
	local replicated = rbx.Instance.new("Folder")
	caller = player
	local W: any = { inputChanged = signal(), inputEnded = signal(), heartbeat = signal(), render = signal(), added = signal(), removing = signal(), replicated = replicated, list = {} }
	local services: { [string]: any } = {
		Players = { PlayerAdded = W.added, PlayerRemoving = W.removing, LocalPlayer = player, GetPlayers = function()
			return W.list
		end, GetPlayerByUserId = function(_, id)
			return if W.list[1] and W.list[1].UserId == id then W.list[1] else nil
		end },
		RunService = { Heartbeat = W.heartbeat, RenderStepped = W.render, IsStudio = function()
			return isStudio
		end },
		PolicyService = { GetPolicyInfoForPlayerAsync = function()
			fakeTask.wait(0.1)
			assert(not market.policyDown, "sem resposta")
			return { ArePaidRandomItemsRestricted = market.restricted }
		end },
		MarketplaceService = {
			PromptGamePassPurchaseFinished = signal(),
			PromptProductPurchase = function(_, _, id)
				table.insert(market.prompts, id)
			end,
			PromptGamePassPurchase = function(_, _, id)
				table.insert(market.prompts, id)
			end,
			UserOwnsGamePassAsync = function(_, _, id)
				fakeTask.wait(0.1)
				return market.owned[id] == true
			end,
		},
		GuiService = {
			TopbarInset = rbx.Rect.new(TOPBAR, 0, SCREEN.X, 58),
			SelectedObject = nil,
			GetPropertyChangedSignal = signal,
			IsTenFootInterface = function()
				return W.tenFoot == true
			end,
		},
		GamepadService = {
			GamepadCursorEnabled = false,
			EnableGamepadCursor = function(self, target)
				self.GamepadCursorEnabled = true
				self.lastTarget = target
			end,
			DisableGamepadCursor = function(self)
				self.GamepadCursorEnabled = false
			end,
		},
		-- CELULAR=1 roda como celular (toque, sem teclado): usa as animações leves
		UserInputService = {
			InputBegan = signal(),
			InputChanged = W.inputChanged,
			InputEnded = W.inputEnded,
			TouchEnabled = PHONE,
			KeyboardEnabled = not PHONE,
			GamepadEnabled = false,
			PreferredInput = nil,
			GetPropertyChangedSignal = signal,
			GetFocusedTextBox = function()
				return nil
			end,
			GetStringForKeyCode = function(_, key)
				if W.ps4 then
					local map = {
						[rbx.Enum.KeyCode.ButtonA] = "ButtonCross",
						[rbx.Enum.KeyCode.ButtonB] = "ButtonCircle",
						[rbx.Enum.KeyCode.ButtonX] = "ButtonSquare",
						[rbx.Enum.KeyCode.ButtonY] = "ButtonTriangle",
					}
					return map[key] or key.Name
				end
				return key.Name
			end,
		},
		TeleportService = { TeleportAsync = function(_, _placeId, list)
			W.teleported = (W.teleported or 0) + #list
		end },
		SoundService = rbx.Instance.new("Folder"),
		StarterGui = { SetCoreGuiEnabled = function(_, kind, on)
			W.coreGui = W.coreGui or {}
			W.coreGui[kind] = on
		end, SetCore = function() end },
		ContentProvider = { PreloadAsync = function()
			fakeTask.wait(0.3)
		end },
		TweenService = { Create = function(_, o, _, goal)
			return { Cancel = function() end, Completed = { Once = function() end }, Play = function()
				for k, v in pairs(goal) do
					o[k] = v
				end
			end }
		end },
		DataStoreService = { GetDataStore = function()
			return { UpdateAsync = function(_, key, fn)
				fakeTask.wait(0.1)
				if storeDown then
					error("503 fora do ar")
				end
				local new = fn(if disk[key] then serde.decode("json", disk[key]) else nil)
				if new ~= nil then
					disk[key] = serde.encode("json", wire(new, "save"))
				end
			end }
		end },
	}

	local cache = {}
	local env: any
	local function load(path: string): any
		if cache[path] == nil then
			local dir = string.match(path, "^(.*)/[^/]+$")
			local scoped = table.clone(env)
			scoped.require = function(what)
				if type(what) == "string" then
					local full = `{dir}/{string.sub(what, 1, 2) == "./" and string.sub(what, 3) or what}`
					full = string.gsub(full, "[^/]+/%.%./", "")
					return load(full)
				end
				return load(what.path)
			end
			local code = assert(sources[path], path)
			if path == "src/shared/Data/ImageIds" then -- finge que todas as imagens já foram enviadas
				code = imageIds
			end
			if path == "src/shared/Data/AudioIds" then
				code = "return setmetatable({ sfx = 'som:sfx' }, { __index = function(_, k) return 'som:' .. k end })"
			end
			if path == "src/shared/Data/RobuxIds" then
				code = robuxIds
			end
			-- o Lune não calcula o tamanho final das telas
			code = string.gsub(code, "[%w%.]+%.AbsoluteSize", `Vector2.new({SCREEN.X}, {SCREEN.Y})`)
			code = string.gsub(code, "[%w%.]+%.AbsolutePosition", `Vector2.new({CORNER.X}, {CORNER.Y})`)
			local f = luau.load(luau.compile(code), { debugName = path, environment = scoped, injectGlobals = true })
			local r = f()
			cache[path] = if r == nil then true else r
		end
		return cache[path]
	end
	services.ReplicatedStorage = replicated
	W.market = services.MarketplaceService
	W.uis = services.UserInputService
	W.guiService = services.GuiService
	W.gamepad = services.GamepadService
	env = {
		game = { JobId = jobId, GetService = function(_, n)
			return assert(services[n], n)
		end, BindToClose = function(_, f)
			table.insert(closing, f)
		end },
		task = fakeTask,
		workspace = { GetServerTimeNow = function()
			return 1.7e9 + clock
		end },
		os = { clock = function()
			return clock
		end, time = function()
			return math.floor(1.7e9 + clock)
		end },
		DateTime = { now = function()
			return { UnixTimestampMillis = math.floor((1.7e9 + clock) * 1000) }
		end },
		Random = { new = function()
			return { NextInteger = function(_, a, b)
				return math.floor(a + math.random() * (b - a))
			end, NextNumber = function()
				return math.random()
			end }
		end },
		TweenInfo = { new = function() end },
		warn = function(...)
			if not storeDown then
				print("warn", ...)
			end
		end,
	}
	for _, n in ipairs({ "Instance", "UDim2", "UDim", "Vector2", "Color3", "ColorSequence", "ColorSequenceKeypoint", "NumberSequence", "NumberSequenceKeypoint", "Font", "Enum", "Rect" }) do
		env[n] = rbx[n]
	end
	W.load = load
	W.join = function()
		table.insert(W.list, player)
		W.added:Fire(player)
	end
	W.leave = function()
		player.Parent = nil
		W.list = {}
		W.removing:Fire(player)
	end
	return W
end

local function run(W: any, seconds: number, each: (() -> ())?)
	for _ = 1, math.floor(seconds * 60) do
		clock += 1 / 60
		runQueue()
		W.heartbeat:Fire(1 / 60)
		W.render:Fire(1 / 60)
		if each then
			each()
		end
	end
end

------------------------------------------------------------ foto da tela, desenhada depois por tools/roblox/shot.py
local function c3(c): any
	return { c.R, c.G, c.B }
end
local function dump(o: any): any
	local n: any = { class = o.ClassName, kids = {} }
	if o:IsA("GuiObject") then
		if not o.Visible then
			return nil
		end
		local p, s = o.Position, o.Size
		n.pos = { p.X.Scale, p.X.Offset, p.Y.Scale, p.Y.Offset }
		n.size = { s.X.Scale, s.X.Offset, s.Y.Scale, s.Y.Offset }
		n.anchor = { o.AnchorPoint.X, o.AnchorPoint.Y }
		n.z, n.rot, n.clip = o.ZIndex, o.Rotation, o.ClipsDescendants
		n.bg, n.bgT = c3(o.BackgroundColor3), o.BackgroundTransparency
		if o:IsA("ImageLabel") then
			n.image, n.tint, n.imgT = o.Image, c3(o.ImageColor3), o.ImageTransparency
			n.rect = { o.ImageRectOffset.X, o.ImageRectOffset.Y, o.ImageRectSize.X, o.ImageRectSize.Y }
		elseif o:IsA("TextLabel") then
			n.text, n.textSize, n.textC, n.textT = o.Text, o.TextSize, c3(o.TextColor3), o.TextTransparency
			n.align, n.wrap = o.TextXAlignment.Name, o.TextWrapped
			n.font = o.FontFace.Family
			n.scaled = o.TextScaled
			local limit = o:FindFirstChildOfClass("UITextSizeConstraint")
			if limit then
				n.maxText = limit.MaxTextSize
			end
			if o.MaxVisibleGraphemes >= 0 then
				n.text = string.sub(n.text, 1, (utf8.offset(n.text, o.MaxVisibleGraphemes + 1) or #n.text + 1) - 1)
			end
			if o.TextYAlignment == rbx.Enum.TextYAlignment.Top then
				n.top = true
			end
		elseif o:IsA("TextBox") then
			n.text, n.textSize, n.textC, n.textT = if o.Text == "" then o.PlaceholderText else o.Text, o.TextSize, c3(o.TextColor3), 0
			n.align, n.wrap = o.TextXAlignment.Name, false
		end
		if o:IsA("ImageLabel") and o.ScaleType == rbx.Enum.ScaleType.Tile then
			n.tile = o.TileSize.X.Offset
		end
	elseif o:IsA("UIScale") then
		n.scale = o.Scale
	elseif o:IsA("UICorner") then
		n.corner = o.CornerRadius.Scale
		n.cornerPx = o.CornerRadius.Offset
	elseif (o:IsA("UIStroke") or o:IsA("UIGradient")) and not o.Enabled then
		return nil
	elseif o:IsA("UIStroke") then
		n.strokeT = o.Transparency
		n.thickness, n.color = o.Thickness, c3(o.Color)
	elseif o:IsA("UIGradient") then
		n.keys, n.rot = {}, o.Rotation
		for _, k in ipairs(o.Color.Keypoints) do
			table.insert(n.keys, { k.Time, c3(k.Value) })
		end
		n.fade = {}
		for _, k in ipairs(o.Transparency.Keypoints) do
			table.insert(n.fade, { k.Time, k.Value })
		end
	end
	for _, k in ipairs(o:GetChildren()) do
		local d = dump(k)
		if d then
			table.insert(n.kids, d)
		end
	end
	return n
end
local function shot(player: any, name: string)
	if OUT then
		local picture = dump(player.gui:FindFirstChild("Jogo"):FindFirstChild("Palco"))
		picture.window = { SCREEN.X / SCALE, SCREEN.Y / SCALE } -- a tela e os botões do Roblox, em medidas do palco
		picture.topbar = { TOPBAR / SCALE, 58 / SCALE }
		fs.writeFile(`{OUT}/{name}.json`, serde.encode("json", picture))
	end
end

------------------------------------------------------------ roteiro
local function count(o: any): number
	return #o:GetDescendants()
end
local function saved(): any
	return serde.decode("json", disk.p_42)
end

local W: any, palco: any
local function shown(o: any): boolean
	while o and o ~= palco do
		if o:IsA("GuiObject") and not o.Visible then
			return false
		end
		o = o.Parent
	end
	return true
end
-- Todos os objetos na ordem em que aparecem na árvore (o GetDescendants do Lune não segue essa ordem)
local function walk(o: any, out: { any }): { any }
	for _, k in ipairs(o:GetChildren()) do
		table.insert(out, k)
		walk(k, out)
	end
	return out
end
-- Toca no último botão (o de cima) que tem esse texto
local function tap(text: string, wait: number?, first: boolean?): boolean
	local found: any = nil
	for _, o in ipairs(walk(palco, {})) do
		if o:IsA("TextLabel") and o.Text == text and shown(o) and not (first and found) then
			local at = o
			while at and at ~= palco do
				local b = at:FindFirstChildOfClass("TextButton")
				if b and b.Text == "" and b.ZIndex == 50 then
					found = b
					break
				end
				at = at.Parent
			end
		end
	end
	if not found then
		check(`botão "{text}" na tela`, false)
		return false
	end
	slot(found, "Activated", signal):Fire()
	run(W, wait or 0.5)
	return true
end
local function has(text: string): boolean
	for _, o in ipairs(walk(palco, {})) do
		if o:IsA("TextLabel") and o.Text == text and shown(o) then
			return true
		end
	end
	return false
end
local function ask(name, value): any
	local r
	fakeTask.spawn(function()
		r = W.replicated:FindFirstChild("Remotes"):FindFirstChild("Action"):InvokeServer(name, value)
	end)
	run(W, 0.5)
	return r
end


-- Conta que já tem time: o trio que o resto deste roteiro usa
local TRIO = { "tungtung", "tralalero", "bombardiro" }
local function withTrio(w: any, f: () -> ())
	local start = w.load("src/shared/Data/Balance").start
	local heroes, team, free = start.heroes, start.team, start.freeSummons
	start.heroes, start.team, start.freeSummons = TRIO, { "tralalero", "tungtung", "bombardiro", false }, 3
	f()
	start.heroes, start.team, start.freeSummons = heroes, team, free
end
local function owned(s: any): number
	local n = 0
	for _ in pairs(s.heroes) do
		n += 1
	end
	return n
end

-- 1. conta nova: sem nenhum herói, 3 giros grátis decidem o time
local p0 = newPlayer()
W = newWorld("servidor-0", p0)
W.load("src/server/Main")
W.join()
fakeTask.spawn(W.load, "src/client/Main")
run(W, 1.5)
palco = p0.gui:FindFirstChild("Jogo"):FindFirstChild("Palco")
shot(p0, "0a-caixas")
local new0 = W.load("src/server/PlayerData").get(p0)
check("conta nova começa sem nenhum herói", owned(new0) == 0 and #W.load("src/shared/Core/Save").activeTeamSpecs(new0, W.load("src/shared/Data/Roster")) == 0)
check("tela dos giros abre sozinha, sem o menu", has("ABRIR!") and has("Girar grátis (3)") and not has("Invocar") and not has("Bolsa"))
for name, value in pairs({ summon = { banner = "standard", count = 1, luck = 1, free = true }, speed = 2, claimGift = 1, startStage = { chapter = 1, stage = 1 }, auto = false, finishStarter = 1 } :: any) do
	check(`{name} antes de ter time é recusado`, ask(name, value).ok == false)
end
tap("ABRIR!", 1.2)
shot(p0, "0b-caixa-caindo")
run(W, 4)
shot(p0, "0c-primeiro")
check("primeiro giro: 1 herói, gravado na hora", owned(new0) == 1 and #saved().data.starter.results == 1)
tap("Continuar", 0.6)
shot(p0, "0d-falta-dois")
check("a tela conta os giros que faltam", has("Girar grátis (2)"))
run(W, 8)
check("sem time ainda não há luta", new0.stats.wavesWon == 0)
W.leave()
run(W, 3)
local firstId = new0.starter.results[1].heroId

-- sai no meio e volta: continua de onde parou, com o mesmo herói
local p1 = newPlayer()
W = newWorld("servidor-1", p1)
W.load("src/server/Main")
W.join()
fakeTask.spawn(W.load, "src/client/Main")
run(W, 1.5)
palco = p1.gui:FindFirstChild("Jogo"):FindFirstChild("Palco")
local new1 = W.load("src/server/PlayerData").get(p1)
check("sair e voltar não dá outra chance", owned(new1) == 1 and new1.heroes[firstId] ~= nil and has("Girar grátis (2)"))
tap("Girar grátis (2)", 6)
tap("Continuar", 0.6)
shot(p1, "0e-falta-um")
tap("Girar grátis (1)", 6)
shot(p1, "0f-ultimo")
tap("Ver meu time", 0.6)
shot(p1, "0g-time")
check("3 giros: 3 heróis diferentes", owned(new1) == 3 and #new1.starter.results == 3)
check("4º giro é recusado", ask("spinStarter").ok == false and owned(new1) == 3)
check("gemas e invocações grátis não mudaram", new1.wallet.gems == 500 and new1.freeSummons == 0)
tap("Começar a jogar", 2)
shot(p1, "0h-luta")
check("time formado com os 3, tutorial em jogar", #W.load("src/server/Session").teamSpecs(new1) == 3 and new1.story.tutorial == "play" and new1.starter.done)
check("menu aparece e nenhuma janela abre por cima", has("Invocar") and has("Bolsa") and not has(W.load("src/shared/Text").t("gift.claim")))
check("giros acabaram de vez", ask("spinStarter").ok == false and ask("finishStarter").ok == false)
run(W, 40)
shot(p1, "0i-luta-depois")
check("o time sorteado luta", new1.stats.wavesWon > 0, new1.stats.wavesWon)

-- as regras, em muitas contas
do
	local Starter, Save = W.load("src/shared/Core/Starter"), W.load("src/shared/Core/Save")
	local Game = W.load("src/shared/Game")
	local ctx = { roster = Game.roster, manifestIds = Game.manifestIds, balance = Game.balance, now = 0 }
	local ok, seen = true, {}
	for i = 1, 400 do
		local s = Save.createNewSave(Game.balance, 0, i * 7919)
		while Starter.spin(s, ctx) do
		end
		for _, r in ipairs(s.starter.results) do
			seen[r.rarity] = (seen[r.rarity] or 0) + 1
		end
		ok = ok and owned(s) == 3 and s.wallet.gems == 500 and s.freeSummons == 0 and Starter.finish(s, Game.roster, Game.balance) and #Save.activeTeamSpecs(s, Game.roster) == 3
	end
	check("400 contas novas: sempre 3 heróis diferentes no time", ok)
	local line = ""
	for k, v in pairs(seen) do
		line ..= ` {k} {v / 12}%`
	end
	print(`     raridades do time inicial:{line}`)
	check("as chances são as normais: Mítico é raro", (seen.Mitico or 0) / 1200 < 0.02 and ((seen.Comum or 0) + (seen.Raro or 0)) / 1200 > 0.8)
	local old = Save.createNewSave(Game.balance, 0, 1)
	old.saveVersion, old.starter, old.heroes = 1, nil, { tungtung = { level = 9, seals = 0, copies = 1 } }
	old = Save.migrateSave(old, Game.balance, 0)
	check("conta antiga fica com os heróis que tinha", not Starter.needed(old) and old.heroes.tungtung.level == 9)
end

-- dinheiro infinito: só a conta do desenvolvedor, no Studio ou não
do
	local Wallet, Balance = W.load("src/shared/Core/Wallet"), W.load("src/shared/Data/Balance")
	local devs = W.load("src/server/Developers")
	local function infinite(s: any): boolean
		return Wallet.funds(s, "gold", Balance) == math.huge and Wallet.funds(s, "gems", Balance) == math.huge
	end
	check("jogador comum não tem dinheiro infinito", not infinite(new1) and new1.endless == nil)
	check("só uma conta de desenvolvedor", devs[2433677116] == true and next(devs, next(devs)) == nil)
	local data = W.load("src/server/PlayerData")
	devs[p1.UserId] = true
	data.reset(p1)
	check("conta do desenvolvedor tem dinheiro infinito", infinite(data.get(p1)) and data.public(p1).endless == true)
	devs[p1.UserId] = nil
	data.reset(p1)
	check("fora da lista, volta ao normal", not infinite(data.get(p1)))
	local recording = W.load("src/server/Gravacao")
	devs[p1.UserId], recording[p1.UserId] = true, "teste"
	data.reset(p1)
	check("modo gravação: o desenvolvedor entra sem dinheiro infinito", not infinite(data.get(p1)) and data.public(p1).endless == nil)
	devs[p1.UserId], recording[p1.UserId] = nil, nil
	data.reset(p1)
	local gifts = W.load("src/server/Brindes")
	check("brindes só para as contas da lista", gifts[2433677116] ~= nil and gifts[9262995887] ~= nil)
	gifts[p1.UserId] = gifts[2433677116]
	data.reset(p1)
	local Store, Skins = W.load("src/shared/Core/Store"), W.load("src/shared/Core/Skins")
	local s = data.get(p1)
	local all = true
	for _, def in ipairs(Skins.LIST) do
		if Skins.ready(def.id) and not Skins.owned(s)[def.id] then all = false end
	end
	check("brinde: passe, velocidade 5x e skins", s.store.passes.vip and Store.maxSpeed(s) == 5 and all and not infinite(s))
	gifts[p1.UserId] = nil
	s.store.passes, s.store.skins = {}, {} -- o brinde fica no progresso; aqui limpa para o resto do roteiro
	data.reset(p1)
	check("sem brinde, sem passe", not data.get(p1).store.passes.vip and Store.maxSpeed(data.get(p1)) == 2)
end

-- daqui em diante, uma conta com o trio
withTrio(W, function()
	W.load("src/server/PlayerData").reset(p1)
end)
W.load("src/server/Session").restart(p1)
run(W, 1.1)
shot(p1, "1-entrada")
run(W, 1.6)
shot(p1, "2-luta")
run(W, 100)
shot(p1, "3-depois")
local PlayerData = W.load("src/server/PlayerData")
local save = PlayerData.get(p1)
check("luta rendeu ondas e ouro", save.stats.wavesWon > 3 and save.wallet.gold > 1000, `{save.stats.wavesWon} ondas`)
-- 2. pedidos válidos e inválidos
check("velocidade 2× é grátis", ask("speed", 2).ok)
for _, n in ipairs({ 3, 4, 5 }) do
	check(`velocidade {n}× sem passe é recusada`, ask("speed", n).ok == false)
end
for _, bad in ipairs({ 0 / 0, math.huge, -1, 1.5, "x", {}, 99 } :: { any }) do
	check(`velocidade {tostring(bad)} é recusada`, ask("speed", bad).ok == false)
	check(`especial {tostring(bad)} é recusado`, ask("ult", bad).ok == false)
end
check("pedido inexistente é recusado", ask("darGemas", 1e9).ok == false)
check("pausa", ask("pause", true).ok)
local before = save.stats.wavesWon
run(W, 30)
check("pausado não anda", save.stats.wavesWon == before)
check("continua", ask("pause", false).ok)
check("automática desliga", ask("auto", false).ok and save.settings.autoUlt == false)
local ults = 0
for _ = 1, 60 do
	for s = 0, 2 do
		if ask("ult", s).ok then
			ults += 1
			break
		end
	end
end
check("especial manual sai", ults > 0)
shot(p1, "4-manual")
save.store = nil
W.load("src/shared/Core/Store").grantRobux(save, "speed3", "recibo", 0)
local has3 = W.load("src/shared/Core/Store").maxSpeed(save) == 3
check("passe libera 3×", has3 and ask("speed", 3).ok)
ask("auto", true)

-- 3. invocação e heróis, tocando nos botões como o jogador
save.wallet.gems = 100000
save.story.tutorial = "summon"
ask("pause", false)
for _, bad in ipairs({
	5, "x", {}, { banner = "x", count = 1, luck = 1 }, { banner = "featured", count = 7, luck = 1 }, { banner = "featured", count = 0 / 0, luck = 1 },
	{ banner = "featured", count = 10, luck = 3 }, { banner = "featured", count = 10, luck = 1, free = true },
} :: { any }) do
	local g0, n0 = save.wallet.gems, save.stats.summons or 0
	local r = ask("summon", bad)
	check("invocação inválida: recusada e sem cobrar", r.ok == false and save.wallet.gems >= g0 and (save.stats.summons or 0) == n0)
end
run(W, 1)
shot(p1, "a0-seta")
tap("Invocar", 1)
shot(p1, "a1-destaque")
tap("Padrão", 1)
shot(p1, "a2-padrao")
tap("Lista completa", 1)
shot(p1, "a3-lista")
tap("Destaque", 1)
tap("×5", 0.5, true)
tap("Ver chances", 1)
shot(p1, "a4-chances")
tap("X")
tap("×1", 0.5, true)
local free0 = save.freeSummons
tap("Grátis ×1", 1.2)
shot(p1, "b1-caixa")
check("invocação grátis usada", save.freeSummons == free0 - 1 and save.stats.summons == 1)
run(W, 4)
shot(p1, "b2-carta")
tap("Fechar")
local gems0 = save.wallet.gems
-- garante um Lendário e um Mítico neste ×10, para ver as cartas raras
save.gacha.pityLegendary, save.gacha.pityMythic = 48, 140
tap("×10", 5)
check("×10 cobrado uma vez", gems0 - save.wallet.gems <= 350 and gems0 - save.wallet.gems > 250, gems0 - save.wallet.gems)
shot(p1, "b3-carta-x10")
tap("Pular >", 1)
shot(p1, "b4-resumo")
tap("Fechar")
save.gacha.pityMythic = 149
tap("Grátis ×1", 5)
shot(p1, "b5-mitico")
tap("Fechar")
tap("×50", 1)
tap("Pular >", 1)
shot(p1, "b6-x50")
tap("Fechar")
do -- "Abrir todas": as grátis de uma vez, sem gastar gemas
	local n0, gems = save.stats.summons, save.wallet.gems
	save.freeSummons = 7
	W.load("src/server/Session").sendState(p1)
	run(W, 1)
	shot(p1, "b6a-abrir-todas")
	check("botão Abrir todas aparece com o número", has("Abrir todas (7)") and has("Grátis ×1"))
	tap("Abrir todas (7)", 2)
	tap("Pular >", 1)
	shot(p1, "b6b-todas-abertas")
	check("abriu as 7 grátis de uma vez", save.freeSummons == 0 and save.stats.summons == n0 + 7 and save.wallet.gems >= gems, `{save.stats.summons - n0} {save.freeSummons} {save.wallet.gems - gems}`)
	tap("Fechar")
	save.freeSummons = 1
	check("grátis: mais do que tem é recusado", ask("summon", { banner = "standard", count = 2, free = true, luck = 1 }).ok == false and save.freeSummons == 1)
	check("grátis com Sorte é recusado", ask("summon", { banner = "standard", count = 1, free = true, luck = 2 }).ok == false)
	save.freeSummons = 0
	W.load("src/server/Session").sendState(p1)
	run(W, 0.5)
end
tap("Automática")
save.gacha.pityLegendary = 5
local n1 = save.stats.summons
tap("×10", 60)
shot(p1, "b7-automatica")
check("automática juntou rodadas e parou", save.stats.summons > n1 and not has("Parar"))
tap("Fechar")
tap("Automática")
save.wallet.gems = 10
W.load("src/server/Session").sendState(p1)
run(W, 25)
tap("×50", 1)
shot(p1, "b8-sem-gemas")
tap("Agora não")
tap("X", 1)
check("tutorial avançou para o time", save.story.tutorial == "team")

-- heróis
save.wallet.gold = 1e6
save.inventory.scroll_s = 500
local gold0 = save.heroes.tralalero
gold0.variants = { normal = true, gold = true, rainbow = true, cosmic = true }
gold0.variant = "rainbow"
save.heroes.tungtung.variants = { normal = true, gold = true }
save.heroes.tungtung.variant = "gold"
run(W, 25)
shot(p1, "c0-seta-time")
tap("Heróis", 1.5)
shot(p1, "c1-herois")
check("seletor de classe abre", tap("Todas as classes"))
shot(p1, "c2-seletor")
tap("Tanque")
shot(p1, "c3-filtro")
tap("Tanque", 0.5, true)
tap("Todas as classes")
tap("Time 2", 1)
check("time 2 vazio não pode ser usado", tap("Usar este time") and save.activeTeam == 0)
tap("Pôr no time", 1)
check("herói entrou no time 2", save.teams[2].slots[1] ~= false)
tap("Usar este time", 1)
check("time 2 em uso", save.activeTeam == 1)
tap("Remover", 1)
check("time em uso não fica vazio", save.teams[2].slots[1] ~= false)
tap("Time 1", 1)
tap("Usar este time", 1)
tap("Evoluir", 1)
shot(p1, "c4-evoluir")
local function levels(): number
	local n = 0
	for _, h in pairs(save.heroes) do
		n += h.level
	end
	return n
end
local lv = levels()
tap("+5", 1)
check("evoluiu 5 níveis e cobrou", levels() == lv + 5 and save.inventory.scroll_s < 500, `{lv} {levels()} {save.inventory.scroll_s}`)
tap("X")
tap("Detalhes", 1)
shot(p1, "c5-detalhes")
tap("X")
for _, a in ipairs({ "Ataque", "Especial", "Invocação", "Queda" }) do
	tap(a, 0.4)
end
shot(p1, "c6-animacao")
check("variante que não tem é recusada", ask("variant", { id = "tralalero", variant = "diamond" }).ok == false)
check("variante trocada", ask("variant", { id = "tralalero", variant = "cosmic" }).ok and save.heroes.tralalero.variant == "cosmic")
for _, bad in ipairs({ { team = 3, slot = 0, id = "tralalero" }, { team = 0, slot = 4, id = "tralalero" }, { team = 0, slot = 0, id = "naotem" }, { team = 0.5, slot = 0, id = "tralalero" }, 7 } :: { any }) do
	check("vaga inválida é recusada", ask("assignSlot", bad).ok == false)
end
do -- melhor time, no time 3 (o ativo fica como está para o resto do teste)
	local Heroes, G = W.load("src/shared/Core/Heroes"), W.load("src/shared/Game")
	local before = table.clone(save.teams[3].slots)
	local r = ask("bestTeam", 2)
	local best = Heroes.listOwned(save, G.roster, G.balance, { sort = "power" })
	local ok = r.ok and r.changed
	for i = 1, math.min(4, #best) do
		ok = ok and table.find(save.teams[3].slots, best[i].hero.id) ~= nil
	end
	check("melhor time põe os 4 de mais poder", ok, #best)
	local again = ask("bestTeam", 2)
	check("melhor time de novo não muda nada", again.ok and again.changed == false)
	check("melhor time inválido é recusado", ask("bestTeam", 3).ok == false and ask("bestTeam", "x").ok == false)
	save.teams[3].slots = before
end
check("evolução inválida é recusada", ask("levelUp", { id = "tralalero", times = -5 }).ok == false and ask("levelUp", { id = "naotem", times = 1 }).ok == false)

-- arrastar com o mouse da vaga 1 (frente esquerda) para a 4 (trás direita), e depois para a lista
local UIT = rbx.Enum.UserInputType
local function drag(id: string, fromSlot: boolean, x: number, y: number)
	local target: any = nil
	for o, sig in pairs(extra) do
		if sig.InputBegan and #sig.InputBegan.list > 0 and o.Parent and shown(o) then
			local inList = o:FindFirstAncestorWhichIsA("ScrollingFrame") ~= nil
			for _, l in ipairs(o.Parent:GetDescendants()) do
				if l:IsA("TextLabel") and l.Text == id and inList ~= fromSlot then
					target = o
				end
			end
		end
	end
	assert(target, id)
	local function at(kind, px, py)
		return { UserInputType = kind, Position = rbx.Vector3.new(CORNER.X + px * SCALE, CORNER.Y + py * SCALE, 0) }
	end
	slot(target, "InputBegan", signal):Fire(at(UIT.MouseButton1, 100, 100))
	W.inputChanged:Fire(at(UIT.MouseMovement, 140, 140))
	W.inputChanged:Fire(at(UIT.MouseMovement, x, y))
	run(W, 0.2)
	shot(p1, "c7-arrastando")
	W.inputEnded:Fire(at(UIT.MouseButton1, x, y))
	run(W, 0.5)
end
local names = {}
for _, h in ipairs(W.load("src/shared/Data/Roster")) do
	names[h.id] = h.name
end
local slots = save.teams[1].slots
local a, b = slots[1], slots[4]
drag(names[a], true, 60, 300) -- 4ª vaga = trás direita, embaixo à esquerda na tela
check("arrastar troca de vaga", slots[4] == a and slots[1] == b, `{slots[1]} {slots[4]}`)
drag(names[a], true, 300, 600)
check("arrastar para a lista tira do time", slots[4] == false)
drag(names[a], false, 400, 180)
check("arrastar da lista põe no time", slots[1] == a, `{slots[1]}`)
tap("Coleção", 1)
shot(p1, "c8-colecao")
tap("X", 1)
check("tutorial avançou para jogar", save.story.tutorial == "play")
run(W, 30)
shot(p1, "c9-luta-variantes")
local fighting = {}
for _, spec in ipairs(W.load("src/server/Session").teamSpecs(save)) do
	fighting[spec.hero.id] = true
end
check("time novo lutando", fighting[a] == true)
local least = math.huge
local function openClose()
	for _, name in ipairs({ "Invocar", "Heróis" }) do
		tap(name, 1)
		tap("X", 1)
	end
end
for _ = 1, 3 do
	openClose()
	least = math.min(least, count(p1.gui))
end
local after3 = math.huge
for _ = 1, 3 do
	openClose()
	after3 = math.min(after3, count(p1.gui))
end
check("abrir e fechar telas não acumula objetos", after3 < least + 60, `{least} → {after3}`)

check("nada para pegar nas Missões e oferta inventada recusada", ask("claimAll").ok == false and ask("buyOffer", "x").ok == false)
tap("Loja", 1)
shot(p1, "c9a-loja-aberta")
check("Loja abre desde o começo", not has("Bolsa"))
tap("X", 1)
check("Loja fecha", has("Bolsa"))
tap("Missões", 1)
shot(p1, "c9b-missoes-desde-o-comeco")
check("Missões abrem desde o começo", not has("Bolsa"))
tap("X", 1)
check("Missões fecham", has("Bolsa"))

-- 4. História: mapa, diálogo, fases, vitória, derrota, chefe e volta ao Infinito
for _, bad in ipairs({ { chapter = 1, stage = 2 }, { chapter = 2, stage = 1 }, { chapter = 0 / 0, stage = 1 }, { chapter = 1, stage = 11 }, { chapter = 1 }, 5 } :: { any }) do
	check("fase bloqueada ou inválida é recusada", ask("startStage", bad).ok == false)
end
check("sair sem estar numa fase é recusado", ask("leaveStory").ok == false)
check("diálogo inventado é recusado", ask("dialogSeen", "x").ok == false)
tap("Jogar", 1)
shot(p1, "d1-jogar")
tap("Modo História", 1.2)
shot(p1, "d2-mundo")
tap("Praia Tralala", 1.2)
shot(p1, "d3-capitulo")
tap("Lutar!", 1.3)
shot(p1, "d4-dialogo")
tap("Pular >>", 1)
check("diálogo marcado como visto", save.story.seen.c1_intro == true)
local wins0 = save.stats.wavesWon
run(W, 3)
shot(p1, "d5-fase")
check("menu some durante a fase", not has("Bolsa") and has("Sair"))
check("HUD mostra a fase", has("FASE 1-1"))
for _ = 1, 60 do
	if has("Próxima fase >") then
		break
	end
	run(W, 2)
end
run(W, 1)
shot(p1, "d6-vitoria")
check("fase vencida, tutorial completo, Infinito parado", save.story.stages["1-1"].clears == 1 and save.story.tutorial == "done" and save.stats.wavesWon == wins0)
check("contagem para ir sozinho à próxima fase", has("2…") or has("1…"))
run(W, 3)
check("foi sozinho para a próxima fase", has("FASE 1-2"))
check("ir sozinho: só aceita sim ou não", ask("storyAuto", "x").ok == false and ask("storyAuto", 1).ok == false)
check("ir sozinho pode ser desligado e religado", ask("storyAuto", false).ok and save.settings.storyAuto == false and ask("storyAuto", true).ok and save.settings.storyAuto == true)
tap("Sair", 0.5)
shot(p1, "d7-sair")
tap("Mapa", 1)
check("voltou ao mapa do capítulo", has(string.upper("Capítulo 1 · Praia Tralala")))
tap("Infinito", 1)
check("do capítulo direto para o Infinito", has("Bolsa"))
tap("Jogar", 1)
tap("Modo História", 1.2)
tap("Praia Tralala", 1.2)
tap("Lutar!", 1.3)
tap("Sair", 0.5)
tap("Infinito", 1)
check("da fase direto para o Infinito", has("Bolsa") and not has("FASE 1-2"))
for _ = 1, 10 do
	if save.stats.wavesWon == wins0 then
		run(W, 20)
	end
end
check("Infinito volta a render", save.stats.wavesWon > wins0)
local function play(stage: string)
	tap("Jogar", 1)
	tap("Modo História", 1)
	tap("Praia Tralala", 1)
	check(`fase {stage} já vem escolhida`, has(`FASE {stage}`))
	tap("Lutar!", 1)
end
local function untilText(a: string, b: string)
	for _ = 1, 120 do
		if has(a) or has(b) then
			return
		end
		run(W, 2)
	end
end
for s = 1, 9 do
	save.story.stages[`1-{s}`] = { stars = 1 + s % 3, clears = 1 }
end
local real = {}
for id, h in pairs(save.heroes) do
	real[id] = h.level
end
local VICTORY, DEFEAT = string.upper("Vitória!"), string.upper("Derrota…")
for id, h in pairs(save.heroes) do
	h.level = 30
end
save.inventory.scroll_s += 500
ask("levelUp", { id = "tralalero", times = 1 })
play("1-10")
run(W, 6)
shot(p1, "d8-chefe")
untilText("Pular >>", "nada")
tap("Pular >>", 2)
shot(p1, "d9-resgate")
check("chefe vencido", has(VICTORY) and save.story.stages["1-10"].clears == 1)
tap("Próximo capítulo >", 1.5)
shot(p1, "e3-capitulo2")
tap("< Mapa", 1)
shot(p1, "e4-mundo2")
for c = 2, 5 do
	for s = 1, if c == 5 then 9 else 10 do
		save.story.stages[`{c}-{s}`] = { stars = 3, clears = 1 }
	end
end
W.load("src/server/Session").sendState(p1)
tap("< Infinito", 1)
for _, h in pairs(save.heroes) do
	h.level = 1
end
tap("Jogar", 1)
tap("Modo História", 1)
tap("Céu Bombardiro", 1)
tap("Lutar!", 1)
untilText(DEFEAT, VICTORY)
run(W, 1)
shot(p1, "e5-derrota")
check("time fraco perde do chefe e nada é entregue", has(DEFEAT) and save.story.stages["5-10"] == nil)
tap("Tentar de novo", 3)
check("tentar de novo recomeça", has("FASE 5-10"))
untilText(DEFEAT, VICTORY)
run(W, 1)
tap("Infinito", 1.5)
check("do resultado direto para o Infinito", has("Bolsa") and not has(DEFEAT))
save.story.stages["5-10"] = { stars = 3, clears = 1 }
W.load("src/server/Session").sendState(p1)
tap("Jogar", 1)
tap("Modo História", 1)
check("com tudo vencido, o mapa abre no ciclo 2", has("< Ciclo anterior"))
shot(p1, "e6-ciclo2")
tap("< Ciclo anterior", 1)
check("ciclo 1 continua lá", has("Próximo ciclo >"))
tap("< Infinito", 1)
for id, h in pairs(save.heroes) do
	h.level = real[id] or h.level
end
run(W, 20)

-- 4b. Bolsa, Loja, Missões, Loja Premium e Configurações
local T = W.load("src/shared/Text").t
local Session = W.load("src/server/Session")
local cookies = {}
for _, def in ipairs(W.load("src/shared/Core/Items").ITEMS) do
	if def.use == "eat" then
		save.inventory[def.id] = 3
		table.insert(cookies, def.id)
	end
end
save.wallet.gold, save.wallet.gems = 5e6, 100000
Session.sendState(p1)
run(W, 1)
shot(p1, "f0-menu")
tap("Bolsa", 1)
shot(p1, "f1-bolsa")
tap(T("bag.tab.consumable"), 0.5)
shot(p1, "f2-consumiveis")
check("há comida para testar", #cookies > 0)
for _, id in ipairs(cookies) do
	check(`comer {id}`, ask("eat", id).ok and save.inventory[id] == 2)
end
for _, bad in ipairs({ "gems", "gold", "scroll_s", "x", 5, {} } :: { any }) do
	check("comer o que não é comida é recusado", ask("eat", bad).ok == false)
end
tap("X", 1)

tap("Loja", 1)
shot(p1, "f3-loja")
local g1 = save.wallet.gems
check("gemas grátis uma vez por dia", ask("claimFree").ok and ask("claimFree").ok == false and save.wallet.gems > g1)
save.wallet.brainCoins = 1e6
for _, o in ipairs(W.load("src/shared/Game").balance.shop.offers) do
	local gold1 = save.wallet.gold
	local n = 0
	while ask("buyOffer", o.id).ok do
		n += 1
	end
	check(`oferta {o.id} respeita o limite`, n == o.limit, `{n} de {o.limit}`)
	local spent = gold1 - save.wallet.gold -- a batalha rende um pouco enquanto isso
	check(`oferta {o.id} cobra o preço`, o.currency ~= "gold" or (spent <= n * o.price and spent > n * o.price - 2e5), spent)
end
check("oferta inventada é recusada", ask("buyOffer", "gemas").ok == false)
run(W, 1)
shot(p1, "f4-loja-comprada")
tap("X", 1)

tap("Missões", 1)
shot(p1, "f5-missoes")
local list = W.load("src/shared/Game").balance.missions.list
check("missão incompleta não paga", ask("claimAll").ok == false and ask("claimMission", "x").ok == false)
ask("pause", true)
for _, m in ipairs(list) do
	save.stats[m.stat] = save.missions.base[m.stat]
	check(`missão {m.id} zerada não paga`, ask("claimMission", m.id).ok == false)
	save.stats[m.stat] = (save.stats[m.stat] or 0) + m.goal
end
ask("pause", false)
Session.sendState(p1)
run(W, 1)
shot(p1, "f6-missoes-prontas")
for _, m in ipairs(list) do
	check(`missão {m.id} paga uma vez`, ask("claimMission", m.id).gems == m.gems and ask("claimMission", m.id).ok == false)
end
check("baú de todas as missões uma vez", ask("claimAll").ok and ask("claimAll").ok == false)
run(W, 1)
shot(p1, "f7-missoes-feitas")
tap("X", 1)

-- Prêmio diário
local Gift, Balance1 = W.load("src/shared/Core/DailyGift"), W.load("src/shared/Game").balance
local today1 = W.load("src/client/Clock").today()
run(W, 1)
tap("Prêmio", 1)
shot(p1, "n1-premio")
local gems1 = save.wallet.gems
tap(T("gift.claim"), 1)
check("prêmio do dia 1 paga", save.gift.count == 1 and save.wallet.gems >= gems1 + 50)
check("prêmio diário só uma vez por dia", ask("claimGift").ok == false and save.gift.count == 1)
shot(p1, "n2-premio-pego")
save.gift = { day = today1 - 1, count = 4 }
Session.sendState(p1)
run(W, 1)
shot(p1, "n3-premio-dia5")
save.gift = { day = today1 - 3, count = 6 } -- pulou dois dias
Session.sendState(p1)
run(W, 1)
shot(p1, "n4-premio-dia7")
local spins = save.freeSummons
check("dia 7 paga mesmo pulando dias", ask("claimGift").day == 7 and save.freeSummons == spins + 3)
run(W, 1)
shot(p1, "n5-cartao-cheio")
tap("X", 1)
shot(p1, "n6-menu")
do
	local s = { wallet = { gold = 0, gems = 0, brainCoins = 0 }, freeSummons = 0, inventory = {}, player = { level = 1, xp = 0 } } :: any
	for d = 1, 15 do
		local n = Gift.claim(s, 100 + d, Balance1)
		check(`carimbo do dia {d}`, n == (d - 1) % 7 + 1 and Gift.claim(s, 100 + d, Balance1) == nil and Gift.claim(s, 99 + d, Balance1) == nil)
	end
	check("duas voltas no cartão somam certo", s.wallet.gems == 2 * 350 + 50 and s.wallet.gold == 4000 and s.freeSummons == 8 and s.inventory.scroll_m == 6 and s.inventory.scroll_l == 4)
end

-- Loja Premium com produtos criados (recibos do Roblox)
local Decision = rbx.Enum.ProductPurchaseDecision
local function receipt(product: number, id: string): any
	local r
	fakeTask.spawn(function()
		r = W.market.ProcessReceipt({ PlayerId = 42, ProductId = product, PurchaseId = id })
	end)
	run(W, 12)
	return r
end
tap("Loja", 1)
tap(T("store.title"), 1)
shot(p1, "g1-ofertas")
tap(T("store.tab.heroes"), 1.5)
shot(p1, "g2-herois")
tap(T("store.tab.gems"), 1)
shot(p1, "g3-gemas")
check("pedir um produto abre a janela do Roblox e não entrega nada", ask("buyRobux", "gems_1").ok and market.prompts[1] == 101 and save.store.bought.gems_1 == nil)
check("produto sem número não é vendido no jogo publicado", ask("buyRobux", "gems_3").ok == false and ask("buyRobux", "x").ok == false and ask("buyRobux", 5).ok == false)
local g2 = save.wallet.gems
check("recibo pago entrega", receipt(101, "r1") == Decision.PurchaseGranted and save.wallet.gems > g2)
local g3 = save.store.bought.gems_1
check("recibo repetido não entrega de novo", receipt(101, "r1") == Decision.PurchaseGranted and save.store.bought.gems_1 == g3)
check("compra gravada antes de confirmar", table.find(saved().data.store.receipts, "r1") ~= nil)
check("produto desconhecido fica pendente", receipt(999, "r2") == Decision.NotProcessedYet)
storeDown = true
check("sem gravar, o recibo fica pendente", receipt(102, "r3") == Decision.NotProcessedYet)
storeDown = false
check("e na nova tentativa entrega uma vez só", receipt(102, "r3") == Decision.PurchaseGranted and save.store.bought.gems_2 == 1)
shot(p1, "g4-gemas-compradas")
save.store.passes = {}
W.market.PromptGamePassPurchaseFinished:Fire(p1, 201, true)
run(W, 30)
check("passe que o Roblox não confirma não é entregue", not save.store.passes.speed3)
market.owned[201] = true
W.market.PromptGamePassPurchaseFinished:Fire(p1, 201, true)
run(W, 5)
check("passe confirmado é entregue", save.store.passes.speed3 == true)
tap(T("store.tab.gold"), 1)
shot(p1, "g5-ouro")
tap(T("store.tab.boost"), 1)
shot(p1, "g6-acelerar")
local Store = W.load("src/shared/Core/Store")
for _, p in ipairs(Store.STORE.gems) do
	save.wallet.gems = p.gems
	check(`{p.id} com gemas cobra certo`, ask("buyGems", p.id).ok and save.wallet.gems < p.gems and ask("buyGems", p.id).ok == false)
end
check("compra com gemas inventada é recusada", ask("buyGems", "x").ok == false and ask("buyGems", {}).ok == false)
check("Turbo ligado", Store.turboLeft(save, (1.7e9 + clock) * 1000) > 0)
Store.grantRobux(save, "card30", "cartao", 0)
Session.sendState(p1)
tap(T("store.tab.offers"), 1)
shot(p1, "g7-cartao")
check("cartão uma vez por dia", ask("claimCard").ok and ask("claimCard").ok == false)
PlayerData.setPaidRandomBlocked(p1, true)
Session.sendState(p1)
check("país que proíbe sorteio pago: gemas em Robux recusadas", ask("buyRobux", "gems_1").ok == false)
tap("X", 1)
tap("Loja", 1)
tap(T("store.title"), 1)
check("e a aba de gemas some", not has(T("store.tab.gems")))
shot(p1, "g8-sem-gemas-robux")
PlayerData.setPaidRandomBlocked(p1, false)
Session.sendState(p1)
tap("X", 1)
shot(p1, "g9-turbo")

-- passe, 5× e skins
tap("Loja", 1)
tap(T("store.title"), 1)
tap(T("store.tab.vip"), 1.5)
shot(p1, "j1-passe")
save.store.passes = {}
market.owned[202] = true
W.market.PromptGamePassPurchaseFinished:Fire(p1, 202, true)
run(W, 2)
local boosted = Store.boostReward(save, { gold = 100, xp = 100, gems = 10 }, 4e12) -- depois de qualquer impulso
check("Passe Brainrot: +50% e 3×", boosted.gold == 150 and boosted.xp == 150 and boosted.gems == 15 and save.settings.speed == 3, `{boosted.gold} {boosted.xp} {boosted.gems} {save.settings.speed}`)
check("Passe não dá o 5×", ask("speed", 5).ok == false)
PlayerData.setPaidRandomBlocked(p1, true)
check("onde sorteio pago é proibido, o passe não rende gemas", Store.boostReward(save, { gems = 10 }, 0).gems == 10)
PlayerData.setPaidRandomBlocked(p1, false)
Store.grantRobux(save, "speed5", "cinco", 0)
check("5× com o passe dele; 4× não existe", ask("speed", 5).ok and ask("speed", 4).ok == false)
tap(T("store.tab.boost"), 1)
shot(p1, "j2-acelerar")
tap(T("store.tab.skins"), 1.5)
shot(p1, "j3-skins")
save.wallet.gems = 100
check("skin sem gemas é recusada", ask("buySkin", "skin_tralalero").missing == 8900)
save.wallet.gems = 9500
for _, id in ipairs({ "skin_cappuccino", "skin_ballerina", "skin_brr" }) do
	if not string.find(sources["src/shared/Data/Atlas"], `"{id}"`, 1, true) then
		check("skin sem arte não é vendida", ask("buySkin", id).ok == false and ask("buyRobux", id).ok == false)
	end
end
for _, bad in ipairs({ "x", 5, {} } :: { any }) do
	check("skin inventada é recusada", ask("buySkin", bad).ok == false)
end
check("skin de outro não é vestida", ask("equipSkin", { hero = "tralalero", skin = "skin_tralalero" }).ok == false)
check("skin comprada com gemas uma vez", ask("buySkin", "skin_tralalero").ok and save.wallet.gems < 2000 and ask("buySkin", "skin_tralalero").ok == false)
check("skin comprada já vem vestida", save.heroes.tralalero.skin == "skin_tralalero")
run(W, 1)
shot(p1, "j4-skin-comprada")
check("skin não entra em outro herói", ask("equipSkin", { hero = "tungtung", skin = "skin_tralalero" }).ok == false)
check("tira e põe a skin", ask("equipSkin", { hero = "tralalero", skin = false }).ok and save.heroes.tralalero.skin == nil and ask("equipSkin", { hero = "tralalero", skin = "skin_tralalero" }).ok)
local gems, gold = save.wallet.gems, save.wallet.gold
for _, skin in ipairs(W.load("src/shared/Data/Skins").list) do
	if save.heroes[skin.hero] and skin.id ~= "skin_tralalero" then
		save.wallet.gems, save.wallet.gold = 20000, 9000000
		check(`compra e veste {skin.id}`, ask("buySkin", skin.id).ok and save.heroes[skin.hero].skin == skin.id)
	end
end
save.wallet.gems, save.wallet.gold = gems, gold
check("recibo de skin repetida não quebra", receipt(104, "r5") == Decision.NotProcessedYet)
tap("X", 1)

-- armas
local Weapons = W.load("src/shared/Core/Weapons")
tap("Bolsa", 1)
tap(T("bag.tab.weapons"), 1)
Weapons.ensure(save).bag = {}
for i, def in ipairs(Weapons.DATA.list) do
	Weapons.add(save, { kind = def.id, grade = i })
end
Session.sendState(p1)
run(W, 1)
shot(p1, "k1-armas")
local ids = {}
for _, w in ipairs(save.weapons.bag) do
	ids[w.kind] = w.id
end
local HeroRules = W.load("src/shared/Core/Heroes")
local GameData = W.load("src/shared/Game")
local function atkOf(id: string): number
	return HeroRules.heroInfo(save, W.load("src/shared/Core/Util").findId(GameData.roster, id), GameData.balance).stats.atk
end
local atk0 = atkOf("tralalero")
check("arma equipada aumenta o ataque", ask("equipWeapon", { hero = "tralalero", weapon = ids.martelo }).ok and math.abs(atkOf("tralalero") / atk0 - 1.4) < 0.01, atkOf("tralalero") / atk0)
check("uma arma por herói", ask("equipWeapon", { hero = "tralalero", weapon = ids.colher }).ok and Weapons.holder(save, ids.martelo) == nil)
check("um herói por arma", ask("equipWeapon", { hero = "tungtung", weapon = ids.colher }).ok and save.heroes.tralalero.weapon == nil)
for _, bad in ipairs({ { hero = "tungtung", weapon = "w999" }, { hero = "naotem", weapon = ids.colher }, { hero = "tungtung", weapon = 5 }, { hero = "tungtung" }, 7 } :: { any }) do
	check("equipar inválido é recusado", ask("equipWeapon", bad).ok == false and save.heroes.tungtung.weapon == ids.colher)
end
check("arma em uso não é vendida", ask("sellWeapon", ids.colher).ok == false)
check("arma solta é vendida uma vez", ask("sellWeapon", ids.moka).gold == 1100 and ask("sellWeapon", ids.moka).ok == false)
check("vender fracas poupa a que está em uso", ask("sellWeak").count >= 3 and Weapons.find(save, ids.colher) ~= nil and Weapons.find(save, ids.taco) ~= nil)
ask("equipWeapon", { hero = "tralalero", weapon = ids.martelo })
run(W, 1)
shot(p1, "k2-equipada")
tap(T("weapon.equipOn"), 1)
shot(p1, "k3-quem-usa")
tap("X", 0.5)
tap("X", 1)
for _ = 1, 200 do
	Weapons.add(save, { kind = "colher", grade = 1 })
end
check("bolsa de armas tem limite (com o passe, 100)", #save.weapons.bag == 100 and Weapons.find(save, ids.martelo) ~= nil)
Weapons.sellWeak(save)
do -- vender herói por gemas: cada um só uma vez
	local Sell = W.load("src/shared/Core/Sell")
	local Skins = W.load("src/shared/Core/Skins")
	local StoreRules = W.load("src/shared/Core/Store")
	local pick
	for _, h in ipairs(GameData.roster) do
		local paid = false
		for _, p in ipairs(StoreRules.STORE.robux) do
			paid = paid or (p.hero ~= nil and p.hero.id == h.id)
		end
		local skinned = false
		for _, sk in ipairs(Skins.LIST) do
			skinned = skinned or sk.hero == h.id
		end
		if not save.heroes[h.id] and not paid and not skinned then
			pick = h
			break
		end
	end
	save.heroes[pick.id] = { level = 5, seals = 1, copies = 2, obtainedAt = 0 }
	local w = Weapons.add(save, { kind = "moka", grade = 10 })
	Weapons.equip(save, pick.id, w.id)
	local gems = save.wallet.gems
	local r = ask("sellHero", pick.id)
	check("vender herói dá as gemas da raridade", r.ok and r.gems == Sell.price(pick, GameData.balance) and save.wallet.gems == gems + r.gems, r.gems)
	local base = GameData.balance.sell.gems[pick.rarity]
	check("variante aumenta o preço da venda", Sell.price(pick, GameData.balance, { variant = "gold" }) == base * 2 and Sell.price(pick, GameData.balance, { variant = "rainbow" }) == base * 8 and Sell.price(pick, GameData.balance, { variant = "cosmic" }) == base * 15 and Sell.price(pick, GameData.balance, {}) == base)
	check("vendido sai da lista e a arma volta para a Bolsa", save.heroes[pick.id] == nil and save.sold[pick.id] == true and Weapons.find(save, w.id) ~= nil and Weapons.holder(save, w.id) == nil)
	save.heroes[pick.id] = { level = 1, seals = 0, copies = 1, obtainedAt = 0 }
	check("herói que voltou não vende de novo", ask("sellHero", pick.id).reason == "soldBefore" and save.heroes[pick.id] ~= nil)
	check("herói do time não é vendido", ask("sellHero", "tralalero").reason == "inTeam" and save.heroes.tralalero ~= nil)
	for _, bad in ipairs({ "naotem", 5, { id = "tralalero" } } :: { any }) do
		check("venda inválida é recusada", ask("sellHero", bad).ok == false)
	end
	check("conta antiga ganha a lista de vendidos", W.load("src/shared/Core/Save").migrateSave({ saveVersion = 1, heroes = {} }, GameData.balance, 0).sold ~= nil)
end
tap("Heróis", 1)
shot(p1, "k4-herois")
tap(T("weapon.title"), 1)
shot(p1, "k5-escolher")
tap("X", 0.5)
tap("X", 1)
local drops = { n = 0 }
for _ = 1, 4000 do
	local got = Weapons.tryDrop({ heroes = {}, wallet = { gold = 0 } }, math.random, "wave")
	if got then
		drops.n += 1
		drops[got.kind] = (drops[got.kind] or 0) + 1
	end
end
check("drop nas ondas perto de 3%, e nunca a arma do chefe", drops.n > 70 and drops.n < 180 and not drops.martelo, drops.n)

-- chefe da hora
local BossFight = W.load("src/shared/Core/BossFight")
check("fora da hora não dá para entrar", ask("joinEvent").ok == false)
shot(p1, "l0-contagem")
local function toHour(before: number)
	local left = 3600 - (1.7e9 + clock) % 3600
	clock += left - before
	run(W, before + 3)
end
toHour(5)
shot(p1, "l1-ao-vivo")
tap(T("event.short"), 1)
shot(p1, "l2-janela")
tap(T("event.fight"), 4)
shot(p1, "l3-luta")
check("entrou na luta do chefe", has(string.upper(T("event.name"))) and not has("Bolsa"))
local waves1 = save.stats.wavesWon
check("não entra duas vezes nem começa fase no meio", ask("joinEvent").ok == false and ask("startStage", { chapter = 1, stage = 1 }).ok == false)
check("não dá para pausar o chefe", ask("pause", true).ok == false)
ask("speed", 5)
run(W, 2)
check("no chefe todos lutam em 2×", has("2×"))
run(W, 40)
shot(p1, "l4-rodada")
check("Infinito parado durante o chefe", save.stats.wavesWon == waves1, `{waves1} → {save.stats.wavesWon}`)
check("sair do chefe", ask("leaveEvent").ok and ask("leaveEvent").ok == false)
run(W, 4)
check("menu de volta, sem vencer por ter saído", has("Bolsa") and save.event == nil)
local again = ask("joinEvent")
check("volta para o chefe", again.ok, again.reason)
-- o prêmio: a luta vai até o fim do tempo ou até o chefe cair
local wallet0, bag0 = save.wallet.gems, #save.weapons.bag
for _ = 1, 100 do
	if has(T("event.ok")) then
		break
	end
	run(W, 5)
end
shot(p1, "l5-resultado")
local won = has(string.upper(T("event.won"))) or has(T("event.won"))
check("prêmio entregue", has(T("event.ok")) and save.event.last ~= nil and save.wallet.gems > wallet0, `{wallet0} {save.wallet.gems}`)
check("arma garantida só na vitória", (#save.weapons.bag > bag0) == won, won)
tap(T("event.ok"), 1)
check("voltou ao Infinito", has("Bolsa"))
check("uma vez por hora", ask("joinEvent").ok == false)
W.load("src/client/EventScreen")
-- prêmio de vitória na tela, com a arma exclusiva
Session.notify(p1, "eventEnd", { won = true, boss = "tralalero", damage = 123456, gold = 12000, gems = 60, place = 1, of = 7, exclusive = true, weapon = { id = "w1", kind = "martelo", grade = 9 } })
run(W, 2)
shot(p1, "l6-exclusiva")
tap(T("event.ok"), 1)
local dry = { infinite = { best = 1 } }
local wins = 0
repeat
	wins += 1
until BossFight.rollExclusive(dry, function()
	return 0.99
end)
check("exclusiva garantida em 8 vitórias", wins == 8, wins)

-- configurações
local visual = W.load("src/shared/Core/Visual")
local function tapIcon(icon: string)
	local offset = W.load("src/client/Kit").iconOffset(icon)
	local pack = if icon == "gear" then rbx.Vector2.new(384, 256) else nil -- posição na folha ui_pack
	local at: any = nil
	for _, o in ipairs(walk(palco, {})) do
		if o:IsA("ImageLabel") and ((o.Image == "img:ui_icons" and o.ImageRectOffset == offset) or (pack and o.Image == "img:ui_pack" and o.ImageRectOffset == pack)) and shown(o) then
			at = o
		end
	end
	while at and at ~= palco do
		local b = at:FindFirstChildOfClass("TextButton")
		if b and b.ZIndex == 50 then
			slot(b, "Activated", signal):Fire()
			run(W, 1)
			return
		end
		at = at.Parent
	end
	check(`botão {icon}`, false)
end
tapIcon("gear")
shot(p1, "h1-config")
for _, bad in ipairs({ 5, {}, { volume = 2, music = 0 }, { volume = 0 / 0, music = 0 }, { volume = 1 }, { volume = "1", music = 1 } } :: { any }) do
	check("volume inválido é recusado", ask("volume", bad).ok == false)
end
for o, sig in pairs(extra) do -- arrasta o primeiro controle até 25% (a tela de mentira tem 1280 de largura)
	if sig.InputBegan and #sig.InputBegan.list > 0 and o.Parent and o.Size.X.Offset == 200 and o.Position.X.Offset == 84 then
		sig.InputBegan:Fire({ UserInputType = rbx.Enum.UserInputType.MouseButton1, Position = rbx.Vector3.new(900, 0, 0) })
		W.inputChanged:Fire({ UserInputType = rbx.Enum.UserInputType.MouseMovement, Position = rbx.Vector3.new(CORNER.X + SCREEN.X / 4, 0, 0) })
		W.inputEnded:Fire({ UserInputType = rbx.Enum.UserInputType.MouseButton1, Position = rbx.Vector3.new(CORNER.X + SCREEN.X / 4, 0, 0) })
		break
	end
end
run(W, 1)
check("volume arrastado e gravado", save.settings.volume == 0.25 and save.settings.music == 0.6, save.settings.volume)
for _, id in ipairs(visual.PRESET_ORDER) do
	tap(T(`visual.preset.{id}`), 1)
	check(`visual {id} gravado`, visual.presetOf(visual.visualOf(save.settings)) == id)
end
tap(T("visual.smooth"), 1)
check("visual inválido é recusado", ask("visual", { numbers = true }).ok == false and ask("visual", "x").ok == false)
check("recibo de herói entrega", receipt(103, "r4") == Decision.PurchaseGranted and save.store.bought.op_tungtung == 1)
check("apagar sem confirmar é recusado", ask("reset").ok == false and ask("reset", true).ok == false)
tap(T("settings.reset"), 0.5)
shot(p1, "h2-apagar")
tap(T("settings.resetYes"), 2)
save = PlayerData.get(p1)
check("recomeçar não dá outro prêmio diário", save.gift.count == 7 and ask("claimGift").ok == false)
check("recomeçou do zero, com as compras", save.stats.wavesWon < 3 and save.store.passes.vip == true and table.find(save.store.receipts, "r1") ~= nil and save.heroes.tungtung ~= nil and save.story.tutorial ~= "done")
shot(p1, "h3-recomeco")
check("apagar progresso volta para os 3 giros", W.load("src/shared/Core/Starter").needed(save) and has("Girar grátis (3)") and not has("Bolsa"))
for n = 3, 1, -1 do
	tap(`Girar grátis ({n})`, 6)
	tap(if n == 1 then "Ver meu time" else "Continuar", 0.6)
end
tap("Começar a jogar", 2)
check("recomeçou com time novo", #W.load("src/server/Session").teamSpecs(save) == 3 and has("Bolsa"))
run(W, 60)
check("luta continua depois de apagar", save.stats.wavesWon > 0)

-- 5. muitas ondas: sem vazar objetos e sem perder o passo
local n0, t0 = count(p1.gui), sent.n
run(W, 300)
shot(p1, "5-tres-vezes")
check("objetos na tela não crescem", count(p1.gui) < n0 + 250, `{n0} → {count(p1.gui)}`)
print(`     {save.stats.wavesWon} ondas ganhas, recorde {save.infinite.best}, {count(p1.gui)} objetos, {(sent.n - t0) / 300} mensagens/s`)

-- 5. sai, volta noutro servidor, baú do descanso
local gold = save.wallet.gold
W.leave()
run(W, 3)
local winsLeft = saved().data.stats.wavesWon
check("gravou ao sair e soltou a trava", saved().data.wallet.gold >= gold and saved().lock == nil)
clock += 3600 * 3
local p2 = newPlayer()
local W2 = newWorld("servidor-2", p2)
W2.load("src/server/Main")
W2.join()
local pending: any
fakeTask.spawn(function() -- o save ainda está abrindo
	assert(W2.load("src/server/PlayerData").get(p2) == nil)
	pending = W2.market.ProcessReceipt({ PlayerId = 42, ProductId = 101, PurchaseId = "r9" })
end)
fakeTask.spawn(W2.load, "src/client/Main")
run(W2, 3)
shot(p2, "6-bau")
check("compra pendente que chega antes do save abrir é entregue", pending == Decision.PurchaseGranted)
local data2 = W2.load("src/server/PlayerData")
check("progresso voltou", winsLeft > 0 and data2.get(p2).stats.wavesWon >= winsLeft)
check("baú de 3 h", data2.get(p2).idle.pending and data2.get(p2).idle.pending.minutes == 180)
W2.load("src/client/Main")
local got
fakeTask.spawn(function()
	got = W2.replicated:FindFirstChild("Remotes"):FindFirstChild("Action"):InvokeServer("collectIdle")
end)
run(W2, 0.5)
check("baú coletado uma vez", got.ok and got.gold > 0 and data2.get(p2).idle.pending == nil)

-- 6. entrar noutro servidor com o save ainda aberto: espera e não entra
local p3 = newPlayer()
local W3 = newWorld("servidor-3", p3)
W3.load("src/server/Main")
W3.join()
for _ = 1, 60 do
	run(W3, 1)
	W2.heartbeat:Fire(1 / 60)
end
check("save em uso em outro servidor: não entra", kicked ~= nil and W3.load("src/server/PlayerData").get(p3) == nil)

-- 6b. chefe com três jogadores no mesmo servidor, um deles saindo no meio
local disk1 = table.clone(disk)
local crew = { newPlayer(), newPlayer(), newPlayer() }
local W6 = newWorld("servidor-6", crew[1])
W6.load("src/server/Main")
withTrio(W6, function()
	for i, p in ipairs(crew) do
		p.UserId, p.DisplayName = 100 + i, `Amigo {i}`
		table.insert(W6.list, p)
		W6.added:Fire(p)
	end
	run(W6, 1)
end)
run(W6, 2)
local Event6, Session6, Data6 = W6.load("src/server/BossEvent"), W6.load("src/server/Session"), W6.load("src/server/PlayerData")
for _, p in ipairs(crew) do
	Session6.begin(p)
end
clock += 3600 - (1.7e9 + clock) % 3600 - 2
run(W6, 5)
for _, p in ipairs(crew) do
	check(`{p.DisplayName} entrou`, Event6.join(p).ok)
end
run(W6, 60)
crew[3].Parent = nil
table.remove(W6.list, 3)
W6.removing:Fire(crew[3])
run(W6, 440)
for i = 1, 2 do
	local s6 = Data6.get(crew[i])
	check(`Amigo {i} recebeu`, s6.event ~= nil and s6.event.last ~= nil)
	print(`     {if s6.event and s6.event.wins then "venceu" else "chefe escapou"}; armas: {#Weapons.ensure(s6).bag}`)
end
for _, p in ipairs({ crew[1], crew[2] }) do
	p.Parent = nil
	W6.removing:Fire(p)
end
run(W6, 2)
disk = disk1

-- 7. servidor fechando grava todo mundo
local wins = data2.get(p2).stats.wavesWon
for _, f in ipairs(closing) do
	fakeTask.spawn(f)
end
run(W2, 3)
check("fechamento do servidor grava", saved().lock == nil and saved().data.stats.wavesWon == wins)

-- 8. DataStore fora do ar: não entra com save novo
kicked = nil
storeDown = true
local disk0 = disk.p_42
local p4 = newPlayer()
local W4 = newWorld("servidor-4", p4)
W4.load("src/server/Main")
W4.join()
run(W4, 60)
check("DataStore fora do ar: avisa e não entra", kicked ~= nil and W4.load("src/server/PlayerData").get(p4) == nil and disk.p_42 == disk0)
isStudio = true
kicked = nil
local p5 = newPlayer()
local W5 = newWorld("", p5)
W5.load("src/server/Main")
withTrio(W5, function()
	W5.join()
	run(W5, 60)
end)
check("no Studio sem DataStore: entra sem salvar", kicked == nil and W5.load("src/server/PlayerData").get(p5) ~= nil)
check("no Studio, conta comum também tem dinheiro normal", W5.load("src/shared/Core/Wallet").funds(W5.load("src/server/PlayerData").get(p5), "gems", W5.load("src/shared/Game").balance) < 1e6)

-- 9. no Studio, sem os produtos criados, a Loja Premium entrega de graça para testar
local save5 = W5.load("src/server/PlayerData").get(p5)
save5.story.tutorial = "team" -- já fez a primeira invocação: o prêmio do dia abre sozinho ao entrar
fakeTask.spawn(W5.load, "src/client/Main")
run(W5, 5)
W, palco = W5, p5.gui:FindFirstChild("Jogo"):FindFirstChild("Palco")
shot(p5, "n7-abre-sozinho")
tap(T("gift.claim"), 1)
check("prêmio do dia abre sozinho ao entrar", save5.gift ~= nil and save5.gift.count == 1)
tap("X", 1)
local gold5 = save5.wallet.gold
tap("+", 1, true) -- o "+" do ouro
shot(p5, "i1-loja-studio")
tap("299", 1)
shot(p5, "i2-confirmar")
tap(T("store.buy"), 1)
shot(p5, "i3-obrigado")
check("compra de mentira no Studio entrega", save5.store.bought.rgold_4 == 1 and save5.wallet.gold >= gold5 + 3000000, save5.wallet.gold)

-- prêmio por nível de conta: todo nível dá algo, de 5 em 5 melhor, de 10 em 10 o melhor
do
	local LR = W.load("src/shared/Core/LevelRewards")
	local small, mid, big = LR.of(3), LR.of(5), LR.of(10)
	check("prêmio de nível cresce: 1 < 5 < 10", small.gems < mid.gems and mid.gems < big.gems and (big.freeSummons or 0) > (mid.freeSummons or 0) and small.gold > 0)
	for _ = 1, 3 do -- fecha a loja da compra de antes
		if not has("Bolsa") then
			tap("X", 1)
		end
	end
	save5.story.tutorial = "done"
	save5.levelPrize = 8
	save5.player.level = 11
	local gems, free = save5.wallet.gems, save5.freeSummons
	local want = LR.total({ 9, 10, 11 })
	W.load("src/server/Session").sendState(p5)
	run(W, 1)
	shot(p5, "o1-premio-nivel")
	check("janela do prêmio de nível abre sozinha", has(T("level.claim")) and has(T("level.big")) == false and has(T("level.many", { n = 3 })))
	tap(T("level.claim"), 1)
	check("prêmio de nível pago uma vez", save5.levelPrize == 11 and save5.wallet.gems >= gems + want.gems and save5.freeSummons == free + 2 and ask("claimLevel").ok == false, `{save5.levelPrize} {save5.wallet.gems - gems}/{want.gems} {save5.freeSummons - free}`)
	check("janela fecha depois de pegar", not has(T("level.claim")))
end

-- arma boa (nota 6+ e Épica ou melhor) para a tela; as outras só avisam
do
	local WR = W.load("src/client/WeaponReveal")
	check("só arma boa ganha festa", WR.worth({ id = "w1", kind = "taco", grade = 7 }) and not WR.worth({ id = "w1", kind = "taco", grade = 5 }) and not WR.worth({ id = "w1", kind = "colher", grade = 10 }) and not WR.worth({ kind = "taco", grade = 9 }))
	WR.show(palco, { id = "w9", kind = "tridente", grade = 9 }, true)
	run(W, 0.6)
	shot(p5, "o2-arma-mitica")
	check("arma mítica aparece na tela", has(string.upper(T("weapon.revealMythic"))) or has(T("weapon.revealMythic")))
	run(W, 4)
	check("e some sozinha", not (has(string.upper(T("weapon.revealMythic"))) or has(T("weapon.revealMythic"))))
end

-- todos os brainrots e cenários baixam aos poucos depois de entrar
do
	run(W, 30)
	local Images, Atlas = W.load("src/client/Images"), W.load("src/shared/Data/Atlas")
	local missing = {}
	for id in pairs(Atlas.heroes) do
		if not Images.heroReady(id) then
			table.insert(missing, id)
		end
	end
	check("todos os brainrots já baixados", #missing == 0, table.concat(missing, " "))
end

-- pedidos do amigo: bônus de iniciante, conquistas, aviso nos heróis e Top do servidor
do
	local Gacha, GameW = W.load("src/shared/Core/Gacha"), W.load("src/shared/Game")
	local bal = GameW.balance
	local sum, myt = 0, 0
	for _, o in ipairs(Gacha.oddsTable(GameW.roster, bal, "standard", 0, 1, true)) do
		sum += o.rate
		if o.rarity == "Mitico" then
			myt = o.rate
		end
	end
	check("bônus de iniciante: chances somam 100 e Mítico vem ×4", math.abs(sum - 100) < 1e-6 and math.abs(myt - bal.gacha.rates.Mitico * bal.gacha.firstMythic.mult) < 1e-6, `{sum} {myt}`)
	local worst = 0
	for seed = 1, 40 do
		local s = W.load("src/shared/Core/Save").createNewSave(bal, 0, seed)
		s.wallet.gems = 1e7
		check("conta nova é iniciante", Gacha.isBeginner(s, GameW.roster))
		local n = 0
		repeat
			local r = Gacha.summon(s, { count = 1 }, { balance = bal, roster = GameW.roster, manifestIds = GameW.manifestIds, now = 0 })
			n += 1
		until r.results[1].rarity == "Mitico" or n > 200
		worst = math.max(worst, n)
		check("depois do 1º Mítico, acabou o bônus", s.gacha.gotMythic == true and not Gacha.isBeginner(s, GameW.roster))
	end
	check("1º Mítico sempre em até 60 invocações", worst <= bal.gacha.firstMythic.pity, worst)

	-- conquistas: etapa paga uma vez, a próxima meta aparece
	check("conquista inventada é recusada", ask("claimAchievement", "x").ok == false and ask("claimAchievement", 5).ok == false)
	save5.stats.summons = 12
	save5.achievements = nil
	local gems = save5.wallet.gems
	check("conquista alcançada paga", ask("claimAchievement", "summons").ok and save5.achievements.summons == 1 and save5.wallet.gems >= gems + 40)
	check("e não paga de novo antes da próxima meta", ask("claimAchievement", "summons").ok == false)
	tap("Missões", 1)
	tap(T("missions.tab.achievements"), 1)
	shot(p5, "p1-conquistas")
	check("aba Conquistas mostra as metas", has(T("achv.summons", { n = "50" })) and has(T("achv.title")))
	tap("X", 1)

	-- aviso nos heróis: time com herói pronto para subir de nível
	local Heroes = W.load("src/shared/Core/Heroes")
	save5.wallet.gold = 1e7
	save5.inventory.scroll_l = 500
	W.load("src/server/Session").sendState(p5)
	run(W, 1)
	local _, todo = Heroes.todo(save5, bal)
	shot(p5, "p2-aviso-herois")
	check("aviso ! no menu Heróis quando há o que fazer", todo > 0 and has("!"), todo)
	tap("Heróis", 1.5)
	shot(p5, "p3-herois-aviso")
	tap("X", 1)

	-- quem ainda não tirou Mítico vê o bônus na janela de invocar
	save5.gacha.gotMythic = false
	W.load("src/server/Session").sendState(p5)
	run(W, 0.5)
	tap("Invocar", 1)
	shot(p5, "p0-iniciante")
	check("janela de invocar mostra o bônus de iniciante", has(T("summon.beginner")) and has("60"))
	tap("X", 1)
	save5.gacha.gotMythic = true
	W.load("src/server/Session").sendState(p5)
	run(W, 0.5)

	-- Top do servidor
	check("número do Top fica no jogador", p5:GetAttribute("rankBest") == save5.infinite.best and p5:GetAttribute("rankLevel") == save5.player.level and (p5:GetAttribute("rankPower") or 0) > 0)
	local LB = W.load("src/client/Leaderboard")
	local fake = function(name, best, level)
		local q = newPlayer()
		q.DisplayName = name
		q:SetAttribute("rankBest", best)
		q:SetAttribute("rankLevel", level)
		q:SetAttribute("rankPower", 10)
		return q
	end
	local order = LB.ranking({ fake("B", 30, 5), fake("A", 50, 1), fake("C", 30, 9) })
	check("Top: maior recorde primeiro, empate pelo nível", order[1].name == "A" and order[2].name == "C" and order[3].name == "B")
	local board = LB.open({ root = palco, onClose = function() end })
	run(W, 1)
	shot(p5, "p4-top")
	check("Top do servidor abre com o jogador", (has(T("top.title")) or has(string.upper(T("top.title")))) and has(`{p5.DisplayName} {T("top.you")}`))
	board:close()
	run(W, 0.5)
end

-- mais dopamina: chefes pagam bem, sorte nas ondas, loja com preço de verdade, skins do dia e combos
do
	local GameW = W.load("src/shared/Game")
	local bal = GameW.balance
	local Infinite, Rng = W.load("src/shared/Core/Infinite"), W.load("src/shared/Core/Rng")
	local boss = Infinite.waveReward(10, true, false, Rng.createRng(1), table.clone(bal))
	check("chefe de onda dá muitas gemas e pergaminho grande", boss.gems >= 150 and boss.items.scroll_l == 2, `{boss.gems} {boss.items.scroll_l}`)
	local quiet = table.clone(bal)
	quiet.rewards = table.clone(bal.rewards)
	quiet.rewards.jackpotChance, quiet.rewards.luckyChance = 0, 0
	local b10, b12, b13, b24 = Infinite.waveReward(10, true, false, Rng.createRng(1), quiet), Infinite.waveReward(12, false, false, Rng.createRng(1), quiet), Infinite.waveReward(13, false, false, Rng.createRng(1), quiet), Infinite.waveReward(24, false, false, Rng.createRng(1), quiet)
	check("invocação grátis de 12 em 12 ondas", b10.freeSummons == nil and b12.freeSummons == 1 and b13.freeSummons == nil and b24.freeSummons == 1, `{b10.freeSummons} / {b12.freeSummons} / {b13.freeSummons} / {b24.freeSummons}`)
	local always = table.clone(bal)
	always.rewards = table.clone(bal.rewards)
	always.rewards.jackpotChance = 1
	local jack = Infinite.waveReward(3, false, false, Rng.createRng(2), always)
	check("jackpot: gemas e invocações grátis", jack.lucky == "jackpot" and jack.gems >= 300 and jack.freeSummons == 2)
	always.rewards.jackpotChance, always.rewards.luckyChance = 0, 1
	local lucky = Infinite.waveReward(3, false, false, Rng.createRng(2), always)
	check("sorte: gemas a mais", lucky.lucky == "lucky" and lucky.gems == bal.rewards.luckyGems)
	local hits, n = 0, 20000
	local rng = Rng.createRng(7)
	for _ = 1, n do
		if Infinite.waveReward(3, false, false, rng, bal).lucky then
			hits += 1
		end
	end
	check("sorte aparece em uns 6% das ondas", hits / n > 0.05 and hits / n < 0.08, hits / n)

	local BossFight = W.load("src/shared/Core/BossFight")
	local win = BossFight.prize(save5, true, bal)
	check("Super Chefe vencido: 2000 gemas, 3 invocações e pergaminhos", win.gems == 2000 and win.freeSummons == 3 and win.items.scroll_l == 5 and win.items.scroll_m == 5)
	check("Super Chefe que escapa ainda paga", BossFight.prize(save5, false, bal).gems == 300)

	local LB = W.load("src/client/LuckyBurst")
	LB.show(palco, "jackpot", 300, 2, true)
	run(W, 0.5)
	shot(p5, "q1-jackpot")
	check("JACKPOT aparece na tela", has(T("lucky.jackpot")))
	run(W, 4)
	check("e some sozinho", not has(T("lucky.jackpot")))

	-- preço riscado = quanto valeria de verdade comprando separado
	local Store = W.load("src/shared/Core/Store")
	local Util = W.load("src/shared/Core/Util")
	local g5 = Util.findId(Store.robuxOffers({ heroes = {}, store = {}, inventory = {}, wallet = {} }), "gems_5")
	local value, pct = Store.saving(g5, bal)
	check("gemas: valor real pelo pacote menor", value == math.floor(75000 * 2 / (1500 / 19)) and pct > 50, `{value} {pct}`)
	local g1 = table.clone(Util.findId(Store.STORE.robux, "gems_1"))
	check("pacote menor sem dobro não tem desconto", Store.saving(g1, bal) == nil)
	local mega = Util.findId(Store.STORE.robux, "combo_mega")
	local mv, mp = Store.saving(mega, bal)
	check("combo mostra o valor somado", mv ~= nil and mv > mega.robux * 3 and mp > 60, `{mv} {mp}`)
	check("passe não tem preço riscado", Store.worth(Util.findId(Store.STORE.robux, "vip"), bal) == nil)

	-- skins do dia: duas, mudam com o dia, desconto de verdade só nelas
	local Skins = W.load("src/shared/Core/Skins")
	local d1, d2 = Skins.daily(100), Skins.daily(101)
	check("duas skins por dia", #d1 == 2 and d1[1] ~= d1[2])
	check("as skins do dia trocam", d1[1] ~= d2[1] or d1[2] ~= d2[2])
	check("preço da oferta: 299 vira 179", Skins.promoRobux({ robux = 299 }) == 179 and Skins.promoRobux({ robux = 199 }) == 119)
	local today = W.load("src/shared/Core/Daily").today(W.load("src/server/PlayerData").now())
	local dailyIds = Skins.daily(today)
	local other = nil
	for _, def in ipairs(Skins.LIST) do
		if Skins.ready(def.id) and not table.find(dailyIds, def.id) then
			other = def
		end
	end
	if other then
		save5.heroes[other.hero] = save5.heroes[other.hero] or { level = 1, seals = 0, copies = 1 }
		check("skin fora do dia não sai pelo preço da oferta", ask("buyRobux", `{other.id}_promo`).ok == false)
	end
	local pick = Skins.def(dailyIds[1])
	save5.heroes[pick.hero] = save5.heroes[pick.hero] or { level = 1, seals = 0, copies = 1 }
	local coin, price = Skins.price(pick)
	save5.wallet[coin] = price -- só dá com o desconto
	local before = save5.wallet[coin]
	check("skin do dia sai com 40% de desconto na moeda do jogo", ask("buySkin", pick.id).ok and before - save5.wallet[coin] == math.floor(price * Skins.PROMO), before - save5.wallet[coin])
	W.load("src/server/Session").sendState(p5)
	run(W, 0.5)

	tap("+", 1, true)
	tap(T("store.tab.skins"), 1)
	shot(p5, "q2-skins-do-dia")
	check("aba de skins mostra a oferta do dia", has(T("skin.dailyTitle")))
	tap(T("store.tab.combos"), 1)
	shot(p5, "q3-combos")
	check("aba Combos com o valor riscado e o desconto", has(T("store.combo_mega")) and has(T("store.bestDeal")))
	tap(T("store.tab.gems"), 1)
	shot(p5, "q4-gemas")
	tap(T("store.tab.offers"), 1)
	shot(p5, "q5-ofertas")
	tap("X", 1)
end

local silent = {}
for name, clip in pairs(W.load("src/shared/Data/Sounds").sfx) do
	if not played[string.format("%.4f", clip[1])] then
		table.insert(silent, name)
	end
end
print(`     sons que este roteiro não tocou: {table.concat(silent, ", ")}`)
do -- todos os cenários tocam a mesma música; trocar de cenário não a recomeça
	local SfxW = W5.load("src/client/Sfx")
	SfxW.music("piazza_arena")
	local before = played["som:music_rei"] or 0
	SfxW.music("beach_tralala")
	SfxW.music("sky_bombardiro")
	check(
		"a mesma música segue tocando ao trocar de cenário",
		before >= 1 and played["som:music_rei"] == before and not played["som:music_piazza_arena"],
		before
	)
end

-- 10. Console (PS4 / DualShock 4): cursor virtual, botões X / Bolinha, L1 / R1, volume -/+ e troca de vagas sem arrastar
do
	storeDown = false
	isStudio = false
	if fs.isFile("build/BrainrotPixel.rbxlx") then
		local built = rbx.deserializePlace(fs.readFile("build/BrainrotPixel.rbxlx"))
		local sg = built:FindFirstChildOfClass("StarterGui")
		check("arquivo do jogo traz VirtualCursorMode ligado para consoles", sg ~= nil and sg.VirtualCursorMode == rbx.Enum.VirtualCursorMode.Enabled)
	end

	local pc = newPlayer()
	pc.UserId = 99
	W = newWorld("servidor-ps4", pc)
	W.tenFoot = true
	W.ps4 = true
	W.uis.KeyboardEnabled = false
	W.uis.TouchEnabled = false
	W.uis.GamepadEnabled = true
	W.uis.PreferredInput = rbx.Enum.PreferredInput.Gamepad

	local function pad(key)
		W.uis.InputBegan:Fire({ UserInputType = rbx.Enum.UserInputType.Gamepad1, KeyCode = key })
		run(W, 0.5)
	end

	W.load("src/server/Main")
	W.join()
	fakeTask.spawn(W.load, "src/client/Main")
	run(W, 1.5)
	palco = pc.gui:FindFirstChild("Jogo"):FindFirstChild("Palco")

	local Console = W.load("src/client/Console")
	local Images = W.load("src/client/Images")
	local T = W.load("src/shared/Text").t
	check("PS4 detectado: modo controle, sprites leves e botão X", Console.isGamepad() and Console.isConsole() and Images.lite and Console.buttonName(rbx.Enum.KeyCode.ButtonA) == "X")
	check("cursor virtual liga sozinho na primeira tela do PS4", W.gamepad.GamepadCursorEnabled and W.gamepad.lastTarget ~= nil)
	check("PS4: janela de chat desligada no console", W.coreGui ~= nil and W.coreGui[rbx.Enum.CoreGuiType.Chat] == false)

	-- conta nova no PS4: 3 giros abrindo com X e pulando com Bolinha
	tap("Girar grátis (3)", 1.0)
	check("dica da caixa no PS4 pede para apertar X", has("Aperte X para abrir!"))
	pad(rbx.Enum.KeyCode.ButtonA) -- abre a caixa no shake
	run(W, 1.2)
	tap("Continuar", 0.6)
	tap("Girar grátis (2)", 1.0)
	pad(rbx.Enum.KeyCode.ButtonB) -- Bolinha pula a animação
	pad(rbx.Enum.KeyCode.ButtonB) -- Bolinha fecha o resultado
	tap("Girar grátis (1)", 1.0)
	pad(rbx.Enum.KeyCode.ButtonB)
	tap("Ver meu time", 0.6)
	tap("Começar a jogar", 1.5)
	check("PS4: entrou na luta depois dos 3 giros", has(T("btn.summon")))

	local saveC = W.load("src/server/PlayerData").get(pc)
	saveC.story.tutorial = "done"
	saveC.wallet.gems = 5000
	W.load("src/server/Session").sendState(pc)
	run(W, 0.5)
	if has(T("gift.claim")) then
		pad(rbx.Enum.KeyCode.ButtonB)
	end

	-- atalhos na luta: R1 muda velocidade, L1 alterna AUTO, L2 pausa
	pad(rbx.Enum.KeyCode.ButtonR1)
	check("PS4: R1 muda velocidade para 2×", has("2×"))
	pad(rbx.Enum.KeyCode.ButtonL1)
	check("PS4: L1 desliga AUTO e mostra dica com R2", saveC.settings.autoUlt == false and has(T("battle.gamepadManualHint")))
	pad(rbx.Enum.KeyCode.ButtonL1)
	check("PS4: L1 religa AUTO", saveC.settings.autoUlt == true)
	pad(rbx.Enum.KeyCode.ButtonL2)
	check("PS4: L2 pausa a luta", has(">"))
	pad(rbx.Enum.KeyCode.ButtonL2)
	check("PS4: L2 retoma a luta", has("II"))

	-- Triângulo abre Invocar, R1/L1 trocam abas e Bolinha fecha
	pad(rbx.Enum.KeyCode.ButtonY)
	check("PS4: Triângulo abre Invocar", has(T("summon.featuredTitle")))
	pad(rbx.Enum.KeyCode.ButtonR1)
	check("PS4: R1 avança para aba Padrão", has(T("summon.standardTitle")))
	pad(rbx.Enum.KeyCode.ButtonL1)
	check("PS4: L1 volta para aba Destaque", has(T("summon.featuredTitle")))
	pad(rbx.Enum.KeyCode.ButtonB)
	check("PS4: Bolinha fecha Invocar", not has(T("summon.featuredTitle")))

	-- Quadrado abre Heróis, põe herói na vaga "+" sem arrastar, troca de lugar entre vagas e fecha com Bolinha
	local extraHero = "cappuccino08"
	if saveC.heroes[extraHero] then
		extraHero = "tralalero"
	end
	saveC.heroes[extraHero] = { level = 5, seals = 0, copies = 1 }
	local extraName = W.load("src/shared/Core/Roster").findHero(W.load("src/shared/Game").roster, extraHero).name
	W.load("src/server/Session").sendState(pc)
	run(W, 0.5)
	pad(rbx.Enum.KeyCode.ButtonX)
	check("PS4: Quadrado abre Heróis com dica de controle", has(T("heroes.gamepadHint")))
	tap(extraName, 0.4)
	tap("+", 0.6)
	check("PS4: clicar na vaga + coloca o herói selecionado", table.find(saveC.teams[1].slots, extraHero) ~= nil)
	-- fecha seletor de classe com Bolinha sem fechar Heróis
	tap(T("heroes.allClasses"), 0.4)
	pad(rbx.Enum.KeyCode.ButtonB)
	check("PS4: Bolinha fecha o seletor e mantém Heróis aberto", has(T("heroes.gamepadHint")))
	pad(rbx.Enum.KeyCode.ButtonR1)
	check("PS4: R1 troca para Coleção em Heróis", has("#1"))
	pad(rbx.Enum.KeyCode.ButtonB)
	check("PS4: Bolinha fecha Heróis", not has("#1"))

	-- Configurações: botões - e + mudam o volume no controle, e Bolinha fecha
	local gearOffset = W.load("src/client/Kit").iconOffset("gear")
	local gearPack = rbx.Vector2.new(384, 256)
	for _, o in ipairs(walk(palco, {})) do
		if o:IsA("ImageLabel") and ((o.Image == "img:ui_icons" and o.ImageRectOffset == gearOffset) or (o.Image == "img:ui_pack" and o.ImageRectOffset == gearPack)) and shown(o) then
			local at = o
			while at and at ~= palco do
				local b = at:FindFirstChildOfClass("TextButton")
				if b then
					slot(b, "Activated", signal):Fire()
					break
				end
				at = at.Parent
			end
			break
		end
	end
	run(W, 0.5)
	local vol0 = saveC.settings.volume or 0.8
	tap("-", 0.5, true)
	check("PS4: botão - diminui e grava o volume sem arrastar", math.abs(saveC.settings.volume - (vol0 - 0.1)) < 0.001, saveC.settings.volume)
	pad(rbx.Enum.KeyCode.ButtonB)
	check("PS4: Bolinha fecha Configurações", not has(T("settings.reset")))

	-- História: diálogo avança com X e mapas voltam com Bolinha
	tap(T("menu.play"), 0.5)
	tap(T("play.story"), 0.5)
	check("PS4: mapa-múndi abriu", has(string.upper(T("story.worldTitle"))))
	tap(T("story.biome.beach"), 0.5)
	check("PS4: mapa do capítulo abriu", has("1-1"))
	tap(T("story.fight"), 2.5)
	check("PS4: diálogo mostra dica com botão X", has("v aperte X para continuar"))
	for _ = 1, 12 do
		if not has("Pular >>") then
			break
		end
		pad(rbx.Enum.KeyCode.ButtonA)
	end
	run(W, 0.5)
	check("PS4: botão X avançou todo o diálogo e começou a fase", not has("Pular >>") and has(T("story.leave")))
	tap(T("story.leave"), 0.5)
	tap(T("story.toInfinite"), 0.8)
	tap(T("menu.play"), 0.5)
	tap(T("play.story"), 0.5)
	tap(T("story.biome.beach"), 0.5)
	pad(rbx.Enum.KeyCode.ButtonB)
	check("PS4: Bolinha volta do capítulo para o mapa-múndi", has(string.upper(T("story.worldTitle"))))
	pad(rbx.Enum.KeyCode.ButtonB)
	check("PS4: Bolinha volta do mapa-múndi para o Infinito", not has(string.upper(T("story.worldTitle"))) and has(T("btn.summon")))

	-- parado: aos 10 minutos nada acontece; aos 17 o jogo avisa, grava e reconecta num servidor novo
	pc.Idled:Fire(600)
	run(W, 3)
	check("parado 10 min: continua no mesmo servidor", not W.teleported)
	pc.Idled:Fire(17 * 60)
	run(W, 0.5)
	check("parado 17 min: aviso de reconexão", has(T("afk.reconnect")))
	run(W, 3)
	check("parado 17 min: reconecta num servidor novo, uma vez só", W.teleported == 1)
	pc.Idled:Fire(17 * 60 + 30)
	run(W, 3)
	check("e não pede de novo enquanto o teleporte acontece", W.teleported == 1)
end

print(if #problems == 0 then "Tudo certo." else `{#problems} problema(s).`)
process.exit(if #problems == 0 then 0 else 1)
