// Variantes de um herói (Normal, Dourado, Diamante, Arco-íris, Cósmico): mesma arte com outro
// acabamento e status multiplicados. Saem como sorteio extra em cada herói invocado. Puro.
import { next } from './rng.js';

export const VARIANT_IDS = ['normal', 'gold', 'diamond', 'rainbow', 'cosmic'];

export const variantIndex = (id) => Math.max(0, VARIANT_IDS.indexOf(id));

/** Configuração da variante (balance.variants), com "normal" como padrão. */
export function variantDef(id, balance) {
  return balance.variants.list.find((v) => v.id === id) ?? balance.variants.list[0];
}

export const variantMult = (id, balance) => variantDef(id, balance).mult;

/**
 * Sorteia a variante de um herói invocado. As chances (em %) são independentes da raridade.
 * @param {{s:number}} rng estado do rng.js
 */
export function rollVariant(rng, balance) {
  const r = next(rng) * 100;
  let acc = 0;
  // da mais rara para a mais comum, para a soma não depender da ordem do JSON
  for (const v of [...balance.variants.list].sort((a, b) => variantIndex(b.id) - variantIndex(a.id))) {
    if (v.id === 'normal') continue;
    acc += v.chance;
    if (r < acc) return v.id;
  }
  return 'normal';
}

/** Garante os campos de variante num herói possuído (saves antigos não têm). */
export function ensureVariants(owned) {
  owned.variants ??= { normal: true };
  owned.variant ??= 'normal';
  return owned;
}

/**
 * Registra uma variante ganha. Se for melhor que a equipada, passa a ser a equipada.
 * @returns {boolean} true se era uma variante nova para esse herói
 */
export function addVariant(owned, id) {
  ensureVariants(owned);
  const isNew = !owned.variants[id];
  owned.variants[id] = true;
  if (variantIndex(id) > variantIndex(owned.variant)) owned.variant = id;
  return isNew;
}

/** Troca a variante equipada (só entre as que o jogador tem). */
export function equipVariant(save, heroId, id) {
  const owned = save.heroes[heroId];
  if (!owned) return false;
  ensureVariants(owned);
  if (!owned.variants[id]) return false;
  owned.variant = id;
  return true;
}
