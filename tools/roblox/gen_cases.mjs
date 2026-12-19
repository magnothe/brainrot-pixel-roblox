// Roda as regras de referência (referencia/src/core, em JS) e grava os resultados em roblox/tests/cases.luau.
// roblox/tests/parity.luau refaz tudo em Luau e compara.   node tools/roblox/gen_cases.mjs
import { build } from 'esbuild';
import { mkdtempSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { lua } from './gen_data.mjs';

const root = fileURLToPath(new URL('../../', import.meta.url));
const names = ['rng', 'stats', 'infinite', 'save', 'heroes', 'gacha', 'daily', 'store', 'story'];
const out = join(mkdtempSync(join(tmpdir(), 'bp-')), 'core.mjs');
await build({
  stdin: {
    contents: `${names.map((n) => `export * as ${n} from './src/core/${n}.js';`).join('\n')}
export { default as balance } from './src/core/data/balance.json';
export { default as storyData } from './src/core/data/story.json';
export { default as rosterFile } from './public/assets/roster.json';
export { default as manifest } from './public/assets/manifest.json';`,
    resolveDir: join(root, 'referencia'),
  },
  bundle: true,
  format: 'esm',
  outfile: out,
  logLevel: 'error',
});
const C = await import(pathToFileURL(out));
const { rng, stats, infinite, save, heroes, gacha, daily, store, story, storyData } = C;
// os casos partem de um jogador que já tem time (a conta nova começa sem nenhum)
const TRIO = { heroes: ['tungtung', 'tralalero', 'bombardiro'], team: ['tralalero', 'tungtung', 'bombardiro', null], freeSummons: 3 };
const balance = { ...C.balance, infiniteWallet: [], start: { ...C.balance.start, ...TRIO } };
const roster = Array.isArray(C.rosterFile) ? C.rosterFile : (C.rosterFile.roster ?? C.rosterFile.characters);
const manifestIds = new Set(Object.keys(C.manifest.characters));
const NOW = 1.8e12;
const cases = {};

// sorteio
const r = rng.createRng(12345);
cases.rng = { values: Array.from({ length: 50 }, () => rng.next(r)), seeds: ['gacha', 'wave-7', 'shop-20000'].map((s) => rng.deriveSeed(987654321, s)) };

// status
cases.stats = roster.flatMap((h) => [[1, 0, 'normal'], [37, 3, 'cosmic']].map(([lv, seals, v]) => ({ id: h.id, lv, seals, variant: v, s: stats.heroStats(h, lv, seals, balance, v) })));

// modo infinito: 40 ondas, com tudo o que acontece na luta
const pool = roster.filter((h) => manifestIds.has(h.id));
const run = infinite.createInfiniteRun({
  team: ['tralalero', 'tungtung', 'bombardiro', 'lirili05'].map((id, slot) => ({ hero: roster.find((h) => h.id === id), level: 12, seals: 1, slot })),
  pool, seed: 777, balance,
});
const log = [];
for (let i = 0; i < 60 * 1500 && log.length < 40; i++) {
  infinite.stepRun(run, balance.timing.step);
  for (const e of infinite.drainRunEvents(run))
    if (e.type === 'waveWin' || e.type === 'waveLose')
      log.push({ type: e.type, wave: e.wave, time: run.battle.time, hp: run.battle.units.map((u) => u.hp), reward: e.reward ?? false, enemies: run.battle.units.filter((u) => u.side === 'enemy').map((u) => u.heroId) });
}
cases.infinite = log;

// conta nova: invocações, evolução, loja, missões e descanso
const s = save.createNewSave(balance, NOW, 4242);
Object.assign(s.wallet, { gold: 1e7, gems: 1e6, brainCoins: 1e5 });
const ctx = { roster, manifestIds, balance, now: NOW };
const pulls = [];
for (const [banner, count, luck] of [['standard', 50, 1], ['featured', 50, 1], ['featured', 10, 5], ['standard', 1, 1], ['standard', 50, 10]])
  for (const x of gacha.summon(s, { banner, count, luck }, ctx).results) pulls.push({ rarity: x.rarity, hero: x.heroId ?? false, variant: x.variant ?? false, pity: x.pity ?? false, coins: x.coins ?? 0 });
cases.pulls = pulls;
cases.featured = gacha.featuredBanner(pool, NOW, balance).heroes.map((h) => h.id);
const day = daily.dayKey(NOW, 180);
cases.seal = daily.featuredSealHero(s, roster, day, balance)?.id ?? false;
s.inventory.scroll_s = 60;
s.inventory.scroll_m = 40;
s.inventory.scroll_l = 30;
const up = heroes.levelUp(s, 'tungtung', balance, 25);
store.grantRobux(s, store.STORE.robux.find((p) => p.pass === 'speed3').id, 'r1', NOW);
store.grantRobux(s, store.STORE.robux.find((p) => p.hero).id, 'r2', NOW);
save.applyReward(s, store.boostReward(s, { gold: 100, xp: 5000, gems: 3, items: { scroll_s: 2 } }, NOW), balance);
s.infinite.best = 33;
save.accrueIdle(s, NOW + 5 * 3600e3, balance);
cases.account = {
  up: { levels: up.levels, gold: up.gold, used: up.used },
  wallet: s.wallet, player: s.player, inventory: s.inventory, idle: s.idle.pending,
  power: heroes.teamPowerOf(s, roster, 0, balance), order: heroes.listOwned(s, roster, balance).map((h) => h.hero.id),
};

// história: fases do primeiro e do terceiro ciclo
cases.story = [[1, 1], [2, 5], [3, 10], [12, 7]].map(([c, st]) => {
  const chapter = story.chapterById(storyData, c);
  const sr = story.createStoryRun({ team: run.team.map((t) => ({ ...t, level: 30 })), chapter, stage: st, roster, manifestIds, seed: 99 + c, balance });
  for (let i = 0; i < 60 * 600 && sr.phase !== 'done'; i++) { story.stepStoryRun(sr, balance.timing.step); infinite.drainRunEvents(sr); }
  const info = story.stageInfo(chapter, st, balance);
  return { chapter: c, stage: st, win: sr.result.win, stars: sr.result.stars, wave: sr.wave, time: sr.battle.time, power: info.recommendedPower, boss: sr.boss.id };
});

writeFileSync(join(root, 'roblox/tests/cases.luau'), `-- Gerado por tools/roblox/gen_cases.mjs. Não edite à mão.\nreturn ${lua(cases)}\n`);
console.log(`ondas ${log.length}, invocações ${pulls.length}, história ${cases.story.map((x) => `${x.chapter}-${x.stage}:${x.win ? x.stars : 'derrota'}`).join(' ')}`);
