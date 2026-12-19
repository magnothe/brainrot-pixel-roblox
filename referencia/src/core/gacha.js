// Invocação (gacha). Puro: recebe o save e o contexto, devolve os resultados e altera o save.
// Aleatoriedade sempre pelo RNG com seed guardado no save (save.gacha.rng).
import { funds, pay } from './wallet.js';
import { RARITIES, rarityIndex, summonablePool } from './roster.js';
import { addVariant, rollVariant } from './variants.js';
import { createRng, deriveSeed, next } from './rng.js';

export const BANNERS = ['featured', 'standard'];
export const PULL_COUNTS = [1, 10, 50];
/** Invocações grátis abertas de uma vez, no máximo ("Abrir todas"). */
export const FREE_MAX = 50;

/** Quantas grátis o "Abrir todas" abre agora. */
export const freeBatch = (save) => Math.min(save.freeSummons ?? 0, FREE_MAX);

/** Estado do gacha dentro do save (cria se não existir). */
export function ensureGachaState(save) {
  save.gacha ??= {};
  const g = save.gacha;
  g.pityMythic ??= 0; // invocações desde o último Mítico
  g.pityLegendary ??= 0; // invocações desde o último Lendário ou melhor
  g.total ??= 0;
  g.rng ??= createRng(deriveSeed(save.seed ?? 1, 'gacha'));
  return g;
}

/**
 * Sorteia uma raridade pelas chances (%). Com minRarity, só raridades ≥ min (pesos mantidos).
 */
export function rollRarity(rng, rates, minRarity = null) {
  const min = minRarity ? rarityIndex(minRarity) : 0;
  const options = RARITIES.filter((r) => rarityIndex(r) >= min);
  const total = options.reduce((s, r) => s + rates[r], 0);
  let x = next(rng) * total;
  for (const r of options) {
    x -= rates[r];
    if (x < 0) return r;
  }
  return options[options.length - 1];
}

/**
 * Chances com Sorte: Lendário e Mítico × luck; o que eles ganham sai de Comum e Raro (Épico não muda).
 */
export function luckyRates(rates, luck = 1) {
  if (luck === 1) return rates;
  const Lendario = rates.Lendario * luck;
  const Mitico = rates.Mitico * luck;
  const low = rates.Comum + rates.Raro;
  const left = Math.max(0, 100 - rates.Epico - Lendario - Mitico);
  return { ...rates, Comum: (rates.Comum / low) * left, Raro: (rates.Raro / low) * left, Lendario, Mitico };
}

/** Ainda não tirou nenhum Mítico? (bônus de iniciante). Saves antigos: olha os heróis que já tem. */
export function isBeginner(save, roster) {
  const got = save.gacha?.gotMythic;
  if (got != null) return !got;
  return !Object.keys(save.heroes ?? {}).some((id) => roster.find((h) => h.id === id)?.rarity === 'Mitico');
}

/** Bônus de iniciante: Mítico × mult (o ganho sai de Comum e Raro) e a garantia de Mítico chega antes. */
export function beginnerCfg(cfg) {
  const b = cfg.firstMythic;
  const r = cfg.rates;
  const Mitico = r.Mitico * b.mult;
  const low = r.Comum + r.Raro;
  const left = Math.max(0, low - (Mitico - r.Mitico));
  return {
    ...cfg,
    rates: { ...r, Comum: (r.Comum / low) * left, Raro: (r.Raro / low) * left, Mitico },
    pityMythic: Math.min(cfg.pityMythic, b.pity),
  };
}

/**
 * Banner em destaque: 2 Lendários/Míticos que trocam a cada N dias.
 * @returns {{heroes: object[], startsAt:number, endsAt:number}}
 */
export function featuredBanner(pool, now, balance) {
  const cfg = balance.gacha;
  const period = cfg.featuredRotationDays * 86400000;
  const idx = Math.floor(now / period);
  const candidates = pool.filter((h) => rarityIndex(h.rarity) >= rarityIndex('Lendario'));
  const heroes = [];
  if (candidates.length) {
    const rng = createRng(deriveSeed(idx + 1, 'featured'));
    const bag = [...candidates];
    while (heroes.length < Math.min(cfg.featuredCount, bag.length + heroes.length) && bag.length) {
      heroes.push(bag.splice(Math.floor(next(rng) * bag.length), 1)[0]);
    }
  }
  return { heroes, startsAt: idx * period, endsAt: (idx + 1) * period };
}

