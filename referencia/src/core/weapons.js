// Armas: cada uma tem raridade fixa e uma nota de 1 a 10, sorteada quando cai. Uma arma por herói. Puro.
// rnd é sempre uma função que devolve um número de 0 a 1.
import data from './data/weapons.json';
import { RARITIES, rarityIndex } from './roster.js';

export const WEAPONS = data;
export const GRADES = 10;
export const WEAPON_STATS = ['atk', 'hp', 'def', 'spd', 'crit'];
const VIP_EXTRA = 40; // vagas a mais com o Passe Brainrot

export const weaponDef = (kind) => data.list.find((d) => d.id === kind) ?? null;

export function ensureWeapons(save) {
  save.weapons ??= {};
  save.weapons.next ??= 1;
  save.weapons.bag ??= [];
  return save.weapons;
}

export const weaponLimit = (save) => data.max + (save.store?.passes?.vip ? VIP_EXTRA : 0);

export const findWeapon = (save, id) => (id && save.weapons?.bag?.find((w) => w.id === id)) || null;

/** Parte do bônus máximo que a nota dá: 46% na nota 1, 100% na nota 10. */
export const gradeMult = (grade) => data.gradeMin + ((1 - data.gradeMin) * grade) / GRADES;

/** Bônus desta arma: { atk: 0.16, ... } */
export function weaponBonus(w) {
  const k = gradeMult(w.grade);
  return Object.fromEntries(Object.entries(weaponDef(w.kind).bonus).map(([stat, v]) => [stat, Math.floor(v * k * 1000 + 0.5) / 1000]));
}

/** Quanto a arma vale ao comparar com outra. */
export function weaponScore(w) {
  return Object.entries(weaponBonus(w)).reduce((sum, [stat, v]) => sum + (stat === 'crit' ? v * 0.5 : v), 0);
}

export const weaponPrice = (w) => Math.round(data.sell[weaponDef(w.kind).rarity] * (0.5 + w.grade / 10));

// ------------------------------------------------------------ em uso

/** Herói que está com a arma (null = ninguém). */
export const weaponHolder = (save, id) => Object.keys(save.heroes).find((h) => save.heroes[h].weapon === id) ?? null;

/** Arma do herói (null = nenhuma). */
export const weaponOf = (save, heroId) => findWeapon(save, save.heroes[heroId]?.weapon);

/** id = null tira. Se a arma estava com outro herói, passa para este. */
export function equipWeapon(save, heroId, id) {
  const own = save.heroes[heroId];
  if (!own) return false;
  if (id == null) {
    delete own.weapon;
    return true;
  }
  if (!findWeapon(save, id)) return false;
  const other = weaponHolder(save, id);
  if (other) delete save.heroes[other].weapon;
  own.weapon = id;
  return true;
}

/** Status do herói com a arma. */
export function applyWeapon(stats, w) {
  if (!w) return stats;
  const b = weaponBonus(w);
  const times = (k) => Math.round(stats[k] * (1 + (b[k] ?? 0)));
  return { ...stats, hp: times('hp'), atk: times('atk'), def: times('def'), spd: stats.spd * (1 + (b.spd ?? 0)), crit: stats.crit + (b.crit ?? 0) };
}

/** Ficha de batalha com o bônus da arma. */
export function applyWeaponToSpec(spec, w) {
  if (!w) return spec;
  const b = weaponBonus(w);
  return {
    ...spec,
    hpMult: (spec.hpMult ?? 1) * (1 + (b.hp ?? 0)),
    atkMult: (spec.atkMult ?? 1) * (1 + (b.atk ?? 0)),
    defMult: (spec.defMult ?? 1) * (1 + (b.def ?? 0)),
    spdMult: 1 + (b.spd ?? 0),
    critAdd: b.crit ?? 0,
  };
}

// ------------------------------------------------------------ sorteio

/** source: "normal" (ondas e fases) ou "event" (chefe da hora, só no Roblox). */
export function rollWeapon(rnd, source = 'normal') {
  const rates = data.rates[source];
  let at = rnd() * RARITIES.reduce((sum, r) => sum + rates[r], 0);
  let rarity = RARITIES[0];
  for (const r of RARITIES) {
    if (rates[r] <= 0) continue;
    rarity = r;
    at -= rates[r];
    if (at < 0) break;
  }
  const pool = data.list.filter((d) => d.rarity === rarity && !d.boss);
  const kind = pool[Math.min(pool.length - 1, Math.floor(rnd() * pool.length))].id;
  return { kind, grade: rollGrade(rnd, source) };
}

/** Nota baixa é comum, 10 é rara (uns 6%). O chefe da hora sorteia três vezes e fica com a maior. */
export function rollGrade(rnd, source = 'normal') {
  const one = () => Math.min(GRADES, 1 + Math.floor(rnd() ** 1.8 * GRADES));
  return source === 'event' ? Math.max(one(), one(), one()) : one();
}

/**
 * Guarda a arma. Com a bolsa cheia, a mais fraca que ninguém usa (talvez a nova) vira ouro.
 * @returns {{kind:string, grade:number, id?:string, gold?:number}} sem id = a nova é que foi vendida
 */
export function addWeapon(save, rolled) {
  const store = ensureWeapons(save);
  const w = { id: `w${store.next}`, kind: rolled.kind, grade: rolled.grade };
  store.next += 1;
  store.bag.push(w);
  const out = { ...w };
  if (store.bag.length > weaponLimit(save)) {
    const worst = store.bag.filter((x) => !weaponHolder(save, x.id)).reduce((a, b) => (weaponScore(b) < weaponScore(a) ? b : a));
    store.bag.splice(store.bag.indexOf(worst), 1);
    out.gold = weaponPrice(worst);
    save.wallet.gold += out.gold;
    if (worst === w) delete out.id;
  }
  return out;
}

/** Arma de uma vitória, se a sorte ajudar. from: wave | bossWave | stage | stageBoss */
export function tryDropWeapon(save, rnd, from) {
  return rnd() < data.drop[from] ? addWeapon(save, rollWeapon(rnd)) : null;
}

// ------------------------------------------------------------ venda

/** Vende uma arma que ninguém está usando. Devolve o ouro (0 = não vendeu). */
export function sellWeapon(save, id) {
  const w = findWeapon(save, id);
  if (!w || weaponHolder(save, id)) return 0;
  save.weapons.bag.splice(save.weapons.bag.indexOf(w), 1);
  const gold = weaponPrice(w);
  save.wallet.gold += gold;
  return gold;
}

/** Vende de uma vez as Comuns e Raras que ninguém está usando. */
export function sellWeakWeapons(save) {
  const store = ensureWeapons(save);
  const weak = store.bag.filter((w) => rarityIndex(weaponDef(w.kind).rarity) <= 1 && !weaponHolder(save, w.id));
  const gold = weak.reduce((sum, w) => sum + weaponPrice(w), 0);
  store.bag = store.bag.filter((w) => !weak.includes(w));
  save.wallet.gold += gold;
  return { n: weak.length, gold };
}

/** Da melhor para a pior. */
export const sortedWeapons = (save) => [...ensureWeapons(save).bag].sort((a, b) => weaponScore(b) - weaponScore(a));
