// Modo História: capítulos, fases, progresso, estrelas, recompensas e tutorial. Puro (sem DOM).
import { createBattle, step as stepBattle, drainEvents } from './battle.js';
import { enemyBase, formation } from './infinite.js';
import { grantHero } from './gacha.js';
import { createRng, deriveSeed, pick } from './rng.js';
import { isSummonable, summonablePool } from './roster.js';
import { applyReward } from './save.js';
import { boostReward } from './store.js';

export const STAGES_PER_CHAPTER = 10;
export const TUTORIAL_STEPS = ['summon', 'team', 'play', 'done'];

export const stageKey = (chapter, stage) => `${chapter}-${stage}`;

// ------------------------------------------------------------ capítulos sem fim

/** Quantos capítulos tem cada ciclo (os escritos à mão em story.json). */
export const chaptersPerCycle = (story) => story.chapters.length;

/** Ciclo do capítulo: 1 para os capítulos 1–5, 2 para 6–10… */
export const chapterCycle = (story, id) => Math.floor((id - 1) / chaptersPerCycle(story)) + 1;

const generated = new WeakMap(); // story → Map(id → capítulo gerado), para manter a mesma referência

/**
 * Capítulo pelo número. A História não tem fim: depois dos capítulos de story.json, os seguintes
 * repetem os mesmos biomas em ciclos, com as ondas continuando de onde o ciclo anterior parou.
 * Capítulos gerados não têm diálogos; o último de cada ciclo libera o próximo ciclo.
 */
export function chapterById(story, id) {
  if (!Number.isInteger(id) || id < 1) return null;
  const n = chaptersPerCycle(story);
  if (id <= n) return story.chapters[id - 1] ?? null;
  let cache = generated.get(story);
  if (!cache) generated.set(story, (cache = new Map()));
  if (cache.has(id)) return cache.get(id);
  const base = story.chapters[(id - 1) % n];
  const cycle = chapterCycle(story, id);
  const span = story.chapters[n - 1].waveEnd; // quantas "ondas" um ciclo inteiro cobre
  const offset = span * (cycle - 1);
  const ch = {
    ...base,
    id,
    cycle,
    waveStart: base.waveStart + offset,
    waveEnd: base.waveEnd + offset,
    unlocks: id % n === 0 ? ['nextCycle'] : [],
    dialogs: {},
  };
  cache.set(id, ch);
  return ch;
}

/** Capítulos de um ciclo (1 = os de story.json). */
export function cycleChapters(story, cycle) {
  const n = chaptersPerCycle(story);
  return Array.from({ length: n }, (_, i) => chapterById(story, (cycle - 1) * n + i + 1));
}

/** Maior ciclo já liberado (o ciclo de um capítulo libera quando o primeiro capítulo dele libera). */
export function maxUnlockedCycle(save, story) {
  let c = 1;
  while (isChapterUnlocked(save, c * chaptersPerCycle(story) + 1)) c += 1;
  return c;
}

// ------------------------------------------------------------ inimigos

/** Inimigos do bioma que já têm sprite; sem nenhum, usa todos os que têm. */
export function chapterPool(chapter, roster, manifestIds) {
  const pool = chapter.enemies.map((id) => roster.find((h) => h.id === id)).filter((h) => h && isSummonable(h, manifestIds));
  return pool.length ? pool : summonablePool(roster, manifestIds);
}

/** Chefe do capítulo; se ainda não tiver sprite, o primeiro substituto que tenha. */
export function chapterBoss(chapter, roster, manifestIds) {
  for (const id of [chapter.boss, ...chapter.bossFallbacks]) {
    const h = roster.find((x) => x.id === id);
    if (h && isSummonable(h, manifestIds)) return h;
  }
  return summonablePool(roster, manifestIds)[0] ?? null;
}

/** "Onda equivalente" do Infinito para a força da fase (fase 1 = waveStart, fase 10 = waveEnd). */
export function stageWaveEq(chapter, stage) {
  const k = (stage - 1) / (STAGES_PER_CHAPTER - 1);
  return chapter.waveStart + (chapter.waveEnd - chapter.waveStart) * k;
}

export function stageInfo(chapter, stage, balance) {
  const waves = chapter.stageWaves[stage - 1];
  const eq = stageWaveEq(chapter, stage);
  const { level } = enemyBase(eq, balance);
  const lastEq = eq + balance.story.waveStep * (waves - 1);
  return {
    chapter: chapter.id,
    stage,
    waves,
    eq,
    enemyLevel: level,
    maxEnemyLevel: enemyBase(lastEq, balance).level,
    isBoss: stage === STAGES_PER_CHAPTER,
    recommendedPower: recommendedPower(lastEq, balance),
  };
}

