--!nonstrict
-- Onda com sorte: um aviso grande no meio da tela. "SORTE!" com gemas extras, ou o raro "JACKPOT!" com
-- muitas gemas e invocações grátis. Some sozinho.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Text = require(Shared.Text)
local Kit = require("./Kit")
local Sfx = require("./Sfx")
local Theme = require("./Theme")

local t = Text.t

local LuckyBurst = {}

-- kind = "lucky" ou "jackpot"
function LuckyBurst.show(root: Instance, kind: string, gems: number, free: number, motion: boolean): Frame
	local big = kind == "jackpot"
	local w, h = if big then 560 else 400, if big then 200 else 128
	local layer = Kit.frame(root, 0, 0, 1280, 720)
	layer.ZIndex = 60
	local scale = Kit.make("UIScale", { Scale = if motion then 0.4 else 1, Parent = layer })
	-- sem caixa atrás: só o texto com contorno, solto sobre a luta, acima do aviso de onda/recorde
	local panel = Kit.frame(layer, (1280 - w) / 2 + 4, if big then 104 else 112, w - 8, h - 8)
	panel.Name = "Sorte"
	Kit.text(panel, t(if big then "lucky.jackpot" else "lucky.lucky"), 0, 6, w - 8, if big then 76 else 56, {
		size = if big then 54 else 38,
		color = Theme.gold,
		outline = 4,
		bold = true,
	})
	local line = `+{Text.number(gems)} {t("lucky.gems")}`
	local lw = Kit.textWidth(line, 26)
	Kit.icon(panel, "gem", (w - 8 - lw - 48) / 2, if big then 86 else 64, 40)
	Kit.text(panel, line, (w - 8 - lw - 48) / 2 + 48, if big then 86 else 64, lw + 8, 40, { size = 26, color = Theme.white, outline = 3, bold = true })
	if free > 0 then
		Kit.text(panel, t("lucky.free", { n = free }), 0, 134, w - 8, 40, { size = 24, color = Theme.white, outline = 3, bold = true })
	end
	Sfx.play(if big then "win" else "claim")
	if motion then
		TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
	task.delay(if big then 3.2 else 1.8, function()
		layer:Destroy()
	end)
	return layer
end

return LuckyBurst
