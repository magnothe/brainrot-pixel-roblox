// Conta nova: em vez de receber heróis prontos, o jogador gira N vezes de graça e o que sair é o time inicial. Puro.
import { summon } from './gacha.js';
import { formation } from './infinite.js';
import { findHero } from './roster.js';
import { TEAM_SLOTS } from './save.js';

/** Ainda falta girar (ou confirmar) o time inicial? */
export const needsStarter = (save) => save.starter?.done === false;

/** Giros que faltam. Quem fechou o jogo no meio continua de onde parou. */
export const starterLeft = (save, balance) => Math.max(0, balance.start.starterSpins - save.starter.results.length);

/**
 * Um giro grátis, com as mesmas chances da invocação normal. Nunca repete herói, para o time sair completo.
 * @returns {object|null} resultado da invocação (o mesmo formato de summon), ou null se acabaram os giros
 */
export function spinStarter(save, { roster, manifestIds, balance, now }) {
  if (!needsStarter(save) || !starterLeft(save, balance)) return null;
  const fresh = new Set([...manifestIds].filter((id) => !save.heroes[id]));
  save.freeSummons += 1; // estes giros são à parte das invocações grátis da conta
  const { results } = summon(save, { count: 1, free: true }, { roster, manifestIds: fresh, balance, now });
  save.starter.results.push(results[0]);
  return results[0];
}

/** Monta o time com o que saiu (corpo a corpo na frente, quem ataca de longe atrás) e libera o jogo. */
export function finishStarter(save, roster, balance) {
  if (!needsStarter(save) || starterLeft(save, balance)) return false;
  const heroes = save.starter.results.map((r) => findHero(roster, r.heroId)).filter(Boolean);
  const slots = Array(TEAM_SLOTS).fill(null);
  for (const { hero, slot } of formation(heroes, {})) slots[slot] = hero.id;
  save.teams[save.activeTeam].slots = slots;
  save.starter.done = true;
  if (save.story.tutorial === 'summon') save.story.tutorial = 'play'; // já invocou e já tem time
  return true;
}