/**
 * Poder sugerido: o poder de 3 heróis Míticos (status de Brigão) no nível da "onda equivalente".
 * Calibrado nas simulações: com esse poder o time costuma vencer a fase. Só referência, não trava nada.
 */
export function recommendedPower(eq, balance) {
  const level = Math.max(1, Math.ceil(eq));
  const c = balance.classes.Bruiser;
  const m = balance.rarityMult.Mitico * (1 + balance.level.growthPerLevel * (level - 1));
  const p = balance.power;
  const one = (c.hp * m) / p.hpDiv + c.atk * m * p.atkMult + c.def * m * p.defMult + c.spd * p.spdMult;
  return Math.round((one * 3 * 0.9) / 10) * 10;
}

/**
 * Monta os inimigos da onda `waveIdx` (0..) de uma fase. A última onda da fase 10 traz o chefe.
 * Todos chegam corrompidos.
 */
export function makeStoryWave(chapter, stage, waveIdx, pool, boss, rng, balance) {
  const st = balance.story;
  const waves = chapter.stageWaves[stage - 1];
  const eq = stageWaveEq(chapter, stage) + st.waveStep * waveIdx;
  const { level, mult } = enemyBase(eq, balance);
  const base = { level, hpMult: mult, atkMult: mult, defMult: mult, corrupted: true };
  const last = waveIdx === waves - 1;

  if (last && stage === STAGES_PER_CHAPTER && boss) {
    return [
      {
        ...base,
        hero: boss,
        slot: 0,
        lane: 0.5,
        isBoss: true,
        scale: st.bossScale,
        hpMult: mult * st.bossHpMult,
        atkMult: mult * st.bossAtkMult,
      },
      ...Array.from({ length: st.bossMinions }, (_, i) => ({ ...base, hero: pick(rng, pool), slot: 2 + i })),
    ];
  }

  const w = balance.waves;
  let count = Math.min(w.maxCount, w.baseCount + Math.floor((eq - 1) / w.countEveryWaves));
  if (last) count = Math.min(w.maxCount, count + st.lastWaveExtra);
  const heroes = Array.from({ length: count }, () => pick(rng, pool));
  return formation(heroes, base);
}

// ------------------------------------------------------------ fase (corrida)

/**
 * Uma fase da História: N ondas seguidas; o HP e a energia passam de uma onda para a outra
 * (com uma pequena cura entre elas) e quem cai fica fora até o fim da fase.
 */
export function createStoryRun({ team, chapter, stage, roster, manifestIds, seed, balance, autoUlt = true }) {
  const run = {
    kind: 'story',
    cfg: balance,
    seed,
    rng: createRng(deriveSeed(seed, `story-${chapter.id}-${stage}`)),
    chapterId: chapter.id,
    chapter,
    stage,
    team,
    pool: chapterPool(chapter, roster, manifestIds),
    boss: chapterBoss(chapter, roster, manifestIds),
    waves: chapter.stageWaves[stage - 1],
    waveIdx: 0,
    wave: 1,
    autoUlt,
    phase: 'intro',
    phaseTime: 0,
    battle: null,
    battleCount: 0,
    events: [],
    carry: {}, // slot → {hp, energy}
    fallen: new Set(),
    result: null, // {win, stars, fallen}
  };
  startStoryWave(run);
  return run;
}

function startStoryWave(run) {
  const make = (i) => makeStoryWave(run.chapter, run.stage, i, run.pool, run.boss, run.rng, run.cfg);
  const enemies = run.upcoming?.enemies ?? make(run.waveIdx);
  // a próxima onda já fica sorteada, para a tela baixar os sprites antes
  run.upcoming = run.waveIdx + 1 < run.waves ? { enemies: make(run.waveIdx + 1) } : null;
  const players = run.team
    .filter((spec) => !run.fallen.has(spec.slot))
    .map((spec) => ({ ...spec, hp: run.carry[spec.slot]?.hp, energy: run.carry[spec.slot]?.energy ?? spec.energy ?? 0 }));
  run.battleCount += 1;
  run.battle = createBattle({
    players,
    enemies,
    seed: deriveSeed(run.seed, `story-wave-${run.battleCount}`),
    balance: run.cfg,
    autoUlt: run.autoUlt,
  });
  run.wave = run.waveIdx + 1;
  run.phase = 'intro';
  run.phaseTime = 0;
  const boss = enemies.some((e) => e.isBoss);
  run.events.push({ type: 'waveStart', wave: run.wave, of: run.waves, boss, story: true });
}

