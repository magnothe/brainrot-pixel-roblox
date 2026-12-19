--!nonstrict
-- Telas da História: escolha de modo, mapa-múndi, mapa do capítulo com o painel da fase, e resultado.
-- Quem decide qual abrir é o StoryFlow.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Game = require(Shared.Game)
local Heroes = require(Shared.Core.Heroes)
local Roster = require(Shared.Core.Roster)
local Story = require(Shared.Core.Story)
local Text = require(Shared.Text)
local Arena = require("./Arena")
local Console = require("./Console")
local Images = require("./Images")
local Kit = require("./Kit")
local Sprite = require("./Sprite")
local Stage = require("./Stage")
local Theme = require("./Theme")
local Variant = require("./Variant")

local t = Text.t
local hex = Theme.hex
local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
local balance, story = Game.balance, Game.story
local LAST = Story.STAGES_PER_CHAPTER
local AUTO_NEXT = 3 -- segundos até ir sozinho para a próxima fase

local StoryScreens = {}

-- Borda amarela piscando (dica do tutorial). Devolve a função que anda o tempo.
local function hint(target: GuiObject, w: number, h: number): (number) -> ()
	local glow = Kit.frame(target, 0, 0, w, h, Theme.gold)
	glow.ZIndex = -1
	return function(time: number)
		local s = if time % 1.4 < 0.7 then 3 else 7
		glow.Position = UDim2.fromOffset(-s, -s)
		glow.Size = UDim2.fromOffset(w + s * 2, h + s * 2)
	end
end

-- Fundo e cabeçalho comuns aos dois mapas
-- onHome (opcional) põe ao lado do voltar um botão que vai direto para a luta do Infinito
local function mapFrame(root: Instance, scene: string, title: string, back: string, stars: string, onBack: () -> (), onHome: (() -> ())?): (GuiObject, any)
	local screen = Kit.veil(root, 300, Theme.back, 0)
	local handle = Console.layer(screen, { onBack = onBack })
	local painting = Arena.new(screen)
	painting.ZIndex = -9
	Arena.set(painting, scene)
	local left = math.max(14, Stage.topbarRight() + 8)
	Kit.button(screen, `< {back}`, left, 12, 120, 64, "neutral", onBack)
	local x = left + 130
	if onHome then
		Kit.button(screen, t("story.toInfinite"), x, 12, 130, 64, "primary", onHome)
		x += 140
	end
	local head = Kit.panel(screen, x, 12, 1266 - x, 64)
	Kit.band(head, title, -8, -8, 720, 58, 22)
	local w = Kit.textWidth(stars, 17)
	local right = 1266 - x - 22
	Kit.text(head, stars, right - w - 4, 2, w, 38, { size = 17, align = RIGHT })
	Kit.icon(head, "star", right - w - 34, 10, 22)
	return screen, handle
end

------------------------------------------------------------ escolha de modo

-- on = { infinite, story, close }
function StoryScreens.play(root: Instance, save: any, on: any): any
	local picked = false
	local body, close = Kit.modal(root, t("play.title"), 720, 262, function()
		if not picked then
			on.close()
		end
	end)
	local nxt = Story.nextStage(save)
	local function card(x: number, kind: string, icon: string, colors: { string }, tag: string, tagColor: Color3, onClick: () -> ())
		Kit.frame(body, x, 5, 350, 256, Theme.ink, 0.6)
		local outer, inner = Kit.box(body, x, 0, 350, 256, 3, hex("fff6e0"))
		local _, art = Kit.box(inner, 14, 14, 316, 100, 3, Theme.white)
		Variant.gradient(art, colors, 90)
		Kit.make("ImageLabel", { -- um pedaço do cenário do modo
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = Images.get(if kind == "story" then "bg_beach_tralala_1" else "bg_piazza_arena_3"),
			ImageRectOffset = Vector2.new(0, 455),
			ImageRectSize = Vector2.new(860, 261),
			Parent = art,
		})
		Kit.packIcon(art, icon, 10, 24, 64)
		Kit.text(inner, t(`play.{kind}`), 0, 120, 344, 30, { size = 22, bold = true })
		Kit.text(inner, t(`play.{kind}Desc`), 14, 152, 316, 40, { size = 13, wrap = true })
		local w = Kit.textWidth(tag, 14) + 24
		local _, plate = Kit.box(inner, (344 - w) / 2, 204, w, 30, 2, tagColor)
		Kit.text(plate, tag, 0, 0, w - 4, 25, { size = 14, color = Theme.white })
		Kit.click(outer, function()
			picked = true
			close()
			onClick()
		end)
		return outer
	end
	card(0, "infinite", "sword", { "cfe7f2", "9dc9de" }, t("play.running"), Theme.aqua, on.infinite)
	local tag = if nxt then t("play.continue", { id = `{nxt.chapter}-{nxt.stage}` }) else t("play.allDone")
	local storyCard = card(370, "story", "guild", { "f6d79b", "e9a65c" }, tag, Theme.terracotta, on.story)
	local tick = if save.story.tutorial == "play" then hint(storyCard, 350, 256) else function(_: number) end
	return { tick = tick, close = close }
