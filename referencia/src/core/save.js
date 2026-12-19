// Save do jogador: schema versionado, migração e operações puras.
// Nada aqui toca em localStorage: isso fica em src/storage/.
import { createRng, deriveSeed } from './rng.js';
import { wornSkin } from './skins.js';
import { applyWeaponToSpec, weaponOf } from './weapons.js';

export const SAVE_VERSION = 3;
export const TEAM_SLOTS = 4;
export const TEAM_COUNT = 3;

/** Save novo: 500 gemas, 1000 de ouro e nenhum herói; o time sai dos giros grátis (core/starter.js). */
export function createNewSave(balance, now, seed) {
  const st = balance.start;
  const heroes = {};
  for (const id of st.heroes) heroes[id] = { level: 1, seals: 0, copies: 1, obtainedAt: now };
  const team = [...st.team, null, null, null, null].slice(0, TEAM_SLOTS).map((id) => (id && heroes[id] ? id : null));
  return {
    saveVersion: SAVE_VERSION,
    createdAt: now,
    updatedAt: now,
    seed: seed >>> 0 || 1,
    player: { level: 1, xp: 0 },
    wallet: { gold: st.gold, gems: st.gems, brainCoins: 0 },
    freeSummons: st.freeSummons,
    // giros grátis da conta nova; results guarda o que já saiu, para continuar se o jogo for fechado no meio
    starter: { done: st.heroes.length > 0, results: [] },
    heroes,
    // heróis já vendidos (cada um só vende uma vez)
    sold: {},
    teams: Array.from({ length: TEAM_COUNT }, (_, i) => ({ slots: i === 0 ? team : Array(TEAM_SLOTS).fill(null) })),
    activeTeam: 0,
    inventory: {},
    infinite: { wave: 1, best: 0, wins: 0 },
    idle: { lastSeen: now, pending: null },
    settings: { volume: 0.8, music: 0.6, lang: 'pt', quality: 'high', autoUlt: true, speed: 1 },
    stats: { wavesWon: 0, summons: 0, levelUps: 0, storyWins: 0, idleCollects: 0 },
    // História: progresso por fase ("1-3": {stars, clears}), diálogos vistos e passo do tutorial
    story: { stages: {}, seen: {}, tutorial: 'summon' },
    // Loja e Missões diárias (reiniciam quando muda o dia)
    shop: null,
    missions: null,
    gacha: { pityMythic: 0, pityLegendary: 0, total: 0, rng: createRng(deriveSeed(seed >>> 0 || 1, 'gacha')) },
  };
}

// Migrações: cada função leva da versão N para N+1.
const MIGRATIONS = {
  // v1 → v2: Modo História. Quem já jogou (invocou ou passou da onda 1) pula o tutorial.
  1: (s) => {
    const played = (s.stats?.summons ?? 0) > 0 || (s.infinite?.best ?? 0) > 1;
    return { ...s, story: { stages: {}, seen: {}, tutorial: played ? 'done' : 'summon' }, saveVersion: 2 };
  },
  // v2 → v3: giros iniciais. Conta que já existia fica com os heróis que tem.
  2: (s) => ({ ...s, starter: { done: true, results: [] }, saveVersion: 3 }),
};

function isObj(v) {
  return v && typeof v === 'object' && !Array.isArray(v);
}

/** Preenche campos que faltarem com os valores padrão (sem sobrescrever o que existe). */
function fillDefaults(target, defaults) {
  for (const [k, v] of Object.entries(defaults)) {
    if (!(k in target) || target[k] === undefined || target[k] === null) {
      if (target[k] === null && k in target && !isObj(v) && !Array.isArray(v)) continue;
      target[k] = structuredClone(v);
    } else if (isObj(v) && isObj(target[k]) && k !== 'heroes' && k !== 'inventory') {
      fillDefaults(target[k], v);
    }
  }
  return target;
}

/**
 * Converte um save lido (qualquer versão antiga) para a versão atual.
 * Retorna null se não for um save válido.
 */
export function migrateSave(raw, balance, now) {
  if (!isObj(raw) || typeof raw.saveVersion !== 'number') return null;
  let s = structuredClone(raw);
  if (s.saveVersion > SAVE_VERSION) return s; // save de uma versão mais nova: não mexe
  while (s.saveVersion < SAVE_VERSION) {
    const m = MIGRATIONS[s.saveVersion];
    if (!m) throw new Error(`Sem migração para a versão ${s.saveVersion}`);
    s = m(s);
  }
  return fillDefaults(s, createNewSave(balance, now, s.seed ?? 1));
}

// ------------------------------------------------------------ conta