export function starsFor(fallenCount, balance) {
  if (fallenCount === 0) return 3;
  return fallenCount <= balance.story.twoStarsMaxFallen ? 2 : 1;
}

export function stepStoryRun(run, dt) {
  const tm = run.cfg.timing;
  run.phaseTime += dt;

  if (run.phase === 'intro') {
    if (run.phaseTime >= tm.waveIntroTime) {
      run.phase = 'fight';
      run.phaseTime = 0;
    }
    return;
  }

  stepBattle(run.battle, dt);
  for (const ev of drainEvents(run.battle)) run.events.push(ev);
  if (run.phase === 'done') return;

  if (run.phase === 'fight' && run.battle.result) {
    run.phase = 'outro';
    run.phaseTime = 0;
    const win = run.battle.result === 'win';
    for (const u of run.battle.units) {
      if (u.side !== 'player') continue;
      if (!u.alive) run.fallen.add(u.slot);
      else run.carry[u.slot] = { hp: u.hp, energy: u.energy, maxHp: u.maxHp };
    }
    if (!win) {
      run.result = { win: false, stars: 0, fallen: run.fallen.size };
      run.events.push({ type: 'stageLose', chapter: run.chapterId, stage: run.stage, wave: run.wave });
    } else if (run.waveIdx >= run.waves - 1) {
      const stars = starsFor(run.fallen.size, run.cfg);
      run.result = { win: true, stars, fallen: run.fallen.size };
      run.events.push({ type: 'stageWin', chapter: run.chapterId, stage: run.stage, stars });
    } else {
      run.events.push({ type: 'storyWaveWin', wave: run.wave, of: run.waves });
    }
    return;
  }

  if (run.phase === 'outro' && run.phaseTime >= tm.waveOutroTime) {
    if (run.result) {
      run.phase = 'done';
      run.phaseTime = 0;
      return;
    }
    // cura leve entre ondas
    const heal = run.cfg.story.healBetweenWaves;
    for (const c of Object.values(run.carry)) c.hp = Math.min(c.maxHp, c.hp + c.maxHp * heal);
    run.waveIdx += 1;
    startStoryWave(run);
  }
}

// ------------------------------------------------------------ progresso

export function ensureStoryState(save) {
  if (!save.story || typeof save.story !== 'object') save.story = {};
  save.story.stages ??= {};
  save.story.seen ??= {};
  save.story.tutorial ??= 'summon';
  return save.story;
}

export function stageProgress(save, chapter, stage) {
  return save.story?.stages?.[stageKey(chapter, stage)] ?? null;
}

export function isStageCleared(save, chapter, stage) {
  return (stageProgress(save, chapter, stage)?.clears ?? 0) > 0;
}

export function isStageUnlocked(save, chapter, stage) {
  if (chapter === 1 && stage === 1) return true;
  if (stage > 1) return isStageCleared(save, chapter, stage - 1);
  return isStageCleared(save, chapter - 1, STAGES_PER_CHAPTER);
}

export const isChapterUnlocked = (save, chapter) => isStageUnlocked(save, chapter, 1);
export const isChapterCleared = (save, chapter) => isStageCleared(save, chapter, STAGES_PER_CHAPTER);

export function chapterStars(save, chapter) {
  let n = 0;
  for (let s = 1; s <= STAGES_PER_CHAPTER; s++) n += stageProgress(save, chapter, s)?.stars ?? 0;
  return n;
}

/** Próxima fase a jogar (a primeira liberada e ainda não vencida), ou null se tudo vencido. */
export function nextStage(save, story) {
  // a História não acaba: sempre existe uma próxima fase
  for (let c = 1; ; c++) {
    for (let s = 1; s <= STAGES_PER_CHAPTER; s++) {
      if (!isStageUnlocked(save, c, s)) return null;
      if (!isStageCleared(save, c, s)) return { chapter: c, stage: s };
    }
  }
}

/** Recurso liberado pela História (story.json → unlocks). Recursos fora da tabela estão sempre liberados. */
export function featureUnlocked(save, feature, story) {
  const ch = story.chapters.find((c) => c.unlocks.includes(feature));
  return ch ? isChapterCleared(save, ch.id) : true;
}

export function featureChapter(feature, story) {
  return story.chapters.find((c) => c.unlocks.includes(feature))?.id ?? null;
}

