--!nonstrict
-- Diálogo curto da História: retrato, nome e texto letra por letra. Toque completa ou avança; "Pular" fecha.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Game = require(Shared.Game)
local Roster = require(Shared.Core.Roster)
local Icons = require(Shared.Data.Icons)
local Text = require(Shared.Text)
local Console = require("./Console")
local Images = require("./Images")
local Kit = require("./Kit")
local Sfx = require("./Sfx")
local Sprite = require("./Sprite")
local Stage = require("./Stage")
local Theme = require("./Theme")
local Variant = require("./Variant")

local t = Text.t
local hex = Theme.hex
local LETTER = 0.028 -- segundos por letra
local CELL = 260 -- quadro de cada retrato em ui_speakers
local VILLAIN: { [string]: boolean } = { illag = true, algoritmo = true }

local Dialogue = {}

-- Devolve { tick }. onDone é chamado uma vez, no fim ou ao pular.
function Dialogue.open(root: Instance, key: string, onDone: () -> ()): any
	local speakers = Game.story.dialogs[key]
	local veil, back = Kit.veil(root, 550, hex("140804"), 0.55)
	local bottom = Stage.edge(veil, 0, 1)
	local line, shown, time, total = 0, 0, 0, 0
	local label: TextLabel, nextHint: TextLabel, portrait: GuiObject, page: Frame
	local who = ""
	local connection: RBXScriptConnection
	local done = false

	local handle: any
	local function finish()
		if not done then
			done = true
			if handle then
				handle.pop()
			end
			connection:Disconnect()
			veil:Destroy()
			onDone()
		end
	end

	local function show()
		line += 1
		Sfx.play("dialogOpen")
		who = speakers[line]
		local villain = VILLAIN[who] == true
		local speaker = Icons.speakers[who]
		local accent = if villain then hex("6a2a9a") else Theme.terracotta
		if page then
			page:Destroy()
		end
		page = Kit.frame(bottom, 60, 492, 1160, 200)
		Kit.frame(page, 0, 8, 1160, 200, Theme.ink, 0.65)
		local _, frame = Kit.box(page, 0, 0, 1160, 200, 3, accent)
		local body = Kit.frame(frame, 3, 3, 1148, 188, if villain then hex("e7dcf0") else Theme.cream)
		local _, art = Kit.box(body, 9, 9, 166, 170, 3, Theme.white)
		art.ClipsDescendants = true
		Variant.gradient(art, if villain then { "4a2468", "1d0b2c" } else { "fff6dd", "e6cfa3" }, 90)
		portrait = Kit.frame(art, 0, 0, 160, 164)
		if speaker then
			Kit.make("ImageLabel", {
				Position = UDim2.fromOffset(12, 14),
				Size = UDim2.fromOffset(136, 136),
				BackgroundTransparency = 1,
				Image = Images.get("ui_speakers"),
				ImageRectOffset = Vector2.new(speaker * CELL, 0),
				ImageRectSize = Vector2.new(CELL, CELL),
				Parent = portrait,
			})
		else
			Sprite.portrait(portrait, who, 160, 160)
		end

		local hero = if speaker then nil else Roster.findHero(Game.roster, who)
		local name = if speaker then t(`story.speaker.{who}`) elseif hero then hero.name else who
		local w = Kit.textWidth(name, 18) + 28
		local _, plate = Kit.box(body, 192, 9, w, 34, 3, accent)
		Kit.text(plate, name, 0, 0, w - 6, 27, { size = 18, color = Theme.white })
		local text = t(`story.dlg.{key}.{line}`)
		label = Kit.text(body, text, 192, 52, 940, 98, { size = 21, align = Enum.TextXAlignment.Left, wrap = true })
		label.TextYAlignment = Enum.TextYAlignment.Top
		label.MaxVisibleGraphemes = 0
		shown, time, total = 0, 0, utf8.len(text) or #text
		Kit.text(body, `{line}/{#speakers}`, 192, 156, 80, 20, { size = 13, color = Theme.inkSoft, align = Enum.TextXAlignment.Left })
		local hintText = if Console.isGamepad()
			then t("story.gamepadNext", { btn = Console.buttonName(Enum.KeyCode.ButtonA) })
			else t("story.tapNext")
		nextHint = Kit.text(body, `v {hintText}`, 732, 156, 400, 20, { size = 13, color = Theme.inkSoft, align = Enum.TextXAlignment.Right })
		nextHint.Visible = false
	end

	local function advance()
		if done then
			return
		elseif shown < total then
			shown = total
			time = total * LETTER
		elseif line < #speakers then
			show()
		else
			finish()
		end
	end

	back.Activated:Connect(advance)
	handle = Console.layer(veil, { onConfirm = advance, onBack = finish })
	connection = UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.Return then
			advance()
		end
	end)
	Kit.button(Stage.edge(veil, 1, -1), `{t("story.skip")} >>`, 1140, 16, 122, 38, "neutral", finish)
	show()

	return {
		tick = function(dt: number, motion: boolean)
			if done then
				return
			end
			time += dt
			local typed = math.max(shown, math.min(total, math.floor(time / LETTER)))
			if typed // 3 > shown // 3 then
				Sfx.play("blip")
			end
			shown = typed
			label.MaxVisibleGraphemes = if shown < total then shown else -1
			nextHint.Visible = shown >= total and time % 0.6 < 0.4
			-- o retrato entra de baixo; o Il Lag "trava" de vez em quando
			local glitch = if who == "illag" and motion and time % 1.6 > 1.44 then (if time % 1.6 < 1.52 then 4 else -3) else 0
			portrait.Position = UDim2.fromOffset(glitch, if motion then math.max(0, 12 - time * 60) else 0)
		end,
	}
end

return Dialogue
