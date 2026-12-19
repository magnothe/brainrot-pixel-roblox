// Skins: trocam só o desenho do herói e as faíscas em volta dele, nunca a força. Puro.
// Toda skin da lista precisa ter a arte em manifest.skins (skins.test.js confere).
import data from './data/skins.json';
import { funds, pay } from './wallet.js';

export const SKINS = data.list;

export const skinDef = (id) => SKINS.find((s) => s.id === id) ?? null;
export const heroSkins = (heroId) => SKINS.filter((s) => s.hero === heroId);

export function ownedSkins(save) {
  save.store ??= {};
  save.store.skins ??= {};
  return save.store.skins;
}

/** Entrega a skin e já veste. */
export function giveSkin(save, id) {
  const def = skinDef(id);
  if (!def) return;
  ownedSkins(save)[id] = true;
  if (save.heroes[def.hero]) save.heroes[def.hero].skin = id;
}

/** Precisa ter o herói, para ninguém pagar pelo que não pode usar. */
export function canBuySkin(save, id) {
  const def = skinDef(id);
  return !!def && !!save.heroes[def.hero] && !ownedSkins(save)[id];
}

/** Moeda do jogo em que ela também é vendida. */
export const skinPrice = (def) => (def.gems ? { coin: 'gems', price: def.gems } : { coin: 'gold', price: def.gold });

export function buySkin(save, id, balance) {
  if (!canBuySkin(save, id)) return { ok: false, reason: 'missing' };
  const { coin, price } = skinPrice(skinDef(id));
  const have = funds(save, coin, balance);
  if (have < price) return { ok: false, reason: 'noFunds', coin, missing: price - have };
  pay(save, coin, price, balance);
  giveSkin(save, id);
  return { ok: true };
}

/** id = null tira a skin. */
export function equipSkin(save, heroId, id) {
  const own = save.heroes[heroId];
  if (!own) return false;
  if (id == null) {
    delete own.skin;
    return true;
  }
  if (skinDef(id)?.hero !== heroId || !ownedSkins(save)[id]) return false;
  own.skin = id;
  return true;
}

/** Skin que o herói está usando (null = nenhuma). */
export const wornSkin = (own) => (own?.skin && skinDef(own.skin) ? own.skin : null);
