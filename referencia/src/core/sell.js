// Vender herói por gemas. Puro.
// Cada herói só pode ser vendido UMA vez (save.sold[id]): se ele voltar numa invocação, fica com o jogador,
// mas não vende de novo. Assim invocar e vender nunca vira uma fábrica de gemas.
// O herói sai inteiro (nível, selos, variantes); a arma que ele usava volta para a Bolsa.
import { heroSkins, ownedSkins } from './skins.js';
import { STORE, ensureStore } from './store.js';

/** Gemas que o herói vale: preço da raridade × a melhor variante que o jogador tem dele (owned = save.heroes[id]). */
export const sellPrice = (hero, balance, owned) =>
  (balance.sell.gems[hero.rarity] ?? 0) * (balance.sell.variantMult?.[owned?.variant ?? 'normal'] ?? 1);

export const wasSold = (save, id) => !!save.sold?.[id];

/** Está em algum dos times salvos? */
export const inAnyTeam = (save, id) => save.teams.some((tm) => tm.slots.includes(id));

/** Herói que veio de um pacote pago em Robux. */
const boughtWithRobux = (save, id) => {
  const { bought } = ensureStore(save);
  return STORE.robux.some((p) => p.hero?.id === id && bought[p.id]);
};

/**
 * Pode vender? null = pode; senão o motivo:
 * notOwned, soldBefore, inTeam, minHeroes, skin (tem skin comprada), paid (comprado com Robux).
 */
export function sellBlock(save, id, balance) {
  if (!save.heroes[id]) return 'notOwned';
  if (wasSold(save, id)) return 'soldBefore';
  if (inAnyTeam(save, id)) return 'inTeam';
  if (Object.keys(save.heroes).length <= balance.sell.minKeep) return 'minHeroes';
  if (heroSkins(id).some((s) => ownedSkins(save)[s.id])) return 'skin';
  if (boughtWithRobux(save, id)) return 'paid';
  return null;
}

/** @returns {{ok:boolean, reason?:string, gems:number}} */
export function sellHero(save, hero, balance) {
  const reason = sellBlock(save, hero.id, balance);
  if (reason) return { ok: false, reason, gems: 0 };
  const gems = sellPrice(hero, balance, save.heroes[hero.id]);
  delete save.heroes[hero.id];
  save.sold ??= {};
  save.sold[hero.id] = true;
  save.wallet.gems += gems;
  return { ok: true, gems };
}
