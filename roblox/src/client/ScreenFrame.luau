--!nonstrict
-- Tela cheia com toalha xadrez, título, abas e botão de fechar (Heróis, Bolsa, Loja, Missões).
local Console = require("./Console")
local Images = require("./Images")
local Kit = require("./Kit")
local Modern = require("./Modern")
local Stage = require("./Stage")
local Theme = require("./Theme")

local ScreenFrame = {}
local hex = Theme.hex

ScreenFrame.TOP = 86 -- começo do conteúdo
ScreenFrame.HEAD_W = 1166 -- largura útil do topo

export type Options = {
	title: string,
	icon: string?, -- ícone do pacote novo (ui_modern) ao lado do título
	tabs: { { id: string, text: string } }?,
	tabWidth: number?,
	right: number?, -- largura ocupada no canto direito (moedas)
	onTab: ((string) -> ())?,
	onClose: () -> (),
}

-- Devolve { screen, head, setTab }
function ScreenFrame.new(root: Instance, o: Options): any
	local screen = Kit.veil(root, 400, Theme.back, 0)
	Stage.fill(Kit.make("ImageLabel", {
		BackgroundTransparency = 1,
		ZIndex = -9,
		Image = Images.get("ui_cloth"),
		ScaleType = Enum.ScaleType.Tile,
		TileSize = UDim2.fromOffset(64, 64),
		Parent = screen,
	}))
	-- a toalha escurece nas bordas, para o papel saltar
	local dark = Stage.fill(Kit.frame(screen, 0, 0, 1280, 720, hex("16060c"), 0))
	dark.ZIndex = -8
	Kit.make("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(0.5, 0.8), NumberSequenceKeypoint.new(1, 0.25) }),
		Parent = dark,
	})
	-- faixa laranja do estilo novo (pacote Steal with Spider Arms): título branco grosso, ícone e o X vermelho
	local bandOuter = Modern.box(screen, 14, 12, 1188, 64, Modern.C.ink, 14)
	local head = Modern.box(bandOuter, 3, 3, 1182, 58, Theme.white, 12)
	Modern.gradient(head, Modern.C.banner)
	local sun = Modern.box(head, 6, 3, 1170, 18, Theme.white, 9)
	sun.BackgroundTransparency = 0.72
	local left = math.max(0, Stage.topbarRight() - 25) -- os botões do Roblox ficam neste canto
	local titleX = left
	if o.icon then
		local art = Modern.icon(head, o.icon, left - 8, -12, 78)
		art.ZIndex = 5
		art.Rotation = -8
		titleX = left + 70
	end
	Modern.text(head, o.title, titleX, 0, left + 282 - titleX, 58, {
		size = 34,
		stroke = 4,
		font = Modern.titleFont,
		align = Enum.TextXAlignment.Left,
		fit = true,
	})
	Modern.button(screen, "X", 1208, 10, 62, 68, "close", o.onClose)
	Console.layer(screen, { onBack = o.onClose })
	local setTab = function(_: string) end
	if o.tabs then
		-- encolhe se não couber entre o título e as moedas
		local room = (ScreenFrame.HEAD_W - (o.right or 0) - left - 296) / #o.tabs - 4
		setTab = Kit.tabs(head, o.tabs, left + 290, 2, math.floor(math.min(o.tabWidth or 160, room)), 48, 17, o.onTab :: any)
	end
	return { screen = screen, head = head, setTab = setTab }
end

return ScreenFrame
