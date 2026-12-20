// Modo Infinito: ondas sem fim, chefe a cada N ondas, recua ao perder. Puro.
import { createBattle, step as stepBattle, drainEvents } from './battle.js';
import { createRng, chance, deriveSeed, pick } from './rng.js';

const BACK_CLASSES = new Set(['Ranged', 'Caster', 'Support']);

export function isBossWave(n, balance) {
  return n > 0 && n % balance.waves.bossEvery === 0;
}

export function enemyLevel(n, balance) {
  return 1 + Math.floor((n - 1) * balance.waves.levelPerWave);
}

export function enemyCount(n, balance) {
  const w = balance.waves;
  if (isBossWave(n, balance)) return 1 + w.bossMinions;
  return Math.min(w.maxCount, w.baseCount + Math.floor((n - 1) / w.countEveryWaves));
}

/**
 * Monta os inimigos de uma onda sorteando do pool (brainrots com sprite).
 * Quem é de longe vai para trás; os de perto, para a frente.
 * @returns {import('./battle.js').UnitSpec[]}
 */
export function makeWave(n, pool, rng, balance) {
  if (!pool.length) throw new Error('Pool de inimigos vazio');
  const w = balance.waves;
  const level = enemyLevel(n, balance);
  const mult = w.enemyStatMult * (1 + w.enemyStatGrowthPerWave * (n - 1));
  const base = { level, hpMult: mult, atkMult: mult, defMult: mult };

  if (isBossWave(n, balance)) {
    const boss = pick(rng, pool);
    const minions = Array.from({ length: w.bossMinions }, () => pick(rng, pool));
    return [
      { ...base, hero: boss, slot: 0, lane: 0.5, isBoss: true, scale: w.bossScale, hpMult: mult * w.bossHpMult, atkMult: mult * w.bossAtkMult },
      ...minions.map((hero, i) => ({ ...base, hero, slot: 2 + i })),
    ];
  }

  const heroes = Array.from({ length: enemyCount(n, balance) }, () => pick(rng, pool));
  return formation(heroes, base);
}

/** Distribui inimigos nas vagas: perto na frente, longe atrás (até 4). */
export function formation(heroes, base) {
  const list = [...heroes].slice(0, 4);
  list.sort((a, b) => Number(BACK_CLASSES.has(a.class)) - Number(BACK_CLASSES.has(b.class)));
  const slotOrder = list.length <= 2 ? [0, 1] : [0, 1, 2, 3];
  return list.map((hero, i) => ({ ...base, hero, slot: slotOrder[i] }));
}

/** Força dos inimigos numa "onda equivalente" n (usada também pela História). */
export function enemyBase(n, balance) {
  const w = balance.waves;
  return {
    level: enemyLevel(Math.max(1, Math.round(n)), balance),
    mult: w.enemyStatMult * (1 + w.enemyStatGrowthPerWave * (n - 1)),
  };
}

/** A onda n dá invocação grátis? De bossFreeSummonsEvery em bossFreeSummonsEvery ondas (ou em todo chefe, sem esse número). */
export function summonWave(n, isBoss, balance) {
  const r = balance.rewards;
  if (!r.bossFreeSummons) return false;
  return r.bossFreeSummonsEvery ? n % r.bossFreeSummonsEvery === 0 : !!isBoss;
}

/** Recompensa de uma onda vencida (seção 8). */
export function waveReward(n, { isBoss, newRecord }, rng, balance) {
  const r = balance.rewards;
  const out = {
    gold: r.waveGoldBase + r.waveGoldPerWave * n,
    xp: r.waveXpBase + r.waveXpPerWave * n,
    gems: 0,
    items: {},
  };
  if (isBoss) {
    out.gems += r.bossGems;
    out.items[r.bossItem] = (out.items[r.bossItem] ?? 0) + (r.bossItemCount ?? 1);
  }
  if (summonWave(n, isBoss, balance)) out.freeSummons = r.bossFreeSummons;
  if (newRecord) out.gems += r.newRecordGemsPerWave;
  if (chance(rng, r.itemChance)) out.items[r.itemDrop] = (out.items[r.itemDrop] ?? 0) + 1;
  // sorte: de vez em quando a onda paga gemas a mais; bem raro, um jackpot
  if (r.jackpotChance && chance(rng, r.jackpotChance)) {
    out.lucky = 'jackpot';
    out.gems += r.jackpotGems;
    out.freeSummons = (out.freeSummons ?? 0) + r.jackpotFreeSummons;
  } else if (r.luckyChance && chance(rng, r.luckyChance)) {
    out.lucky = 'lucky';
    out.gems += r.luckyGems;
  }
  return out;
}

