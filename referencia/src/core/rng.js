// RNG determinístico (mulberry32). O estado é um objeto simples { s }, serializável,
// para salvar/restaurar e para portar para Luau sem dependências.

export function createRng(seed = 1) {
  return { s: seed >>> 0 || 1 };
}

/** Float em [0, 1). Avança o estado. */
export function next(rng) {
  rng.s = (rng.s + 0x6d2b79f5) >>> 0;
  let t = rng.s;
  t = Math.imul(t ^ (t >>> 15), t | 1);
  t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
}

export function range(rng, min, max) {
  return min + (max - min) * next(rng);
}

export function int(rng, min, maxInclusive) {
  return min + Math.floor(next(rng) * (maxInclusive - min + 1));
}

export function chance(rng, p) {
  return next(rng) < p;
}

export function pick(rng, list) {
  return list[Math.floor(next(rng) * list.length)];
}

/** Semente derivada (para sub-sistemas independentes). */
export function deriveSeed(seed, salt) {
  let h = (seed ^ 0x9e3779b9) >>> 0;
  for (const ch of String(salt)) h = Math.imul(h ^ ch.charCodeAt(0), 0x01000193) >>> 0;
  return h || 1;
}
