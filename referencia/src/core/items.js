// Catálogo de itens e inventário (Bolsa). Puro.
import { isInfinite } from './wallet.js';
import itemsData from './data/items.json';

export const ITEMS = itemsData.items;
export const ITEM_TABS = ['all', 'consumable', 'material'];

export function itemDef(id) {
  return ITEMS.find((i) => i.id === id) ?? null;
}

/**
 * Itens para a grade da Bolsa: todo o catálogo (os que você não tem aparecem com 0) e
 * qualquer item desconhecido que esteja no inventário.
 */
export function bagList(save, tab = 'all', balance = {}) {
  const inv = save.inventory ?? {};
  const endless = (id) => id.startsWith('scroll_') && isInfinite('scrolls', balance);
  const known = ITEMS.map((def) => ({ def, qty: endless(def.id) ? Infinity : inv[def.id] ?? 0 }));
  const extra = Object.keys(inv)
    .filter((id) => !itemDef(id) && inv[id] > 0)
    .map((id) => ({ def: { id, type: 'material', rarity: 'Comum', icon: 'chest', palette: {}, use: null, sources: [] }, qty: inv[id] }));
  return [...known, ...extra].filter(({ def }) => tab === 'all' || def.type === tab);
}

/** Usa um consumível "comível" (Fatia de Pizza: cosmético na v1). */
export function eatItem(save, id) {
  const def = itemDef(id);
  if (!def || def.use !== 'eat' || !(save.inventory[id] > 0)) return false;
  save.inventory[id] -= 1;
  save.stats.slicesEaten = (save.stats.slicesEaten ?? 0) + 1;
  return true;
}
