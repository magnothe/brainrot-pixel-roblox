// Fórmulas de status, poder e dano. Puro.
import { chance, range } from './rng.js';

/**
 * Status final de um herói.
 * @param {{class:string, rarity:string}} hero entrada do roster
 * @param {number} level 1..60
 * @param {number} seals 0..5
 * @param {string} [variant] normal | gold | diamond | rainbow | cosmic
 */
export function heroStats(hero, level, seals, balance, variant = 'normal') {
  const base = balance.classes[hero.class];
  if (!base) throw new Error(`Classe sem status: ${hero.class}`);
  const r = balance.rarityMult[hero.rarity] ?? 1;
  const lv = 1 + balance.level.growthPerLevel * (Math.max(1, level) - 1);
  const sl = 1 + balance.seals.growthPerSeal * Math.max(0, Math.min(balance.seals.max, seals));
  const vm = balance.variants?.list.find((v) => v.id === variant)?.mult ?? 1;
  return {
    hp: Math.round(base.hp * r * lv * sl * vm),
    atk: Math.round(base.atk * r * lv * sl * vm),
    def: Math.round(base.def * r * lv * vm),
    spd: base.spd,
    crit: base.crit,
    range: base.range,
  };
}

export function power(stats, balance) {
  const p = balance.power;
  return Math.round(stats.hp / p.hpDiv + stats.atk * p.atkMult + stats.def * p.defMult + stats.spd * p.spdMult);
}

export function teamPower(statsList, balance) {
  return statsList.reduce((sum, s) => sum + power(s, balance), 0);
}

export function levelUpGoldCost(level, balance) {
  return Math.round(balance.level.goldCostBase * level ** balance.level.goldCostExp);
}

/**
 * Dano = ATK × (100 / (100 + DEF)) × variação (0.9–1.1) × mult; crítico ×1.5.
 * @returns {{amount:number, crit:boolean}}
 */
export function rollDamage(rng, atk, def, critChance, mult, balance) {
  const c = balance.combat;
  const variation = range(rng, c.variationMin, c.variationMax);
  const crit = chance(rng, critChance);
  const raw = atk * (c.defConstant / (c.defConstant + Math.max(0, def))) * variation * mult * (crit ? c.critMult : 1);
  return { amount: Math.max(1, Math.round(raw)), crit };
}