function pickHero(rng, rarity, pool, banner, featured, cfg) {
  const ofRarity = pool.filter((h) => h.rarity === rarity);
  if (!ofRarity.length) return { hero: null, featured: false };
  if (banner === 'featured') {
    const feat = featured.filter((h) => h.rarity === rarity);
    if (feat.length && next(rng) < cfg.featuredShare) return { hero: feat[Math.floor(next(rng) * feat.length)], featured: true };
  }
  const hero = ofRarity[Math.floor(next(rng) * ofRarity.length)];
  return { hero, featured: featured.some((h) => h.id === hero.id) };
}

/** Raridade desta invocação, aplicando garantias (pity). Atualiza os contadores. */
function pityRarity(g, rng, cfg, minRarity, hasHeroes) {
  g.pityMythic += 1;
  g.pityLegendary += 1;
  let rarity;
  let pity = null;
  if (g.pityMythic >= cfg.pityMythic) {
    rarity = 'Mitico';
    pity = 'mythic';
  } else if (g.pityLegendary >= cfg.pityLegendary) {
    rarity = rollRarity(rng, cfg.rates, 'Lendario');
    // "Lendário ou melhor" garante um HERÓI: se a raridade ainda não tem herói, sobe
    let i = rarityIndex(rarity);
    while (!hasHeroes(RARITIES[i]) && i < RARITIES.length - 1) i += 1;
    if (hasHeroes(RARITIES[i])) rarity = RARITIES[i];
    pity = 'legendary';
  } else {
    rarity = rollRarity(rng, cfg.rates, minRarity);
    if (minRarity) pity = 'tenPull';
  }
  if (rarity === 'Mitico') {
    g.pityMythic = 0;
    g.gotMythic = true;
  }
  if (rarityIndex(rarity) >= rarityIndex('Lendario')) g.pityLegendary = 0;
  return { rarity, pity };
}

/**
 * Entrega um herói: novo, ou cópia (vira selo; com selos no máximo, vira moeda).
 * A variante (Dourado, Diamante…) fica registrada mesmo numa cópia, e a melhor passa a ser a equipada.
 */
export function grantHero(save, hero, cfg, now, variant = 'normal') {
  const owned = save.heroes[hero.id];
  if (!owned) {
    save.heroes[hero.id] = { level: 1, seals: 0, copies: 1, obtainedAt: now, variant, variants: { normal: true, [variant]: true } };
    return { isNew: true, seal: null, coins: 0, variant, newVariant: variant !== 'normal' };
  }
  const newVariant = variant !== 'normal' && addVariant(owned, variant);
  owned.copies = (owned.copies ?? 1) + 1;
  if (owned.seals < cfg.maxSeals) {
    owned.seals += 1;
    return { isNew: false, seal: owned.seals, coins: 0, variant, newVariant };
  }
  const coins = cfg.dupCoins[hero.rarity] ?? 0;
  save.wallet.brainCoins += coins;
  return { isNew: false, seal: null, coins, variant, newVariant };
}

function grantFallback(save, rarity, cfg) {
  const fb = cfg.fallback[rarity] ?? {};
  for (const [id, n] of Object.entries(fb.items ?? {})) save.inventory[id] = (save.inventory[id] ?? 0) + n;
  save.wallet.brainCoins += fb.brainCoins ?? 0;
  return { items: { ...(fb.items ?? {}) }, coins: fb.brainCoins ?? 0 };
}

/** Moedas aceitas na invocação: gemas, ou ouro (mais caro, em balance.gacha.goldCosts). */
export const PULL_CURRENCIES = ['gems', 'gold'];

/** Preço em gemas (ou em ouro). Com Sorte, o preço é multiplicado (balance.gacha.luck). */
export function pullCost(count, balance, luck = 1, currency = 'gems') {
  const opt = balance.gacha.luck.find((l) => l.mult === luck);
  const base = (currency === 'gold' ? balance.gacha.goldCosts : balance.gacha.costs)?.[String(count)];
  return opt && base ? Math.round(base * opt.cost) : Infinity;
}

/** Pode invocar? Retorna null se sim, ou o motivo. */
export function canSummon(save, count, { free = false, luck = 1, currency = 'gems' } = {}, balance) {
  // grátis: de 1 até FREE_MAX de uma vez ("Abrir todas"), sempre sem Sorte
  if (free) return Number.isInteger(count) && count >= 1 && count <= FREE_MAX && luck === 1 && save.freeSummons >= count ? null : 'noFree';
  if (!PULL_COUNTS.includes(count) || !balance.gacha.luck.some((l) => l.mult === luck)) return 'invalid';
  if (!PULL_CURRENCIES.includes(currency) || pullCost(count, balance, luck, currency) === Infinity) return 'invalid';
  if (funds(save, currency, balance) >= pullCost(count, balance, luck, currency)) return null;
  return currency === 'gold' ? 'noGold' : 'noGems';
}