end

------------------------------------------------------------ mapa-múndi

-- on = { pick(capítulo), back }
function StoryScreens.world(root: Instance, save: any, cycleWanted: number?, on: any): any
	local maxCycle = Story.maxUnlockedCycle(save, story)
	local nxt = Story.nextStage(save)
	local cycle = math.min(maxCycle, cycleWanted or (if nxt then Story.chapterCycle(story, nxt.chapter) else maxCycle))
	local tutorial = save.story.tutorial == "play"
	local self: any = {}

	local function buildNode(i: number, c: any)
		local screen = self.screen
		local x, y = story.worldNodes[i][1], story.worldNodes[i][2]
		local locked = not Story.isChapterUnlocked(save, c.id)
		if locked then
			local fog = Kit.make("ImageLabel", {
				Position = UDim2.fromOffset(x - 180, y - 128),
				Size = UDim2.fromOffset(360, 240),
				BackgroundTransparency = 1,
				Image = Images.get("ui_fog"),
				ImageRectOffset = Vector2.new((i - 1) % 2 * 360, (i - 1) // 2 * 240),
				ImageRectSize = Vector2.new(360, 240),
				ImageTransparency = 0.07,
				Parent = screen,
			})
			self.fogs[i] = { label = fog, x = x - 180, y = y - 128 }
		end
		local name = t(`story.biome.{c.key}`)
		local w = math.max(170, Kit.textWidth(name, 16) + 30)
		local node = Kit.frame(screen, x - w / 2, y + 62, w, 72)
		node.ZIndex = 3
		Kit.frame(node, 0, 5, w, 72, Theme.ink, 0.65)
		local _, edge = Kit.box(node, 0, 0, w, 72, 3, if locked then hex("7a7090") else Theme.terracotta)
		local iw = w - 10
		local inner = Kit.frame(edge, 2, 2, iw, 62, if locked then hex("b9b2c6") else Theme.cream)
		local color = if locked then hex("4a4058") else Theme.ink
		Kit.text(inner, t("story.chapter", { n = c.id }), 0, 1, iw, 16, { size = 12, color = if locked then color else hex("7c3219") })
		Kit.text(inner, name, 0, 17, iw, 22, { size = 16, color = color })
		local foot = if locked then t("story.locked") else `{Story.chapterStars(save, c.id)}/30`
		local fw = Kit.textWidth(foot, 12)
		Kit.icon(inner, if locked then "lock" else "star", (iw - fw - 20) / 2, 41, 15)
		Kit.text(inner, foot, (iw - fw - 20) / 2 + 20, 40, fw, 17, { size = 12, color = color, align = LEFT })
		Kit.click(node, function()
			if locked then
				Kit.toast(t("story.lockedHint"))
			else
				on.pick(c.id)
			end
		end)
		if tutorial and c.id == 1 then
			self.hint = hint(node, w, 72)
			self.arrow = Kit.arrow(screen, t("tutorial.story"), 220, x, y + 50, false)
		end
	end

	local function build()
		if self.handle then
			self.handle.pop()
		end
		if self.screen then
			self.screen:Destroy()
		end
		local chapters = Story.cycleChapters(story, cycle)
		local total = 0
		for _, c in ipairs(chapters) do
			total += Story.chapterStars(save, c.id)
		end
		local title = t("story.worldTitle") .. (if cycle > 1 then ` · {t("story.cycle", { n = cycle })}` else "")
		local screen, handle = mapFrame(root, "worldmap", title, t("story.toInfinite"), `{total}/{#chapters * 30}`, on.back)
		self.screen, self.handle = screen, handle
		self.waves, self.fogs = {}, {} -- brilho no mar e névoa
		self.arrow, self.hint = nil, nil
		for i = 0, 11 do
			self.waves[i] = Kit.frame(screen, 0, (i * 37 % 180) * 4, 12, 4, Theme.white, 0.78)
		end
		for i, c in ipairs(chapters) do
			buildNode(i, c)
		end

		if maxCycle > 1 then
			local function go(delta: number, text: string, x: number)
				local can = cycle + delta >= 1 and cycle + delta <= maxCycle
				Kit.button(screen, text, x, 664, 210, 40, if can then "neutral" else "off", function()
					cycle += delta
					build()
				end)
			end
			go(-1, `< {t("story.cyclePrev")}`, 350)
			Kit.text(screen, t("story.cycle", { n = cycle }), 565, 664, 150, 38, { size = 22, color = Theme.gold, outline = 2 })
			go(1, `{t("story.cycleNext")} >`, 720)
		end
	end
	build()

	function self.tick(time: number, motion: boolean)
		local steps = if motion then math.floor(time * 6) else 0
		for i, w in pairs(self.waves) do
			w.Position = UDim2.fromOffset((i * 83 + steps) % 320 * 4, w.Position.Y.Offset)
		end
		for i, f in pairs(self.fogs) do
			local dx = if motion then math.floor(math.sin(time * 0.4 + i) * 2 + 0.5) * 4 else 0
			f.label.Position = UDim2.fromOffset(f.x + dx, f.y)
		end
		if self.arrow then
			self.hint(time)
			self.arrow.Position = UDim2.fromOffset(0, if motion and time % 1 < 0.5 then -8 else 0)
		end
	end
	function self.close()
		if self.handle then
			self.handle.pop()
		end
		self.screen:Destroy()
	end
	return self
end

------------------------------------------------------------ mapa do capítulo

-- Pedaço da linha entre dois nós, começando a `from` do primeiro
local function segment(parent: Instance, a: { number }, b: { number }, from: number, len: number, thick: number, color: Color3, transparency: number)
	local dx, dy = b[1] - a[1], b[2] - a[2]
	local k = (from + len / 2) / math.sqrt(dx * dx + dy * dy)
	local f = Kit.frame(parent, a[1] + dx * k, a[2] + dy * k, len, thick, color, transparency)
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Rotation = math.deg(math.atan2(dy, dx))
end

-- Trilha ligando as fases: pontilhada, e cheia até onde o jogador já venceu
local function drawPath(parent: Instance, nodes: { any }, done: number)
	for layer = 1, 2 do
		for i = 1, #nodes - 1 do
			local a, b = nodes[i], nodes[i + 1]
			local total = math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
			if layer == 1 then
				segment(parent, a, b, 0, total, 16, Theme.ink, 0.45)
			elseif i <= done then
				segment(parent, a, b, 0, total, 8, Theme.gold, 0)
			else
				for at = 0, total - 10, 20 do
					segment(parent, a, b, at, 10, 8, hex("e9d6ae"), 0)
				end
			end
		end
	end
end

local function disc(parent: Instance, x: number, y: number, w: number, h: number, color: Color3, transparency: number?): Frame
	local f = Kit.frame(parent, x, y, w, h, color, transparency)
	Kit.make("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = f })
	return f
end

local NODE = {
	open = { "b5532d", "7c3219" },
	cleared = { "4e9a3f", "2f6626" },
	locked = { "7d7468", "5a5248" },
	boss = { "6a2a9a", "3d145e" },
	bossCleared = { "d79a1d", "8f6410" },
}

-- Painel da direita: inimigos, poder, recompensa e o botão de lutar. Devolve as funções que andam as animações.
local function stagePanel(parent: Instance, save: any, chapter: any, stage: number, power: number, on: any): { (number) -> () }
	local ticks = {}
	local info = Story.stageInfo(chapter, stage, balance)
	local open = Story.isStageUnlocked(save, chapter.id, stage)
	local prog = Story.stageProgress(save, chapter.id, stage)
	local reward = Story.stageRewardPreview(save, chapter, stage, balance)
	local body = Kit.panel(parent, 936, 88, 330, 618)
	Kit.band(body, t("story.stage", { id = `{chapter.id}-{stage}` }), -8, -8, 324, 44, 20)
	local y = 46
	if info.isBoss then
		local real = Roster.findHero(Game.roster, chapter.boss) or Story.chapterBoss(chapter, Game.roster, Game.manifestIds)
		Kit.text(body, t("story.bossStage"), 0, y, 308, 16, { size = 12, color = hex("6a2a9a") })
		Kit.text(body, real.name, 0, y + 16, 308, 20, { size = Kit.fit(real.name, 15, 300), color = hex("6a2a9a"), bold = true })
		y += 42
	end

	local _, art = Kit.box(body, 0, y, 308, 108, 3, Theme.white)
	Variant.gradient(art, { "e9dcf3", "c6b2d8" }, 90)
	Kit.frame(art, 0, 76, 302, 26, Theme.ink, 0.8)
	local enemies = if info.isBoss
		then { Story.chapterBoss(chapter, Game.roster, Game.manifestIds) }
		else Story.chapterPool(chapter, Game.roster, Game.manifestIds)
	local n = math.min(3, #enemies)
	local ew, eh = if info.isBoss then 150 else 94, if info.isBoss then 94 else 86
	for i = 1, n do
		local zone = Kit.frame(art, (302 - n * ew) / 2 + (i - 1) * ew, 4 + 94 - eh, ew, eh)
		Images.loadHero(enemies[i].id)
		table.insert(ticks, Sprite.view(zone, enemies[i].id, ew, eh, { flip = true, tint = Theme.corrupt }))
	end
	y += 118

	Kit.icon(body, "swords", 0, y, 18)
	Kit.text(body, `{info.waves} {t("story.wavesWord")}`, 24, y, 100, 18, { size = 13, align = LEFT })
	Kit.text(body, t("story.enemyLevel", { a = info.enemyLevel, b = info.maxEnemyLevel }), 108, y, 200, 18, { size = 12, align = RIGHT })
	y += 26
	local _, box = Kit.box(body, 0, y, 308, 54, 3, Theme.ink)
	for i, row in ipairs({
		{ t("story.recPower"), info.recommendedPower, Theme.gold },
		{ t("story.yourPower"), power, if power < info.recommendedPower then hex("ff8a7a") else hex("9ff08a") },
	}) do
		Kit.text(box, row[1], 8, 3 + (i - 1) * 22, 190, 20, { size = 13, color = Theme.white, align = LEFT })
		Kit.text(box, Text.number(row[2]), 190, 3 + (i - 1) * 22, 104, 20, { size = 15, color = row[3], align = RIGHT, bold = true })
	end
	y += 62

	Kit.text(body, t(if reward.first then "story.firstReward" else "story.repeatReward"), 0, y, 308, 18, { size = 12, color = Theme.inkSoft, align = LEFT })
	y += 28 + Kit.rewards(body, 0, y + 20, 308, reward)
	Kit.starRow(body, 0, y, if prog then prog.stars or 0 else 0, 20)
	Kit.text(body, t("story.starsHint"), 72, y - 4, 236, 30, { size = 11, color = Theme.inkSoft, align = LEFT, wrap = true })
	if not open then
		Kit.text(body, t("story.stageLocked"), 0, 518, 308, 18, { size = 12, color = Theme.inkSoft })
	end
	Kit.button(body, t("story.editTeam"), 0, 542, 122, 50, "neutral", on.team, "heroes")
	local fight = Kit.button(body, t(if open then "story.fight" else "story.locked"), 130, 542, 178, 50, if open then "primary" else "off", function()
		on.fight(stage)
	end)
	if open and save.story.tutorial == "play" then
		table.insert(ticks, hint(fight, 178, 50))
	end
	return ticks
end

-- on = { fight(fase), team, back, home }
function StoryScreens.chapter(root: Instance, getSave: () -> any, chapterId: number, on: any): any
	local save = getSave()
	local chapter = Story.chapterById(story, chapterId)
	local title = `{t("story.chapter", { n = chapterId })} · {t(`story.biome.{chapter.key}`)}`
	if (chapter.cycle or 1) > 1 then
		title ..= ` · {t("story.cycle", { n = chapter.cycle })}`
	end
	local screen, handle = mapFrame(root, chapter.bg, title, t("story.toMap"), `{Story.chapterStars(save, chapterId)}/30`, on.back, on.home)
	Stage.fill(Kit.frame(screen, 0, 0, 1280, 720, hex("140804"), 0.72)).ZIndex = -8 -- escurece o cenário
	local map = Kit.frame(screen, 0, 0, 1280, 720)

	local selected, done = 0, 0
	for s = 1, LAST do
		if Story.isStageCleared(save, chapterId, s) then
			done = s
		elseif selected == 0 and Story.isStageUnlocked(save, chapterId, s) then
			selected = s
		end
	end
	selected = math.max(1, selected)
	drawPath(map, story.mapNodes, done)

	local self: any = {}
	local rings, pulses, ticks = {}, {}, {}
	local panel: Frame? = nil
	local panelKey = ""

	function self.refresh()
		save = getSave()
		for s, ring in ipairs(rings) do
			ring.Visible = s == selected
		end
		local power = Heroes.teamPowerOf(save, Game.roster, save.activeTeam, balance)
		local key = `{selected}|{power}`
		if key ~= panelKey then
			panelKey = key
			if panel then
				panel:Destroy()
			end
			panel = Kit.frame(screen, 0, 0, 1280, 720)
			ticks = stagePanel(panel :: Frame, save, chapter, selected, power, on)
			Console.ensureFocus()
		end
	end

	for s, at in ipairs(story.mapNodes) do
		local open = Story.isStageUnlocked(save, chapterId, s)
		local cleared = Story.isStageCleared(save, chapterId, s)
		local boss = s == LAST
		local size = if boss then 88 else 66
		local look = if cleared then "cleared" elseif open or boss then "open" else "locked"
		if boss then
			look = if cleared then "bossCleared" else "boss"
		end
		local c = NODE[look]
		local node = Kit.frame(map, at[1], at[2], size, size)
		node.AnchorPoint = Vector2.new(0.5, 0.5)
		node.ZIndex = 2
		rings[s] = disc(node, -7, -7, size + 14, size + 14, Theme.gold)
		if boss then
			disc(node, -4, -4, size + 8, size + 8, if cleared then Theme.gold else hex("ff2433"), 0.45)
		end
		disc(node, 0, 5, size, size, Theme.ink, 0.6)
		disc(node, 0, 0, size, size, Theme.ink)
		disc(node, 3, 3, size - 6, size - 6, hex(c[2]))
		disc(node, 3, 3, size - 6, size - 12, hex(c[1]))
		local id = `{chapterId}-{s}`
		local marked = cleared or not open -- estrelas ou cadeado embaixo do número
		Kit.text(node, id, 0, if marked then size / 2 - 18 else 0, size, if marked then 18 else size - 4, {
			size = Kit.fit(id, if boss then 18 else 15, size - 12),
			color = if open then Theme.white else hex("e2ddd2"),
			outline = 1.5,
		})
		if not open then
			Kit.icon(node, "lock", size / 2 - 8, size / 2 + 2, 16)
		elseif cleared then
			Kit.starRow(node, size / 2 - 21, size / 2 + 3, Story.stageProgress(save, chapterId, s).stars or 0, 13)
		else
			pulses[s] = Kit.make("UIScale", { Parent = node })
		end
		Kit.click(node, function()
			selected = s
			self.refresh()
		end)
	end
	self.refresh()
	local arrow = if save.story.tutorial == "play" and chapterId == 1
		then Kit.arrow(screen, t("tutorial.story"), 220, story.mapNodes[1][1], story.mapNodes[1][2] - 46, false)
		else nil

	function self.tick(time: number, motion: boolean)
		for _, f in ipairs(ticks) do
			f(if motion then time else 0)
		end
		for _, p in pairs(pulses) do
			p.Scale = if motion then 1 + math.floor((1 - math.abs(time / 0.9 % 2 - 1)) * 3) / 3 * 0.1 else 1
		end
		if arrow then
			arrow.Position = UDim2.fromOffset(0, if motion and time % 1 < 0.5 then -8 else 0)
		end
	end
	function self.close()
		handle.pop()
		screen:Destroy()
	end
	return self
end

------------------------------------------------------------ resultado

-- result = { win, chapter, stage, reward }; on = { home, map, retry, next? }
function StoryScreens.result(root: Instance, result: any, on: any): any
	local win, r = result.win, result.reward
	local hero = if r and r.rescue then Roster.findHero(Game.roster, r.rescue.heroId) else nil
	local unlocked = if r then r.unlocked or {} else {}
	local W = 560
	local h = 150
	if win then -- a altura da janela depende do que veio na recompensa
		local probe = Instance.new("Frame")
		h = 222 + Kit.rewards(probe, 0, 0, W, r) + (if hero then 114 else 0) + #unlocked * 40
		probe:Destroy()
	end
	local autoNext = if on.next then on.autoNext else nil -- "ir para a próxima sozinho"
	if autoNext then
		h += 40
	end
	local body, close = Kit.modal(root, t(if win then "story.victory" else "story.defeat"), W, h, nil, true)
	local id = `{result.chapter}-{result.stage}`
	Kit.text(body, t(if win then "story.resultWin" else "story.resultLose", { id = id }), 0, 0, W, 28, { size = 20, bold = true })
	local starIcons, ticks = {}, {}
	if win then
		for i = 1, 3 do
			local star = Kit.icon(body, "star", W / 2 + (i - 2) * 68, 66, 46)
			star.AnchorPoint = Vector2.new(0.5, 0.5)
			star.ImageColor3 = Theme.starOff
			starIcons[i] = star
		end
		Kit.text(body, t("story.starsHint"), 0, 98, W, 18, { size = 12, color = Theme.inkSoft })
		Kit.text(body, t(if r.first then "story.firstReward" else "story.repeatReward"), 0, 124, W, 18, { size = 13, color = Theme.inkSoft, align = LEFT })
		local y = 154 + Kit.rewards(body, 0, 146, W, r)
		if hero then
			local _, card = Kit.box(body, 0, y, W, 106, 3, hex("fff6e0"))
			Images.loadHero(hero.id)
			table.insert(ticks, Sprite.view(Kit.frame(card, 4, 2, 130, 96), hero.id, 130, 96, { anim = "victory" }))
			local key = if r.rescue.isNew then "story.rescueNew" elseif r.rescue.seal then "story.rescueSeal" else "story.rescueCoins"
			Kit.text(card, t(key, { name = hero.name, n = r.rescue.coins }), 144, 4, W - 160, 92, { size = 15, align = LEFT, wrap = true })
			y += 114
		end
		for _, u in ipairs(unlocked) do
			local _, row = Kit.box(body, 0, y, W, 34, 2, Theme.basil)
			Kit.icon(row, "key", 8, 5, 20)
			local text = t(`story.unlock.{u}`)
			Kit.text(row, text, 36, 0, W - 48, 30, { size = Kit.fit(text, 14, W - 52), color = Theme.white, align = LEFT })
			y += 40
		end
	else
		Kit.text(body, t("story.loseTip"), 0, 36, W, 44, { size = 14, color = Theme.inkSoft, wrap = true })
	end

	local done = false -- um botão (ou o automático) já foi usado
	local function button(text: string, x: number, w: number, variant: string, fn: () -> ()): Frame
		return Kit.button(body, text, x, h - 48, w, 48, variant, function()
			if done then
				return
			end
			done = true
			close()
			fn()
		end)
	end
	local autoOn, hasNext, counter = false, on.next ~= nil, nil
	if on.next then
		button(t("story.toInfinite"), 0, 110, "neutral", on.home)
		button(t("story.toMap"), 118, 90, "neutral", on.map)
		button(t("story.retry"), 216, 150, "neutral", on.retry)
		button(`{t(if result.stage >= LAST then "story.nextChapter" else "story.next")} >`, 374, 186, "primary", on.next)
	end
	if autoNext then
		autoOn = autoNext.get()
		local row = Kit.frame(body, 0, h - 88, W, 32)
		local _, box = Kit.box(row, 0, 3, 26, 26, 3, hex("fff6e0"))
		local mark = Kit.frame(box, 3, 3, 14, 14, Theme.basil)
		mark.Visible = autoOn
		Kit.text(row, t("story.autoNext", { n = AUTO_NEXT }), 34, 0, W - 100, 32, { size = 14, align = LEFT })
		counter = Kit.text(row, "", W - 60, 0, 60, 32, { size = 22, color = Theme.basilDark, bold = true })
		Kit.click(row, function()
			autoOn = not autoOn
			mark.Visible = autoOn
			autoNext.set(autoOn)
			counter.Text = ""
		end)
	end
	if not on.next then
		button(t("story.toInfinite"), 30, 150, "neutral", on.home)
		button(t("story.toMap"), 190, 130, "neutral", on.map)
		button(t("story.retry"), 330, 200, "primary", on.retry)
	end

	return {
		tick = function(time: number)
			for i, star in ipairs(starIcons) do
				local k = time - 0.25 - i * 0.32
				star.ImageColor3 = if k >= 0 and i <= r.stars then Theme.white else Theme.starOff
				local s = if k < 0 then 46 elseif k < 0.12 then 66 else 56
				star.Size = UDim2.fromOffset(s, s)
			end
			for _, f in ipairs(ticks) do
				f(time)
			end
			if autoOn and not done and hasNext then
				local left = math.ceil(AUTO_NEXT - time)
				if left <= 0 then
					done = true
					close()
					on.next()
				elseif counter then
					counter.Text = `{left}…`
				end
			end
		end,
	}
end

return StoryScreens
