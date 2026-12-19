// Loja e Missões diárias. Puro: o "dia" vem de now + fuso (minutos, como Date#getTimezoneOffset).
import { funds, pay } from './wallet.js';
import { createRng, deriveSeed, pick } from './rng.js';
import { grantHero } from './gacha.js';
import { addItems } from './save.js';

const DAY = 86_400_000;

/** Número do dia local (muda à meia-noite do fuso do jogador). */
export function dayKey(now, tzOffsetMin = 0) {
  return Math.floor((now - tzOffsetMin * 60_000) / DAY);
}

/** Milissegundos até o próximo dia. */
export function msToNextDay(now, tzOffsetMin = 0) {
  const local = now - tzOffsetMin * 60_000;
  return DAY - (local % DAY);
}

// ------------------------------------------------------------ Loja

export function ensureShop(save, day) {
  if (!save.shop || save.shop.day !== day) save.shop = { day, bought: {}, freeClaimed: false };
  return save.shop;
}

/**
 * Herói em destaque do dia para a oferta de Selo: sorteado entre os seus que ainda não estão no +5.
 * Muda todo dia (semente = save.seed + dia). null se todos estiverem no máximo.
 */
export function featuredSealHero(save, roster, day, balance) {
  const max = balance.gacha.maxSeals;
  const ids = Object.keys(save.heroes)
    .filter((id) => save.heroes[id].seals < max && roster.some((h) => h.id === id))
    .sort();
  if (!ids.length) return null;
  const rng = createRng(deriveSeed(save.seed ?? 1, `shop-${day}`));
  const id = pick(rng, ids);
  return roster.find((h) => h.id === id);
}

export function shopOffers(save, roster, day, balance) {
  const shop = ensureShop(save, day);
  const hero = featuredSealHero(save, roster, day, balance);
  return balance.shop.offers
    .filter((o) => !o.seal || hero)
    .map((o) => {
      const bought = shop.bought[o.id] ?? 0;
      const left = o.limit - bought;
      const afford = funds(save, o.currency, balance) >= o.price;
      return { ...o, hero: o.seal ? hero : null, bought, left, afford, ok: left > 0 && afford };
    });
}

/** Compra uma oferta. @returns {{ok:boolean, reason?:string, got?:object}} */
export function buyOffer(save, offerId, roster, day, balance, now = 0) {
  const offer = shopOffers(save, roster, day, balance).find((o) => o.id === offerId);
  if (!offer) return { ok: false, reason: 'missing' };
  if (offer.left <= 0) return { ok: false, reason: 'soldOut' };
  if (!offer.afford) return { ok: false, reason: 'noMoney' };
  pay(save, offer.currency, offer.price, balance);
  save.shop.bought[offer.id] = offer.bought + 1;
  save.stats.shopBuys = (save.stats.shopBuys ?? 0) + 1;
  if (offer.seal) {
    const r = grantHero(save, offer.hero, balance.gacha, now);
    return { ok: true, got: { heroId: offer.hero.id, ...r } };
  }
  addItems(save, { [offer.item]: offer.qty });
  return { ok: true, got: { item: offer.item, qty: offer.qty } };
}

export function claimFreeGems(save, day, balance) {
  const shop = ensureShop(save, day);
  if (shop.freeClaimed) return 0;
  shop.freeClaimed = true;
  save.wallet.gems += balance.shop.freeGems;
  return balance.shop.freeGems;
}

// ------------------------------------------------------------ Missões

const statOf = (save, key) => save.stats?.[key] ?? 0;

/** Começa o dia: guarda os contadores atuais como base (o progresso conta a partir daqui). */
export function ensureMissions(save, day, balance) {
  if (!save.missions || save.missions.day !== day) {
    const base = {};
    for (const m of balance.missions.list) base[m.stat] = statOf(save, m.stat);
    save.missions = { day, base, claimed: {}, allClaimed: false };
  }
  return save.missions;
}

export function missionList(save, day, balance) {
  const ms = ensureMissions(save, day, balance);
  return balance.missions.list.map((m) => {
    const progress = Math.max(0, statOf(save, m.stat) - (ms.base[m.stat] ?? 0));
    const done = progress >= m.goal;
    return { ...m, progress: Math.min(progress, m.goal), done, claimed: !!ms.claimed[m.id], claimable: done && !ms.claimed[m.id] };
  });
}

export function claimMission(save, id, day, balance) {
  const m = missionList(save, day, balance).find((x) => x.id === id);
  if (!m?.claimable) return 0;
  save.missions.claimed[id] = true;
  save.wallet.gems += m.gems;
  return m.gems;
}

/** Baú de "todas completas". */
export function allMissionsState(save, day, balance) {
  const list = missionList(save, day, balance);
  const claimedAll = list.every((m) => m.claimed);
  return { ready: claimedAll && !save.missions.allClaimed, claimed: save.missions.allClaimed, count: list.filter((m) => m.claimed).length, total: list.length };
}

export function claimAllBonus(save, day, balance) {
  if (!allMissionsState(save, day, balance).ready) return null;
  const b = balance.missions.allDone;
  save.missions.allClaimed = true;
  save.wallet.gems += b.gems;
  addItems(save, b.items);
  return b;
}

/** Quantas coisas há para pegar (para a bolinha vermelha do menu). */
export function missionsBadge(save, day, balance) {
  const n = missionList(save, day, balance).filter((m) => m.claimable).length;
  return n + (allMissionsState(save, day, balance).ready ? 1 : 0);
}

export function shopBadge(save, day) {
  return save.shop?.day === day && save.shop.freeClaimed ? 0 : 1;
}
