// Heróis: evolução (nível com pergaminhos + ouro), time (vagas), poder e listagem. Puro.
import { applyWeapon, weaponOf } from './weapons.js';
import { wornSkin } from './skins.js';
import { funds, isInfinite, pay } from './wallet.js';
import { CLASSES, RARITIES, rarityIndex } from './roster.js';
import { heroStats, levelUpGoldCost, power } from './stats.js';
import { TEAM_SLOTS } from './save.js';
import { formation } from './infinite.js';

export const SCROLL_IDS = ['scroll_s', 'scroll_m', 'scroll_l'];
export const SLOT_KEYS = ['frontLeft', 'frontRight', 'backLeft', 'backRight'];

/** XP de herói para ir do nível L ao L+1. */
export function heroXpToNext(level, balance) {
  return Math.round(balance.level.xpBase * level ** balance.level.xpExp);
}

export function maxLevel(owned, balance) {
  return owned?.awakened ? balance.awaken.newMax : balance.level.max;
}

/** Quantos pergaminhos deste tipo o jogador pode usar (Infinity se forem infinitos). */
export function scrollCount(inventory, id, balance) {
  return isInfinite('scrolls', balance) ? Infinity : inventory[id] ?? 0;
}

/** Total de XP disponível nos pergaminhos do inventário. */
export function scrollXpAvailable(inventory, balance) {
  return SCROLL_IDS.reduce((sum, id) => sum + scrollCount(inventory, id, balance) * balance.level.scrolls[id], 0);
}

/**
 * Escolhe pergaminhos para cobrir `need` de XP com o menor desperdício:
 * usa os grandes enquanto cabem e fecha com o menor que cobre o resto.
 * @returns {{use: Record<string, number>, xp: number} | null} null se não houver pergaminhos suficientes
 */
export function planScrolls(inventory, need, balance) {
  if (need <= 0) return { use: {}, xp: 0 };
  const values = balance.level.scrolls;
  const left = Object.fromEntries(SCROLL_IDS.map((id) => [id, scrollCount(inventory, id, balance)]));
  const use = {};
  let xp = 0;
  const byValueDesc = [...SCROLL_IDS].sort((a, b) => values[b] - values[a]);
  // 1) grandes que não passam do necessário
  for (const id of byValueDesc) {
    while (left[id] > 0 && xp + values[id] <= need) {
      left[id] -= 1;
      use[id] = (use[id] ?? 0) + 1;
      xp += values[id];
    }
  }
  // 2) fecha com o menor pergaminho que cobre o que falta
  while (xp < need) {
    const rest = need - xp;
    const cover = [...SCROLL_IDS].sort((a, b) => values[a] - values[b]).find((id) => left[id] > 0 && values[id] >= rest);
    const any = cover ?? byValueDesc.find((id) => left[id] > 0);
    if (!any) return null;
    left[any] -= 1;
    use[any] = (use[any] ?? 0) + 1;
    xp += values[any];
  }
  return { use, xp };
}

/**
 * O que falta para subir 1 nível.
 * @returns {{ok:boolean, reason?:string, gold:number, xpNeed:number, plan:object|null}}
 */
export function levelUpQuote(save, id, balance) {
  const owned = save.heroes[id];
  if (!owned) return { ok: false, reason: 'notOwned', gold: 0, xpNeed: 0, plan: null };
  if (owned.level >= maxLevel(owned, balance)) return { ok: false, reason: 'maxLevel', gold: 0, xpNeed: 0, plan: null };
  const gold = levelUpGoldCost(owned.level, balance);
  const xpNeed = Math.max(0, heroXpToNext(owned.level, balance) - (owned.xp ?? 0));
  const plan = planScrolls(save.inventory, xpNeed, balance);
  if (!plan) return { ok: false, reason: 'noScrolls', gold, xpNeed, plan: null };
  if (funds(save, 'gold', balance) < gold) return { ok: false, reason: 'noGold', gold, xpNeed, plan };
  return { ok: true, gold, xpNeed, plan };
}

/**
 * Sobe até `times` níveis (para quando faltar ouro/pergaminho ou no máximo).
 * @returns {{levels:number, gold:number, used:Record<string,number>, reason?:string}}
 */
export function levelUp(save, id, balance, times = 1) {
  const owned = save.heroes[id];
  const out = { levels: 0, gold: 0, used: {} };
  for (let i = 0; i < times; i++) {
    const q = levelUpQuote(save, id, balance);
    if (!q.ok) {
      out.reason = q.reason;
      break;
    }
    pay(save, 'gold', q.gold, balance);
    out.gold += q.gold;
    for (const [sid, n] of Object.entries(q.plan.use)) {
      if (!isInfinite('scrolls', balance)) save.inventory[sid] -= n;
      out.used[sid] = (out.used[sid] ?? 0) + n;
    }
    // sobra de XP fica guardada para o próximo nível
    owned.xp = (owned.xp ?? 0) + q.plan.xp - heroXpToNext(owned.level, balance);
    owned.level += 1;
    out.levels += 1;
  }
  if (owned && owned.level >= maxLevel(owned, balance)) owned.xp = 0;
  if (out.levels) save.stats.levelUps = (save.stats.levelUps ?? 0) + out.levels;
  return out;
}