/**
 * @param {object} o
 * @param {import('./battle.js').UnitSpec[]} o.team time do jogador
 * @param {object[]} o.pool heróis do roster que podem aparecer como inimigos
 * @param {number} o.seed
 * @param {object} o.balance
 * @param {number} [o.wave] @param {number} [o.best]
 */
export function createInfiniteRun({ team, pool, seed, balance, wave = 1, best = 0, autoUlt = true, maxWave = Infinity }) {
  const run = {
    kind: 'infinite',
    cfg: balance,
    maxWave,
    seed,
    rng: createRng(deriveSeed(seed, 'infinite')),
    team,
    pool,
    wave: Math.min(wave, maxWave),
    best,
    autoUlt,
    phase: 'intro',
    phaseTime: 0,
    battle: null,
    battleCount: 0,
    events: [],
    totals: { gold: 0, xp: 0, gems: 0, items: {}, wins: 0, losses: 0 },
  };
  startWave(run, {});
  return run;
}

/** Sorteia já os inimigos da onda n, para a tela baixar os sprites antes de ela começar. */
function prepareWave(run, n) {
  run.upcoming = { wave: n, pool: run.pool, enemies: makeWave(n, run.pool, run.rng, run.cfg) };
}

function startWave(run, carryEnergy) {
  if (run.upcoming?.wave !== run.wave || run.upcoming.pool !== run.pool) prepareWave(run, run.wave);
  const { enemies } = run.upcoming;
  const players = run.team.map((spec) => ({ ...spec, energy: carryEnergy[spec.slot] ?? spec.energy ?? 0 }));
  run.battleCount += 1;
  run.battle = createBattle({
    players,
    enemies,
    seed: deriveSeed(run.seed, `wave-${run.battleCount}`),
    balance: run.cfg,
    autoUlt: run.autoUlt,
  });
  run.phase = 'intro';
  run.phaseTime = 0;
  run.events.push({ type: 'waveStart', wave: run.wave, boss: isBossWave(run.wave, run.cfg) });
  prepareWave(run, nextWave(run, true));
}

/** Onda que vem depois desta, ganhando ou perdendo. */
function nextWave(run, win) {
  return win ? Math.min(run.maxWave, run.wave + 1) : Math.max(1, run.wave - run.cfg.waves.loseStepBack);
}

export function setRunAutoUlt(run, on) {
  run.autoUlt = !!on;
  run.battle.autoUlt = !!on;
}

/** Teto de onda (antes de terminar o Capítulo 1 da História). */
export function setRunMaxWave(run, maxWave) {
  run.maxWave = maxWave;
}

/** Troca o time (vale a partir da próxima onda). */
export function setRunTeam(run, team) {
  run.team = team;
}

/**
 * Avança o modo infinito em dt (passo fixo). Eventos de batalha e do modo ficam em run.events.
 */
export function stepRun(run, dt) {
  const tm = run.cfg.timing;
  run.phaseTime += dt;

  if (run.phase === 'intro') {
    if (run.phaseTime >= tm.waveIntroTime) {
      run.phase = 'fight';
      run.phaseTime = 0;
    }
    return;
  }

  stepBattle(run.battle, dt);
  for (const ev of drainEvents(run.battle)) run.events.push(ev);

  if (run.phase === 'fight' && run.battle.result) {
    run.phase = 'outro';
    run.phaseTime = 0;
    const win = run.battle.result === 'win';
    const boss = isBossWave(run.wave, run.cfg);
    if (win) {
      const newRecord = run.wave > run.best;
      const reward = waveReward(run.wave, { isBoss: boss, newRecord }, run.rng, run.cfg);
      addReward(run.totals, reward);
      run.totals.wins += 1;
      if (newRecord) run.best = run.wave;
      run.events.push({ type: 'waveWin', wave: run.wave, boss, newRecord, reward });
    } else {
      run.totals.losses += 1;
      run.events.push({ type: 'waveLose', wave: run.wave, boss });
      prepareWave(run, nextWave(run, false));
    }
    return;
  }

  if (run.phase === 'outro' && run.phaseTime >= tm.waveOutroTime) {
    const win = run.battle.result === 'win';
    const carry = {};
    for (const u of run.battle.units) if (u.side === 'player') carry[u.slot] = win && u.alive ? u.energy : 0;
    if (win && run.wave >= run.maxWave) run.events.push({ type: 'waveCap', wave: run.wave });
    run.wave = nextWave(run, win);
    startWave(run, carry);
  }
}

export function drainRunEvents(run) {
  const ev = run.events;
  run.events = [];
  return ev;
}

function addReward(totals, r) {
  totals.gold += r.gold;
  totals.xp += r.xp;
  totals.gems += r.gems;
  for (const [k, v] of Object.entries(r.items)) totals.items[k] = (totals.items[k] ?? 0) + v;
}
