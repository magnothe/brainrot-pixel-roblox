// Utilidades só para testes (Node).
import { readFileSync } from 'node:fs';

export const balance = JSON.parse(readFileSync(new URL('./data/balance.json', import.meta.url)));
// a maioria dos testes parte de um jogador que já tem time; a conta nova de verdade é testada em starter.test.js
export const newPlayerBalance = structuredClone(balance);
Object.assign(balance.start, { heroes: ['tungtung', 'tralalero', 'bombardiro'], team: ['tralalero', 'tungtung', 'bombardiro'] });
export const roster = JSON.parse(readFileSync(new URL('../../public/assets/roster.json', import.meta.url)));
export const manifest = JSON.parse(readFileSync(new URL('../../public/assets/manifest.json', import.meta.url)));

export const hero = (id) => roster.find((h) => h.id === id);
export const fake = (cls, rarity = 'Comum', id = cls.toLowerCase()) => ({ id, name: id, class: cls, rarity });

export function starterTeam(level = 1) {
  return [
    { hero: hero('tralalero'), level, slot: 0 },
    { hero: hero('tungtung'), level, slot: 1 },
    { hero: hero('bombardiro'), level, slot: 2 },
  ];
}
