--!nonstrict
-- Arma boa caiu (nota 6 ou mais e raridade Épica ou melhor): a tela para um instante para mostrar.
-- Raios girando na cor da raridade, a arma crescendo, nome e nota. Some sozinha ou com um toque.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Roster = require(Shared.Core.Roster)
local Weapons = require(Shared.Core.Weapons)
local Text = require(Shared.Text)
local Console = require("./Console")
local Images = require("./Images")
local Kit = require("./Kit")
local Sfx = require("./Sfx")
local Theme = require("./Theme")
local WeaponView = require("./WeaponView")

local t = Text.t
local hex = Theme.hex

local WeaponReveal = {}

WeaponReveal.MIN_GRADE = 6
WeaponReveal.MIN_RARITY = "Epico"
local SHOW = 3.2 -- segundos na tela

-- Vale a festa? (nota boa e raridade boa)
function WeaponReveal.worth(got: any): boolean
	if not got or not got.id or not got.kind then
		return false
	end
	local def = Weapons.def(got.kind)
	return def ~= nil
		and (got.grade or 0) >= WeaponReveal.MIN_GRADE
		and Roster.rarityIndex(def.rarity) >= Roster.rarityIndex(WeaponReveal.MIN_RARITY)
end

local function spin(obj: Instance, seconds: number)
	TweenService:Create(obj, TweenInfo.new(seconds, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1), { Rotation = 360 }):Play()
end

-- motion = animações ligadas (as opções de economia desligam o giro)
function WeaponReveal.show(root: Instance, got: any, motion: boolean)
	local def = Weapons.def(got.kind)
	local rarity = def.rarity
	local color = Theme.rarity[rarity]
	local mythic = rarity == "Mitico"
	local layer, back = Kit.veil(root, 650, hex("16060c"), 1)
	TweenService:Create(back, TweenInfo.new(0.2), { BackgroundTransparency = 0.35 }):Play()

	local function rays(size: number, transparency: number): ImageLabel
		local img = Kit.make("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(640, 330),
			Size = UDim2.fromOffset(size, size),
			BackgroundTransparency = 1,
			Image = Images.get(if mythic then "ui_rays_mythic" else "ui_rays"),
			ImageColor3 = if mythic then Theme.white else color,
			ImageTransparency = transparency,
			Parent = layer,
		})
		return img
	end
	local big = rays(1100, 0.35)
	local small = rays(640, 0.55)
	if motion then
		spin(big, 14)
		spin(small, 9)
	end

	-- a arma cresce do nada, passa do ponto e assenta
	local holder = Kit.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(640, 320),
		Size = UDim2.fromOffset(0, 0),
		BackgroundTransparency = 1,
		Parent = layer,
	})
	local icon = WeaponView.icon(holder, got.kind, 0, 0, 220)
	icon.Size = UDim2.fromScale(1, 1)
	TweenService:Create(holder, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(220, 220) }):Play()
	if motion then
		TweenService:Create(holder, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Rotation = 8 }):Play()
	end

	Kit.ribbon(layer, t(if mythic then "weapon.revealMythic" else "weapon.reveal"), 390, 110, 500, 66, 30, if mythic then "premium" else "gold")
	local name = WeaponView.name(got.kind)
	Kit.text(layer, name, 240, 448, 800, 44, { size = 34, color = Theme.white, outline = 3, pixel = true })
	local _, plate = Kit.box(layer, 470, 500, 340, 44, 3, color)
	Kit.text(plate, `{t(`rarity.{rarity}`)} · {t("weapon.grade", { n = got.grade })}`, 0, 0, 334, 38, { size = 22, color = Theme.white, outline = 2 })
	local tapText = if Console.isGamepad()
		then t("summon.gamepadTap", { btn = Console.buttonName(Enum.KeyCode.ButtonA) })
		else t("summon.tap")
	Kit.text(layer, tapText, 340, 566, 600, 26, { size = 16, color = hex("ffe8c0"), outline = 2 })

	Sfx.play("levelUp")
	Sfx.open(rarity)

	local closed = false
	local handle: any
	local function close()
		if closed then
			return
		end
		closed = true
		if handle then
			handle.pop()
		end
		layer:Destroy()
	end
	Kit.click(back, close)
	handle = Console.layer(layer, { onConfirm = close, onBack = close })
	task.delay(SHOW, close)
end

return WeaponReveal