/** O Infinito não tem teto de ondas. (Mantido como função para o modo poder ganhar regras no futuro.) */
export function infiniteMaxWave() {
  return Infinity;
}

/**
 * Inimigos do Infinito: os brainrots dos capítulos já liberados + os iniciais (todos com sprite).
 */
export function infinitePool(save, story, roster, manifestIds, balance) {
  const ids = new Set(balance.start.enemies);
  for (const c of story.chapters) if (isChapterUnlocked(save, c.id)) for (const id of c.enemies) ids.add(id);
  const pool = summonablePool(roster, manifestIds).filter((h) => ids.has(h.id));
  return pool.length ? pool : summonablePool(roster, manifestIds);
}

/** Ouro e XP de uma fase (sempre dados, na primeira vitória e nas repetições). */
export function stageBaseReward(chapter, stage, balance) {
  const st = balance.story;
  const waves = chapter.stageWaves[stage - 1];
  const eq = stageWaveEq(chapter, stage);
  return {
    gold: Math.round((st.goldPerWave[0] + st.goldPerWave[1] * eq) * waves),
    xp: Math.round((st.xpPerWave[0] + st.xpPerWave[1] * eq) * waves),
  };
}

/** Prévia das recompensas (para o painel da fase). */
export function stageRewardPreview(save, chapter, stage, balance) {
  const first = !isStageCleared(save, chapter.id, stage);
  const base = stageBaseReward(chapter, stage, balance);
  const bonus = first ? (stage === STAGES_PER_CHAPTER ? balance.story.bossFirstWin : balance.story.firstWin) : null;
  return {
    first,
    gold: base.gold,
    xp: base.xp,
    gems: bonus?.gems ?? 0,
    freeSummons: bonus?.freeSummons ?? 0,
    items: { ...(bonus?.items ?? {}) },
  };
}

/**
 * Registra o resultado de uma fase vencida e entrega as recompensas.
 * Na primeira vitória da fase 10, o chefe "volta ao normal" e entra para o time (ou vira selo).
 * @returns {{first:boolean, stars:number, bestStars:number, gold:number, xp:number, gems:number,
 *   freeSummons:number, items:object, levelUps:number, rescue:object|null, unlocked:string[]}}
 */
export function completeStage(save, chapter, stage, stars, { roster, manifestIds, balance, now, boss }) {
  const story = ensureStoryState(save);
  const key = stageKey(chapter.id, stage);
  const prev = story.stages[key];
  const r = boostReward(save, stageRewardPreview(save, chapter, stage, balance), now);
  story.stages[key] = { stars: Math.max(prev?.stars ?? 0, stars), clears: (prev?.clears ?? 0) + 1 };

  const levelUps = applyReward(save, { gold: r.gold, xp: r.xp, gems: r.gems, items: r.items }, balance);
  save.freeSummons += r.freeSummons;
  save.stats.storyWins = (save.stats.storyWins ?? 0) + 1;

  let rescue = null;
  let unlocked = [];
  if (r.first && stage === STAGES_PER_CHAPTER) {
    const hero = boss ?? chapterBoss(chapter, roster, manifestIds);
    if (hero) rescue = { heroId: hero.id, ...grantHero(save, hero, balance.gacha, now) };
    unlocked = [...chapter.unlocks];
  }
  if (r.first && chapter.id === 1 && stage === 1 && story.tutorial !== 'done') story.tutorial = 'done';
  return { ...r, stars, bestStars: story.stages[key].stars, levelUps, rescue, unlocked };
}

// ------------------------------------------------------------ diálogos e tutorial

/** Diálogo a mostrar antes (when='before') ou depois (when='after') de uma fase, se ainda não visto. */
export function dialogFor(save, chapter, stage, when) {
  const d = chapter.dialogs;
  let key = null;
  if (when === 'before' && stage === 1) key = d.intro;
  if (when === 'after' && stage === 5) key = d.mid;
  if (when === 'after' && stage === STAGES_PER_CHAPTER) key = d.end;
  if (!key || save.story?.seen?.[key]) return null;
  return key;
}

export function markDialogSeen(save, key) {
  ensureStoryState(save).seen[key] = true;
}

/** Avança o tutorial: 'summoned' (fez uma invocação), 'teamDone' (fechou a tela de Heróis). */
export function advanceTutorial(save, event) {
  const story = ensureStoryState(save);
  const step = story.tutorial;
  if (step === 'summon' && event === 'summoned') story.tutorial = 'team';
  else if (step === 'team' && event === 'teamDone') story.tutorial = 'play';
  return story.tutorial !== step;
}
