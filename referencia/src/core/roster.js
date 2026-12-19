// Regras puras sobre o roster (sem DOM). O roster.json é a fonte única da verdade
// e é injetado como parâmetro, para facilitar testes e o port para Luau.

export const RARITIES = ['Comum', 'Raro', 'Epico', 'Lendario', 'Mitico'];

export const CLASSES = ['Tank', 'Bruiser', 'Melee', 'Assassin', 'Ranged', 'Caster', 'Support'];

export const SPRITE_STATUS = Object.freeze({
  READY: 'pronto',
  PARTIAL: 'parcial',
  PENDING: 'pendente',
});

export function rarityIndex(rarity) {
  const i = RARITIES.indexOf(rarity);
  if (i < 0) throw new Error(`Raridade desconhecida: ${rarity}`);
  return i;
}

/** Comum 1★ … Mítico 5★ */
export function rarityStars(rarity) {
  return rarityIndex(rarity) + 1;
}

export function hasSprite(entry) {
  return entry.sprites === SPRITE_STATUS.READY || entry.sprites === SPRITE_STATUS.PARTIAL;
}

/**
 * Pode sair no gacha: tem sprite (pronto ou parcial) E existe no manifest.
 * @param {object} entry item do roster
 * @param {Set<string>|null} manifestIds ids presentes no manifest (null = não checar)
 */
export function isSummonable(entry, manifestIds = null) {
  if (!hasSprite(entry)) return false;
  return manifestIds ? manifestIds.has(entry.id) : true;
}

export function summonablePool(roster, manifestIds = null) {
  return roster.filter((e) => isSummonable(e, manifestIds));
}

export function countByRarity(roster) {
  const out = Object.fromEntries(RARITIES.map((r) => [r, 0]));
  for (const e of roster) out[e.rarity] = (out[e.rarity] ?? 0) + 1;
  return out;
}

export function findHero(roster, id) {
  return roster.find((e) => e.id === id) ?? null;
}

/** Lista problemas no roster/manifest (para a tela /debug). */
export function validateRoster(roster, manifest) {
  const issues = [];
  const ids = new Set();
  const nums = new Set();
  for (const e of roster) {
    if (ids.has(e.id)) issues.push(`id repetido: ${e.id}`);
    ids.add(e.id);
    if (nums.has(e.num)) issues.push(`número repetido: ${e.num}`);
    nums.add(e.num);
    if (!RARITIES.includes(e.rarity)) issues.push(`${e.id}: raridade inválida "${e.rarity}"`);
    if (!CLASSES.includes(e.class)) issues.push(`${e.id}: classe inválida "${e.class}"`);
    if (!Object.values(SPRITE_STATUS).includes(e.sprites))
      issues.push(`${e.id}: status de sprite inválido "${e.sprites}"`);
    if (manifest && hasSprite(e) && !manifest.characters?.[e.id])
      issues.push(`${e.id}: marcado como "${e.sprites}" mas não está no manifest (não vai sair no gacha)`);
  }
  const maxNum = Math.max(...roster.map((e) => e.num));
  for (let n = 1; n <= maxNum; n++) if (!nums.has(n)) issues.push(`número ${n} não existe no roster`);
  if (manifest) {
    for (const id of Object.keys(manifest.characters ?? {}))
      if (!ids.has(id)) issues.push(`manifest tem "${id}", que não está no roster`);
  }
  return issues;
}
