// Opções visuais do jogador: o que aparece na tela durante a batalha. Puro (sem DOM).
// Nada aqui muda a luta nem as recompensas, só o que é desenhado.

/** Ordem em que aparecem nas Configurações. */
export const VISUAL_KEYS = ['numbers', 'effects', 'shake', 'motion', 'notices', 'smooth'];

const make = (...on) => Object.fromEntries(VISUAL_KEYS.map((k) => [k, on.includes(k)]));

export const VISUAL_PRESETS = {
  full: make(...VISUAL_KEYS),
  light: make('numbers', 'shake', 'notices', 'smooth'),
  minimal: make(),
};

/** Opções em vigor. Saves antigos só tinham quality 'high' | 'low'. */
export function visualOf(settings) {
  const base = VISUAL_PRESETS[settings?.quality === 'low' ? 'light' : 'full'];
  return Object.fromEntries(VISUAL_KEYS.map((k) => [k, settings?.visual?.[k] ?? base[k]]));
}

/** Nome do modo pronto igual às opções atuais, ou null se o jogador personalizou. */
export function presetOf(visual) {
  return Object.keys(VISUAL_PRESETS).find((id) => VISUAL_KEYS.every((k) => VISUAL_PRESETS[id][k] === visual[k])) ?? null;
}