// ------------------------------------------------------------ status e poder

export function heroInfo(save, hero, balance) {
  const owned = save.heroes[hero.id] ?? null;
  const level = owned?.level ?? 1;
  const seals = owned?.seals ?? 0;
  const variant = owned?.variant ?? 'normal';
  const weapon = weaponOf(save, hero.id);
  const stats = applyWeapon(heroStats(hero, level, seals, balance, variant), weapon);
  return { hero, owned, level, seals, variant, weapon, skin: wornSkin(owned), stats, power: power(stats, balance) };
}

export function teamPowerOf(save, roster, teamIdx, balance) {
  const slots = save.teams[teamIdx]?.slots ?? [];
  let total = 0;
  for (const id of slots) {
    const hero = id && roster.find((h) => h.id === id);
    if (hero && save.heroes[id]) total += heroInfo(save, hero, balance).power;
  }
  return total;
}

// ------------------------------------------------------------ time

export function teamCount(save, teamIdx) {
  return save.teams[teamIdx].slots.filter(Boolean).length;
}

/**
 * Coloca um herói numa vaga. Se ele já estiver em outra vaga do mesmo time, troca de lugar
 * com quem estiver no destino.
 */
export function assignSlot(save, teamIdx, slot, heroId) {
  if (slot < 0 || slot >= TEAM_SLOTS || !save.heroes[heroId]) return false;
  const slots = save.teams[teamIdx].slots;
  const from = slots.indexOf(heroId);
  const occupant = slots[slot];
  if (from === slot) return true;
  slots[slot] = heroId;
  if (from >= 0) slots[from] = occupant ?? null;
  return true;
}

/** Remove da vaga. Um time ativo nunca fica vazio. */
export function clearSlot(save, teamIdx, slot) {
  const slots = save.teams[teamIdx].slots;
  if (!slots[slot]) return false;
  if (teamIdx === save.activeTeam && teamCount(save, teamIdx) <= 1) return false;
  slots[slot] = null;
  return true;
}

/** Primeira vaga livre (frente primeiro), ou -1. */
export function firstFreeSlot(save, teamIdx) {
  return save.teams[teamIdx].slots.findIndex((x) => !x);
}

/**
 * Melhor time: os 4 heróis de mais poder, com quem luta de perto na frente e quem ataca de longe atrás.
 * @returns {boolean} true se o time mudou
 */
export function bestTeam(save, roster, teamIdx, balance) {
  const best = listOwned(save, roster, balance, { sort: 'power' }).slice(0, TEAM_SLOTS).map((x) => x.hero);
  const team = save.teams[teamIdx];
  if (!best.length || !team) return false;
  const slots = Array(TEAM_SLOTS).fill(null);
  for (const { hero, slot } of formation(best, {})) slots[slot] = hero.id;
  if (slots.every((id, i) => id === (team.slots[i] || null))) return false;
  team.slots = slots;
  return true;
}

export function setActiveTeam(save, teamIdx) {
  if (teamCount(save, teamIdx) === 0) return false;
  save.activeTeam = teamIdx;
  return true;
}

// ------------------------------------------------------------ listagem

export const SORTS = ['power', 'level', 'rarity', 'name'];

/**
 * Filtra e ordena heróis do jogador.
 * @param {{search?:string, cls?:string|null, rarity?:string|null, sort?:string}} f
 */
export function listOwned(save, roster, balance, f = {}) {
  const q = (f.search ?? '').trim().toLowerCase();
  const list = roster
    .filter((h) => save.heroes[h.id])
    .filter((h) => !q || h.name.toLowerCase().includes(q))
    .filter((h) => !f.cls || h.class === f.cls)
    .filter((h) => !f.rarity || h.rarity === f.rarity)
    .map((h) => heroInfo(save, h, balance));
  const by = {
    power: (a, b) => b.power - a.power,
    level: (a, b) => b.level - a.level || b.power - a.power,
    rarity: (a, b) => rarityIndex(b.hero.rarity) - rarityIndex(a.hero.rarity) || b.power - a.power,
    name: (a, b) => a.hero.name.localeCompare(b.hero.name, 'pt-BR'),
  }[f.sort ?? 'power'];
  return list.sort(by);
}

export { CLASSES, RARITIES };