export function xpToNext(level, balance) {
  return Math.round(balance.account.xpBase * level ** balance.account.xpExp);
}

/** Soma XP da conta e sobe de nível. Retorna quantos níveis subiu. */
export function addAccountXp(save, xp, balance) {
  const p = save.player;
  p.xp += xp;
  let ups = 0;
  while (p.level < balance.account.maxLevel && p.xp >= xpToNext(p.level, balance)) {
    p.xp -= xpToNext(p.level, balance);
    p.level += 1;
    ups += 1;
  }
  if (p.level >= balance.account.maxLevel) p.xp = 0;
  return ups;
}

// ------------------------------------------------------------ carteira e itens

export function addItems(save, items) {
  for (const [id, n] of Object.entries(items ?? {})) save.inventory[id] = (save.inventory[id] ?? 0) + n;
}

/** Aplica { gold, xp, gems, items } ao save. Retorna os níveis de conta ganhos. */
export function applyReward(save, reward, balance) {
  save.wallet.gold += reward.gold ?? 0;
  save.wallet.gems += reward.gems ?? 0;
  save.wallet.brainCoins += reward.brainCoins ?? 0;
  addItems(save, reward.items);
  return addAccountXp(save, reward.xp ?? 0, balance);
}

/** Registra o resultado de uma onda do Infinito no save. */
export function recordWave(save, { wave, nextWave, best, won }) {
  save.infinite.wave = nextWave;
  save.infinite.best = Math.max(save.infinite.best, best, won ? wave : 0);
  if (won) {
    save.infinite.wins += 1;
    save.stats.wavesWon += 1;
  }
}

// ------------------------------------------------------------ time

/** Monta as specs de batalha do time ativo (vagas vazias são ignoradas). */
export function activeTeamSpecs(save, roster) {
  const slots = save.teams[save.activeTeam]?.slots ?? [];
  const out = [];
  slots.forEach((id, slot) => {
    if (!id) return;
    const owned = save.heroes[id];
    const hero = roster.find((h) => h.id === id);
    if (!owned || !hero) return;
    const spec = { hero, level: owned.level, seals: owned.seals, variant: owned.variant ?? 'normal', skin: wornSkin(owned), slot };
    out.push(applyWeaponToSpec(spec, weaponOf(save, id)));
  });
  return out;
}

// ------------------------------------------------------------ idle

/**
 * Recompensa acumulada fora do jogo: ouro/min = 3 × melhor onda (limite de 8 h).
 * @returns {{minutes:number, gold:number, xp:number, capped:boolean} | null}
 */
export function computeIdleReward(lastSeen, now, best, balance) {
  const cfg = balance.idle;
  if (!lastSeen || now <= lastSeen || best < 1) return null;
  const rawMin = (now - lastSeen) / 60000;
  if (rawMin < cfg.minMinutes) return null;
  const capMin = cfg.capHours * 60;
  const minutes = Math.floor(Math.min(rawMin, capMin));
  return {
    minutes,
    gold: Math.floor(minutes * cfg.goldPerMinPerWave * best),
    xp: Math.floor(minutes * cfg.xpPerMinPerWave * best),
    capped: rawMin >= capMin,
  };
}

/** Ao abrir o jogo: calcula o idle desde a última visita e guarda como pendente (soma ao que já havia). */
export function accrueIdle(save, now, balance) {
  const r = computeIdleReward(save.idle.lastSeen, now, save.infinite.best, balance);
  save.idle.lastSeen = now;
  if (!r) return save.idle.pending;
  const prev = save.idle.pending;
  if (!prev) {
    save.idle.pending = r;
    return r;
  }
  // soma ao baú que ainda não foi aberto, sem passar do limite total
  const cfg = balance.idle;
  const best = save.infinite.best;
  const minutes = Math.min(cfg.capHours * 60, prev.minutes + r.minutes);
  const extra = minutes - prev.minutes;
  save.idle.pending = {
    minutes,
    gold: prev.gold + Math.floor(extra * cfg.goldPerMinPerWave * best),
    xp: prev.xp + Math.floor(extra * cfg.xpPerMinPerWave * best),
    capped: minutes >= cfg.capHours * 60,
  };
  return save.idle.pending;
}

/** Coleta o baú idle. Retorna a recompensa coletada (ou null). */
export function collectIdle(save, balance) {
  const p = save.idle.pending;
  if (!p) return null;
  save.idle.pending = null;
  applyReward(save, { gold: p.gold, xp: p.xp }, balance);
  save.stats.idleCollects = (save.stats.idleCollects ?? 0) + 1;
  return p;
}