/**
 * Faz uma invocação ×1/×10/×50. Altera o save (gemas, heróis, selos, moedas, itens, pity).
 * ×10 garante pelo menos 1 Épico (ou melhor); ×50 = 5 blocos de ×10, cada um com a garantia.
 * @returns {{ok:boolean, error?:string, cost:number, results:object[]}}
 */
export function summon(save, { banner = 'standard', count = 1, free = false, luck = 1, currency = 'gems' }, { roster, manifestIds, balance, now }) {
  const err = canSummon(save, count, { free, luck, currency }, balance);
  if (err) return { ok: false, error: err, cost: 0, results: [] };
  const cfg = { ...balance.gacha, rates: luckyRates(balance.gacha.rates, luck) };

  const g = ensureGachaState(save);
  const rng = g.rng;
  g.gotMythic ??= !isBeginner(save, roster);
  const bcfg = beginnerCfg(cfg);
  const pool = summonablePool(roster, manifestIds);
  const featured = banner === 'featured' ? featuredBanner(pool, now, balance).heroes : [];
  const rarityHas = new Set(pool.map((h) => h.rarity));
  const hasHeroes = (r) => rarityHas.has(r);
  const cost = free ? 0 : pullCost(count, balance, luck, currency);
  if (free) save.freeSummons -= count;
  else pay(save, currency, cost, balance);

  const results = [];
  const minIdx = rarityIndex(cfg.tenPullMinRarity);
  const size = free ? 1 : Math.min(count, 10);
  const blocks = free ? count : Math.max(1, count / 10);
  for (let block = 0; block < blocks; block++) {
    let hasMin = false;
    for (let i = 0; i < size; i++) {
      const last = size === 10 && i === size - 1;
      const { rarity, pity } = pityRarity(g, rng, g.gotMythic ? cfg : bcfg, last && !hasMin ? cfg.tenPullMinRarity : null, hasHeroes);
      if (rarityIndex(rarity) >= minIdx) hasMin = true;
      const { hero, featured: isFeatured } = pickHero(rng, rarity, pool, banner, featured, cfg);
      const r = { rarity, pity, heroId: hero?.id ?? null, featured: isFeatured };
      if (hero) Object.assign(r, grantHero(save, hero, cfg, now, rollVariant(rng, balance)));
      else r.fallback = grantFallback(save, rarity, cfg);
      results.push(r);
    }
  }
  g.total += count;
  save.stats.summons = (save.stats.summons ?? 0) + count;
  return { ok: true, cost, results };
}

/** Melhor raridade de uma lista de resultados (para a cor da caixa). */
export function bestRarity(results) {
  return results.reduce((best, r) => (rarityIndex(r.rarity) > rarityIndex(best) ? r.rarity : best), 'Comum');
}

/** A invocação automática para quando sai Lendário ou melhor (de herói) ou faltam gemas. */
export function shouldStopAuto(save, lastResults, balance, luck = 1, currency = 'gems') {
  const stopIdx = rarityIndex(balance.gacha.autoStopAt);
  if (lastResults.some((r) => r.heroId && rarityIndex(r.rarity) >= stopIdx)) return 'gotRare';
  if (funds(save, currency, balance) < pullCost(10, balance, luck, currency)) return currency === 'gold' ? 'noGold' : 'noGems';
  return null;
}

/** Tabela de chances para "Ver chances": por raridade e por herói. */
export function oddsTable(pool, balance, banner = 'standard', now = 0, luck = 1, beginner = false) {
  const cfg = balance.gacha;
  const lucky = luckyRates(cfg.rates, luck);
  const rates = beginner ? beginnerCfg({ ...cfg, rates: lucky }).rates : lucky;
  const featured = banner === 'featured' ? featuredBanner(pool, now, balance).heroes : [];
  return RARITIES.map((rarity) => {
    const rate = rates[rarity];
    const heroes = pool.filter((h) => h.rarity === rarity);
    const feat = featured.filter((h) => h.rarity === rarity);
    const per = heroes.map((h) => {
      let p;
      if (!feat.length) p = rate / heroes.length;
      else {
        const isF = feat.some((f) => f.id === h.id);
        p = rate * ((isF ? cfg.featuredShare / feat.length : 0) + (1 - cfg.featuredShare) / heroes.length);
      }
      return { id: h.id, name: h.name, rate: p, featured: feat.some((f) => f.id === h.id) };
    });
    return { rarity, rate, heroes: per, fallback: heroes.length ? null : cfg.fallback[rarity] };
  });
}
