--!strict
-- Cores e fontes da web (src/ui/theme.css)
local Theme = {}

local function hex(s: string): Color3
	return Color3.fromHex(s)
end
Theme.hex = hex

Theme.cream = hex("f3e3c3")
Theme.creamDark = hex("e6cfa3")
Theme.creamDeep = hex("cdb084")
Theme.terracotta = hex("b5532d")
Theme.ink = hex("211016")
Theme.inkSoft = hex("5b4030")
Theme.basil = hex("4e9a3f")
Theme.basilDark = hex("2f6626")
Theme.tomato = hex("d8402f")
Theme.tomatoDark = hex("8f2116")
Theme.aqua = hex("3f8fb5")
Theme.aquaDark = hex("245a74")
Theme.wood = hex("9a6234")
Theme.flag = { hex("2f8a3f"), hex("f7f2e6"), hex("c8372d") }
Theme.gold = hex("ffd23a")
Theme.white = hex("ffffff")
Theme.corrupt = Color3.new(0.72, 0.6, 0.85) -- tinta dos inimigos corrompidos
Theme.starOff = hex("5c5c5c")
Theme.back = hex("2b1512")

-- moldura das janelas: vinho de forno com filete dourado (em volta do papel bege do cardápio)
Theme.night = hex("4a1526")
Theme.nightDark = hex("2c0b17")
Theme.nightLight = hex("6d2438")
Theme.rail = hex("f2b63c")
Theme.railLight = hex("ffe596")
Theme.railDark = hex("a9671c")

-- Cores das peças em relevo: { em cima, embaixo, base }. Cada destino do menu tem a sua, para achar sem ler.
Theme.slab = {
	primary = { hex("8fe84a"), hex("35ad3c"), hex("1c6a2c") },
	danger = { hex("ff7a4d"), hex("e0302f"), hex("8a1726") },
	neutral = { hex("52c3f2"), hex("2479d8"), hex("173f8a") },
	clay = { hex("ffb04a"), hex("ee6a2c"), hex("93331a") },
	off = { hex("a89c92"), hex("81756d"), hex("524842") },
	heroes = { hex("b27bff"), hex("7a35e0"), hex("441a8c") },
	bag = { hex("ffe45c"), hex("ffab1f"), hex("a3600f") },
	shop = { hex("ff8fa6"), hex("f0386b"), hex("92163f") },
	missions = { hex("5fe8cf"), hex("17a69a"), hex("0c5c5f") },
	play = { hex("ffc04a"), hex("ff6a26"), hex("a3300f") },
	gold = { hex("ffe884"), hex("ffb52e"), hex("a8650f") },
	night = { hex("6d2438"), hex("4a1526"), hex("2c0b17") },
	premium = { hex("ffb8f2"), hex("e23cc0"), hex("7a0f63") }, -- Loja Premium (Robux): cor que nenhum outro botão usa
} :: { [string]: { Color3 } }

Theme.rarity = {
	Comum = hex("8f8a80"),
	Raro = hex("3f9cc4"),
	Epico = hex("8a3fb0"),
	Lendario = hex("f0c02e"),
	Mitico = hex("e0457b"),
} :: { [string]: Color3 }

Theme.rarityOrder = { "Comum", "Raro", "Epico", "Lendario", "Mitico" }

Theme.rainbow = { "e5403a", "f08a2c", "f2c531", "4e9a3f", "3f8fb5", "6b4bc3", "c64fae" }

-- Uma fonte só, a de pixel (Silkscreen, a dos números da web): negrito para títulos e números, normal para o
-- que se lê. Theme.font é a de leitura, para quem não escolhe.
Theme.pixel = Font.fromId(12187371840, Enum.FontWeight.Regular, Enum.FontStyle.Normal)
Theme.fontBold = Font.fromId(12187371840, Enum.FontWeight.Bold, Enum.FontStyle.Normal)
Theme.font = Theme.pixel
Theme.READ = 1.15 -- o texto de ler sai 15% maior que o pedido, para não sumir no celular

return Theme
