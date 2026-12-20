--!strict
-- Modo Infinito: ondas sem fim, chefe a cada N ondas, recua ao perder.
local Battle = require("./Battle")
local Rng = require("./Rng")
local Util = require("./Util")

local Infinite = {}

local BACK_CLASSES: { [string]: boolean } = { Ranged = true, Caster = true, Support = true }

function Infinite.isBossWave(n: number, balance: any): boolean
	return n > 0 and n % balance.waves.bossEvery == 0
end

function Infinite.enemyLevel(n: number, balance: any): number
	return 1 + math.floor((n - 1) * balance.waves.levelPerWave)
end

function Infinite.enemyCount(n: number, balance: any): number
	local w = balance.waves
	if Infinite.isBossWave(n, balance) then
		return 1 + w.bossMinions
	end
	return math.min(w.maxCount, w.baseCount + math.floor((n - 1) / w.countEveryWaves))
end

function Infinite.pickMany(rng: Rng.Rng, pool: { any }, count: number): { any }
	local out = {}
	for i = 1, count do
		out[i] = Rng.pick(rng, pool)
	end
	return out
end

-- Distribui inimigos nas vagas: perto na frente, longe atrás (até 4)
function Infinite.formation(heroes: { any }, base: any): { any }
	local list = {}
	for _, wantBack in ipairs({ false, true }) do
		for i = 1, math.min(4, #heroes) do
			if (BACK_CLASSES[heroes[i].class] == true) == wantBack then
				table.insert(list, heroes[i])
			end
		end
	end
	return Util.map(list, function(hero, i)
		return Util.merge(base, { hero = hero, slot = i - 1 })
	end)
end

-- Monta os inimigos de uma onda sorteando do pool
function Infinite.makeWave(n: number, pool: { any }, rng: Rng.Rng, balance: any): { any }
	if #pool == 0 then
		error("Pool de inimigos vazio")
	end
	local w = balance.waves
	local mult = w.enemyStatMult * (1 + w.enemyStatGrowthPerWave * (n - 1))
	local base = { level = Infinite.enemyLevel(n, balance), hpMult = mult, atkMult = mult, defMult = mult }

	if Infinite.isBossWave(n, balance) then
		local boss = Util.merge(base, {
			hero = Rng.pick(rng, pool),
			slot = 0,
			lane = 0.5,
			isBoss = true,
			scale = w.bossScale,
			hpMult = mult * w.bossHpMult,
			atkMult = mult * w.bossAtkMult,
		})
		local list = { boss }
		for i, hero in ipairs(Infinite.pickMany(rng, pool, w.bossMinions)) do
			table.insert(list, Util.merge(base, { hero = hero, slot = 1 + i }))
		end
		return list
	end
	return Infinite.formation(Infinite.pickMany(rng, pool, Infinite.enemyCount(n, balance)), base)
end

-- Força dos inimigos numa "onda equivalente" n (usada também pela História): nível e multiplicador
function Infinite.enemyBase(n: number, balance: any): (number, number)
	local w = balance.waves
	local level = Infinite.enemyLevel(math.max(1, Util.round(n)), balance)
	return level, w.enemyStatMult * (1 + w.enemyStatGrowthPerWave * (n - 1))
end

-- a onda n dá invocação grátis? de bossFreeSummonsEvery em bossFreeSummonsEvery ondas (ou em todo chefe, sem esse número)
function Infinite.summonWave(n: number, isBoss: boolean, balance: any): boolean
	local r = balance.rewards
	if not r.bossFreeSummons then
		return false
	end
	if r.bossFreeSummonsEvery then
		return n % r.bossFreeSummonsEvery == 0
	end
	return isBoss
end

function Infinite.waveReward(n: number, isBoss: boolean, newRecord: boolean, rng: Rng.Rng, balance: any): any
	local r = balance.rewards
	local out: any = {
		gold = r.waveGoldBase + r.waveGoldPerWave * n,
		xp = r.waveXpBase + r.waveXpPerWave * n,
		gems = 0,
		items = {},
	}
	if isBoss then
		out.gems += r.bossGems
		out.items[r.bossItem] = (out.items[r.bossItem] or 0) + (r.bossItemCount or 1)
	end
	if Infinite.summonWave(n, isBoss, balance) then
		out.freeSummons = r.bossFreeSummons
	end
	if newRecord then
		out.gems += r.newRecordGemsPerWave
	end
	if Rng.chance(rng, r.itemChance) then
		out.items[r.itemDrop] = (out.items[r.itemDrop] or 0) + 1
	end
	-- sorte: de vez em quando a onda paga gemas a mais; bem raro, um jackpot
	if r.jackpotChance and Rng.chance(rng, r.jackpotChance) then
		out.lucky = "jackpot"
		out.gems += r.jackpotGems
		out.freeSummons = (out.freeSummons or 0) + r.jackpotFreeSummons
	elseif r.luckyChance and Rng.chance(rng, r.luckyChance) then
		out.lucky = "lucky"
		out.gems += r.luckyGems
	end
	return out
end

-- Onda que vem depois desta, ganhando ou perdendo
local function nextWave(run: any, win: boolean): number
	return if win then math.min(run.maxWave, run.wave + 1) else math.max(1, run.wave - run.cfg.waves.loseStepBack)
end

-- Sorteia já os inimigos da onda n, para o cliente carregar as imagens antes de ela começar
local function prepareWave(run: any, n: number)
	run.upcoming = { wave = n, pool = run.pool, enemies = Infinite.makeWave(n, run.pool, run.rng, run.cfg) }
end

local function startWave(run: any, carryEnergy: { [number]: number })
	if not run.upcoming or run.upcoming.wave ~= run.wave or run.upcoming.pool ~= run.pool then
		prepareWave(run, run.wave)
	end
	run.enemies = run.upcoming.enemies
	run.players = Util.map(run.team, function(spec)
		return Util.merge(spec, { energy = carryEnergy[spec.slot] or spec.energy or 0 })
	end)
	run.battleCount += 1
	run.battleSeed = Rng.deriveSeed(run.seed, `wave-{run.battleCount}`)
	run.battle = Battle.createBattle({
		players = run.players,
		enemies = run.enemies,
		seed = run.battleSeed,
		balance = run.cfg,
		autoUlt = run.autoUlt,
	})
	run.phase = "intro"
	run.phaseTime = 0
	table.insert(run.events, { type = "waveStart", wave = run.wave, boss = Infinite.isBossWave(run.wave, run.cfg) })
	prepareWave(run, nextWave(run, true))
end

function Infinite.createInfiniteRun(o: {
	team: { any },
	pool: { any },
	seed: number,
	balance: any,
	wave: number?,
	best: number?,
	autoUlt: boolean?,
	maxWave: number?,
}): any
	local maxWave = o.maxWave or math.huge
	local run: any = {
		kind = "infinite",
		cfg = o.balance,
		maxWave = maxWave,
		seed = o.seed,
		rng = Rng.createRng(Rng.deriveSeed(o.seed, "infinite")),
		team = o.team,
		pool = o.pool,
		wave = math.min(o.wave or 1, maxWave),
		best = o.best or 0,
		autoUlt = o.autoUlt ~= false,
		phase = "intro",
		phaseTime = 0,
		battleCount = 0,
		events = {},
		totals = { gold = 0, xp = 0, gems = 0, items = {}, wins = 0, losses = 0 },
	}
	startWave(run, {})
	return run
end

function Infinite.setRunAutoUlt(run: any, on: boolean)
	run.autoUlt = on
	run.battle.autoUlt = on
end

-- Troca o time (vale a partir da próxima onda)
function Infinite.setRunTeam(run: any, team: { any })
	run.team = team
end

local function addReward(totals: any, r: any)
	totals.gold += r.gold
	totals.xp += r.xp
	totals.gems += r.gems
	for k, v in pairs(r.items) do
		totals.items[k] = (totals.items[k] or 0) + v
	end
end

-- Avança em passo fixo. Os eventos da batalha e do modo ficam em run.events.
function Infinite.stepRun(run: any, dt: number)
	local tm = run.cfg.timing
	run.phaseTime += dt

	if run.phase == "intro" then
		if run.phaseTime >= tm.waveIntroTime then
			run.phase = "fight"
			run.phaseTime = 0
		end
		return
	end

	Battle.step(run.battle, dt)
	for _, ev in ipairs(Battle.drainEvents(run.battle)) do
		table.insert(run.events, ev)
	end

	if run.phase == "fight" and run.battle.result then
		run.phase = "outro"
		run.phaseTime = 0
		local boss = Infinite.isBossWave(run.wave, run.cfg)
		if run.battle.result == "win" then
			local newRecord = run.wave > run.best
			local reward = Infinite.waveReward(run.wave, boss, newRecord, run.rng, run.cfg)
			addReward(run.totals, reward)
			run.totals.wins += 1
			if newRecord then
				run.best = run.wave
			end
			table.insert(run.events, { type = "waveWin", wave = run.wave, boss = boss, newRecord = newRecord, reward = reward })
		else
			run.totals.losses += 1
			table.insert(run.events, { type = "waveLose", wave = run.wave, boss = boss })
			prepareWave(run, nextWave(run, false))
		end
		return
	end

	if run.phase == "outro" and run.phaseTime >= tm.waveOutroTime then
		local win = run.battle.result == "win"
		local carry = {}
		for _, u in ipairs(run.battle.units) do
			if u.side == "player" then
				carry[u.slot] = if win and u.alive then u.energy else 0
			end
		end
		if win and run.wave >= run.maxWave then
			table.insert(run.events, { type = "waveCap", wave = run.wave })
		end
		run.wave = nextWave(run, win)
		startWave(run, carry)
	end
end

function Infinite.drainRunEvents(run: any): { any }
	local ev = run.events
	run.events = {}
	return ev
end

return Infinite
