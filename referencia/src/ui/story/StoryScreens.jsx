// Telas do Modo História: escolha de modo, mapa-múndi, mapa do capítulo, painel da fase,
// diálogo com texto letra por letra, resultado da fase e setas do tutorial.
import { useEffect, useMemo, useRef, useState } from 'react';
import balance from '../../core/data/balance.json';
import story from '../../core/data/story.json';
import {
  STAGES_PER_CHAPTER, chapterBoss, chapterById, chapterCycle, chapterPool, chapterStars, cycleChapters, isChapterUnlocked,
  isStageCleared, isStageUnlocked, maxUnlockedCycle, nextStage, stageInfo, stageProgress, stageRewardPreview,
} from '../../core/story.js';
import { teamPowerOf } from '../../core/heroes.js';
import { assetUrl, mountArt } from '../../render/assets.js';
import { createBackground } from '../../render/background.js';
import { createWorldMap } from '../../render/worldmap.js';
import { formatNumber, t } from '../../i18n/index.js';
import { Button, Panel, TitleBand } from '../kit.jsx';
import { Modal } from '../Modal.jsx';
import { PixelIcon } from '../PixelIcon.jsx';
import { SpriteView } from '../SpriteView.jsx';
import { Silhouette } from '../HeroCard.jsx';
import { sfx } from '../../audio/audio.js';
import './story.css';

const CORRUPT_TINT = 'rgba(78, 18, 118, 0.42)';

// ------------------------------------------------------------ utilidades

function StarRow({ n, size = 16, max = 3 }) {
  return (
    <span className="bl-starrow">
      {Array.from({ length: max }, (_, i) => (
        <PixelIcon key={i} name="star" size={size} className={i < n ? '' : 'is-off'} />
      ))}
    </span>
  );
}

function RewardList({ r }) {
  return (
    <div className="bl-rewards">
      {r.gold > 0 && (
        <span className="bl-reward">
          <PixelIcon name="coin" size={18} />
          <span className="bl-num">{formatNumber(r.gold)}</span>
        </span>
      )}
      {r.xp > 0 && (
        <span className="bl-reward">
          <span className="bl-reward__xp">XP</span>
          <span className="bl-num">{formatNumber(r.xp)}</span>
        </span>
      )}
      {r.gems > 0 && (
        <span className="bl-reward">
          <PixelIcon name="gem" size={18} />
          <span className="bl-num">{formatNumber(r.gems)}</span>
        </span>
      )}
      {r.freeSummons > 0 && (
        <span className="bl-reward">
          <PixelIcon name="pizza" size={18} />
          <span className="bl-num">+{r.freeSummons}</span>
        </span>
      )}
      {Object.entries(r.items ?? {}).map(([id, n]) => (
        <span key={id} className="bl-reward" title={t(`item.${id}`)}>
          <PixelIcon name="scroll" size={18} />
          <span>{t(`itemShort.${id}`)}</span>
          {n > 1 && <span className="bl-num">×{n}</span>}
        </span>
      ))}
    </div>
  );
}

/** Canvas 1280×720 que desenha um fundo animado (mapa-múndi ou bioma). */
function BgCanvas({ make, draw, dim = 0 }) {
  const ref = useRef(null);
  const artRef = useRef(null);
  const drawRef = useRef(draw);
  drawRef.current = draw;
  useEffect(() => {
    let alive = true;
    let raf = 0;
    let bg = null;
    const start = performance.now();
    make().then((b) => {
      if (!alive) return;
      bg = b;
      mountArt(artRef.current, b.art);
    });
    const loop = (now) => {
      if (!alive) return;
      raf = requestAnimationFrame(loop);
      const ctx = ref.current?.getContext('2d');
      if (!ctx || !bg) return;
      ctx.clearRect(0, 0, 1280, 720);
      drawRef.current(ctx, bg, (now - start) / 1000);
      if (dim) {
        ctx.fillStyle = `rgba(20, 8, 4, ${dim})`;
        ctx.fillRect(0, 0, 1280, 720);
      }
    };
    raf = requestAnimationFrame(loop);
    return () => {
      alive = false;
      cancelAnimationFrame(raf);
    };
    // make é estável por tela
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);
  return (
    <>
      <div ref={artRef} className="bl-art" />
      <canvas ref={ref} width={1280} height={720} className="bl-story__bg" />
    </>
  );
}

function ScreenHead({ title, sub, onBack, backLabel, right }) {
  return (
    <div className="bl-story__head">
      <Button variant="neutral" onClick={onBack} style={{ minHeight: 52 }}>
        ◀ {backLabel}
      </Button>
      <Panel tight style={{ flex: 1 }} bodyStyle={{ padding: '0 14px', display: 'flex', alignItems: 'center', gap: 14, height: '100%' }}>
        <div style={{ flex: '0 0 auto', minWidth: 320 }}>
          <TitleBand>{title}</TitleBand>
        </div>
        {sub && <span className="bl-label">{sub}</span>}
        <span style={{ marginLeft: 'auto' }}>{right}</span>
      </Panel>
    </div>
  );
}

// ------------------------------------------------------------ escolha de modo

export function PlayModal({ save, onInfinite, onStory, onClose, tutorial }) {
  const nxt = nextStage(save, story);
  return (
    <Modal title={t('play.title')} onClose={onClose} width={720}>
      <div className="bl-playpick">
        <button type="button" className="bl-playpick__card is-infinite" onClick={onInfinite}>
          <span className="bl-playpick__art">
            <PixelIcon name="swords" size={64} />
          </span>
          <b>{t('play.infinite')}</b>
          <span>{t('play.infiniteDesc')}</span>
          <span className="bl-playpick__tag">{t('play.running')}</span>
        </button>
        <button type="button" className={`bl-playpick__card is-story ${tutorial ? 'is-hint' : ''}`} onClick={onStory}>
          <span className="bl-playpick__art">
            <PixelIcon name="flag" size={64} />
          </span>
          <b>{t('play.story')}</b>
          <span>{t('play.storyDesc')}</span>
          <span className="bl-playpick__tag">
            {nxt ? t('play.continue', { id: `${nxt.chapter}-${nxt.stage}` }) : t('play.allDone')}
          </span>
        </button>
      </div>
    </Modal>
  );
}

// ------------------------------------------------------------ mapa-múndi

/** Ciclo a abrir no mapa-múndi: o da próxima fase a jogar (ou o último liberado). */
function defaultCycle(save) {
  const nxt = nextStage(save, story);
  return nxt ? chapterCycle(story, nxt.chapter) : maxUnlockedCycle(save, story);
}

export function WorldMapScreen({ save, cycle: initialCycle, onPick, onClose, tutorial }) {
  const maxCycle = maxUnlockedCycle(save, story);
  const [cycle, setCycle] = useState(() => Math.min(maxCycle, initialCycle ?? defaultCycle(save)));
  const chapters = cycleChapters(story, cycle);
  const locked = chapters.map((c) => !isChapterUnlocked(save, c.id));
  const total = chapters.reduce((s, c) => s + chapterStars(save, c.id), 0);
  return (
    <div className="bl-screen bl-story">
      <BgCanvas make={() => createWorldMap(story.worldNodes)} draw={(ctx, bg, tt) => bg.draw(ctx, tt, locked)} />
      <ScreenHead
        title={cycle > 1 ? `${t('story.worldTitle')} · ${t('story.cycle', { n: cycle })}` : t('story.worldTitle')}
        backLabel={t('story.leave')}
        onBack={onClose}
        right={
          <span className="bl-story__total">
            <PixelIcon name="star" size={20} /> <span className="bl-num">{total}/{chapters.length * 30}</span>
          </span>
        }
      />
      {maxCycle > 1 && (
        <div className="bl-cyclenav">
          <Button small variant="neutral" disabled={cycle <= 1} onClick={() => setCycle(cycle - 1)}>
            ◀ {t('story.cyclePrev')}
          </Button>
          <span className="bl-cyclenav__label bl-outline">{t('story.cycle', { n: cycle })}</span>
          <Button
            small
            variant="neutral"
            disabled={cycle >= maxCycle}
            title={cycle >= maxCycle ? t('story.cycleLocked') : undefined}
            onClick={() => setCycle(cycle + 1)}
          >
            {t('story.cycleNext')} ▶
          </Button>
        </div>
      )}
      {chapters.map((c, i) => {
        const [x, y] = story.worldNodes[i];
        const isLocked = locked[i];
        const stars = chapterStars(save, c.id);
        return (
          <button
            key={c.id}
            type="button"
            className={`bl-worldnode ${isLocked ? 'is-locked' : ''} ${tutorial && c.id === 1 ? 'is-hint' : ''}`}
            style={{ left: x, top: y + 62 }}
            onClick={() => (isLocked ? null : onPick(c.id))}
            title={isLocked ? t('story.lockedHint') : undefined}
          >
            <span className="bl-worldnode__ch">{t('story.chapter', { n: c.id })}</span>
            <span className="bl-worldnode__name">{t(`story.biome.${c.key}`)}</span>
            {isLocked ? (
              <span className="bl-worldnode__lock">
                <PixelIcon name="lock" size={16} /> {t('story.locked')}
              </span>
            ) : (
              <span className="bl-worldnode__stars">
                <PixelIcon name="star" size={14} /> <span className="bl-num">{stars}/30</span>
              </span>
            )}
          </button>
        );
      })}
      {tutorial && cycle === 1 && <TutorialArrow x={story.worldNodes[0][0]} y={story.worldNodes[0][1] + 10} text={t('tutorial.story')} dir="down" />}
    </div>
  );
}

// ------------------------------------------------------------ mapa do capítulo

export function ChapterMapScreen({ save, data, chapterId, onBack, onFight, onTeam, tutorial }) {
  const chapter = chapterById(story, chapterId);
  const firstOpen = useMemo(() => {
    for (let s = 1; s <= STAGES_PER_CHAPTER; s++) if (isStageUnlocked(save, chapterId, s) && !isStageCleared(save, chapterId, s)) return s;
    return 1;
  }, [save, chapterId]);
  const [sel, setSel] = useState(firstOpen);
  const nodes = story.mapNodes;
  const cleared = (s) => isStageCleared(save, chapterId, s);

  // trilha: segmentos até a última fase vencida ficam cheios
  const path = nodes.map(([x, y]) => `${x},${y}`).join(' ');
  let doneN = 0;
  for (let s = 1; s <= STAGES_PER_CHAPTER; s++) if (cleared(s)) doneN = s;
  const donePath = nodes.slice(0, Math.min(STAGES_PER_CHAPTER, doneN + 1)).map(([x, y]) => `${x},${y}`).join(' ');

  return (
    <div className="bl-screen bl-story">
      <BgCanvas make={() => createBackground(chapter.bg)} draw={(ctx, bg, tt) => bg.draw(ctx, tt)} dim={0.28} />
      <ScreenHead
        title={`${t('story.chapter', { n: chapter.id })} · ${t(`story.biome.${chapter.key}`)}${chapter.cycle > 1 ? ` · ${t('story.cycle', { n: chapter.cycle })}` : ''}`}
        backLabel={t('story.toMap')}
        onBack={onBack}
        right={
          <span className="bl-story__total">
            <PixelIcon name="star" size={20} /> <span className="bl-num">{chapterStars(save, chapterId)}/30</span>
          </span>
        }
      />
      <svg className="bl-chapter__path" width="1280" height="720" viewBox="0 0 1280 720">
        <polyline points={path} fill="none" stroke="rgba(42,26,18,0.55)" strokeWidth="16" strokeLinejoin="round" />
        <polyline points={path} fill="none" stroke="#e9d6ae" strokeWidth="8" strokeDasharray="10 10" strokeLinejoin="round" />
        <polyline points={donePath} fill="none" stroke="#ffd23a" strokeWidth="8" strokeLinejoin="round" />
      </svg>
      {nodes.map(([x, y], i) => {
        const s = i + 1;
        const open = isStageUnlocked(save, chapterId, s);
        const prog = stageProgress(save, chapterId, s);
        const boss = s === STAGES_PER_CHAPTER;
        return (
          <button
            key={s}
            type="button"
            className={[
              'bl-stagenode',
              boss ? 'is-boss' : '',
              open ? '' : 'is-locked',
              prog?.clears ? 'is-cleared' : '',
              sel === s ? 'is-selected' : '',
              open && !prog?.clears ? 'is-current' : '',
            ].join(' ')}
            style={{ left: x, top: y }}
            onClick={() => setSel(s)}
          >
            <span className="bl-stagenode__id bl-num">
              {chapterId}-{s}
            </span>
            {!open && <PixelIcon name="lock" size={16} className="bl-stagenode__lock" />}
            {prog?.clears ? <StarRow n={prog.stars} size={13} /> : null}
          </button>
        );
      })}
      {tutorial && chapterId === 1 && <TutorialArrow x={nodes[0][0]} y={nodes[0][1] - 40} text={t('tutorial.story')} dir="down" />}
      <StagePanel save={save} data={data} chapter={chapter} stage={sel} onFight={() => onFight(chapterId, sel)} onTeam={onTeam} hint={tutorial} />
    </div>
  );
}

function StagePanel({ save, data, chapter, stage, onFight, onTeam, hint }) {
  const info = stageInfo(chapter, stage, balance);
  const open = isStageUnlocked(save, chapter.id, stage);
  const prog = stageProgress(save, chapter.id, stage);
  const reward = stageRewardPreview(save, chapter, stage, balance);
  const myPower = teamPowerOf(save, data.roster, save.activeTeam, balance);
  const pool = chapterPool(chapter, data.roster, data.manifestIds);
  const boss = info.isBoss ? chapterBoss(chapter, data.roster, data.manifestIds) : null;
  const bossReal = data.roster.find((h) => h.id === chapter.boss);
  const enemies = boss ? [boss] : pool.slice(0, 3);
  return (
    <Panel className="bl-stagepanel" title={t('story.stage', { id: `${chapter.id}-${stage}` })}>
      {info.isBoss && (
        <div className="bl-stagepanel__boss">
          {t('story.bossStage')}: <b>{bossReal?.name}</b>
        </div>
      )}
      <div className="bl-stagepanel__enemies">
        {enemies.map((h) => (
          <div key={h.id} className="bl-stagepanel__enemy" title={h.name}>
            <SpriteView id={h.id} anim="idle" flip tint={CORRUPT_TINT} width={info.isBoss ? 150 : 84} height={info.isBoss ? 100 : 74} />
          </div>
        ))}
      </div>
      <div className="bl-stagepanel__facts">
        <span>
          <PixelIcon name="swords" size={16} /> <span className="bl-num">{info.waves}</span> {t('story.wavesWord')}
        </span>
        <span>{t('story.enemyLevel', { a: info.enemyLevel, b: info.maxEnemyLevel })}</span>
      </div>
      <div className="bl-stagepanel__power">
        <span>{t('story.recPower')}</span>
        <b className="bl-num">{formatNumber(info.recommendedPower)}</b>
        <span>{t('story.yourPower')}</span>
        <b className={`bl-num ${myPower < info.recommendedPower ? 'is-low' : 'is-ok'}`}>{formatNumber(myPower)}</b>
      </div>
      <div className="bl-stagepanel__rw">
        <div className="bl-label">{reward.first ? t('story.firstReward') : t('story.repeatReward')}</div>
        <RewardList r={reward} />
      </div>
      <div className="bl-stagepanel__stars">
        <StarRow n={prog?.stars ?? 0} size={20} />
        <span className="bl-label">{t('story.starsHint')}</span>
      </div>
      <div className="bl-stagepanel__actions">
        <Button variant="neutral" icon="heroes" onClick={onTeam}>
          {t('story.editTeam')}
        </Button>
        <Button variant="primary" onClick={onFight} disabled={!open} className={hint && open ? 'is-hint' : ''}>
          {open ? t('story.fight') : t('story.locked')}
        </Button>
      </div>
      {!open && <div className="bl-label" style={{ textAlign: 'center' }}>{t('story.stageLocked')}</div>}
    </Panel>
  );
}

// ------------------------------------------------------------ diálogo

const PORTRAITS = {
  nonna: {
    palette: { k: '#2a1a12', g: '#e6e1d8', G: '#a9a397', s: '#f0c49a', S: '#d9a273', w: '#cfeaff', r: '#c8372d', R: '#8f2116', p: '#ee9a90', y: '#f2c531' },
    rows: [
      '......GggG......',
      '.....GggggG.....',
      '...GGGggggGGG...',
      '..GgggggggggggG.',
      '..GgsssssssssgG.',
      '..gssssssssssg..',
      '..skkkkskkkkss..',
      '..skwwksskwwks..',
      '..skkkkskkkkss..',
      '..sssssSSsssss..',
      '..spssssssssps..',
      '...sskssssksss..',
      '....sskkkkss....',
      '..rrrrrrrrrrrr..',
      '.rrRrrrrrrrrRrr.',
      '.rrRrrryyrrrRrr.',
    ],
  },
  illag: {
    palette: { p: '#6a2a9a', P: '#3d145e', r: '#ff2433', R: '#ffd5d5', w: '#e9d6ff', m: '#ff2bd6' },
    rows: [
      '................',
      '.....pppppp.....',
      '...pppppppppp...',
      '..pppPPppPPppp..',
      '.pppPrRpPrRPppp.',
      '.ppppRrpppRrppp.',
      'pppppppppppppppm',
      'ppppwpwpwpwppppp',
      'pppppppppppppppp',
      '.mppppppppppppp.',
      '.pppppppppppppp.',
      '..pp.ppp.ppp.pp.',
      '..p...p...p...p.',
      '................',
      '...m.......m....',
      '................',
    ],
  },
  algoritmo: {
    palette: { k: '#1a1020', b: '#12324a', B: '#1c4866', w: '#d9f0ff', c: '#2fd3ff', x: '#000000' },
    rows: [
      '................',
      '.kkkkkkkkkkkkkk.',
      '.kbbbbbbbbbbbbk.',
      '.kbBbbwwwwbbbbk.',
      '.kbbbwwccwwbbbk.',
      '.kbbbwcxxcwbbbk.',
      '.kbbbwcxxcwbbbk.',
      '.kbbbwwccwwbbbk.',
      '.kbbbbwwwwbbbbk.',
      '.kbbbbbbbbbbbBk.',
      '.kkkkkkkkkkkkkk.',
      '......kkkk......',
      '......kkkk......',
      '....kkkkkkkk....',
      '................',
      '................',
    ],
  },
};

function PixelPortrait({ id, size = 128 }) {
  const p = PORTRAITS[id];
  const cells = [];
  p.rows.forEach((row, y) =>
    [...row].forEach((ch, x) => {
      if (ch !== '.' && p.palette[ch]) cells.push(<rect key={`${x}-${y}`} x={x} y={y} width="1.02" height="1.02" fill={p.palette[ch]} />);
    }),
  );
  return (
    <svg width={size} height={size} viewBox="0 0 16 16" shapeRendering="crispEdges" className={id === 'illag' ? 'bl-glitch' : ''}>
      {cells}
    </svg>
  );
}

function SpeakerArt({ id, data }) {
  if (PORTRAITS[id]) return <PixelPortrait id={id} />;
  const def = data.manifest.characters[id];
  if (def?.portrait) return <img src={assetUrl(def.portrait)} alt="" draggable={false} />;
  if (def) return <SpriteView id={id} anim="idle" width={150} height={140} />;
  return <Silhouette size={110} />;
}

function speakerName(id, roster) {
  if (PORTRAITS[id]) return t(`story.speaker.${id}`);
  return roster.find((h) => h.id === id)?.name ?? id;
}

/** Diálogo curto: retrato, nome e texto letra por letra. Toque completa/avança; "Pular" fecha. */
export function Dialogue({ dlgKey, data, onDone }) {
  const speakers = story.dialogs[dlgKey] ?? [];
  const [i, setI] = useState(0);
  const [shown, setShown] = useState(0);
  const text = t(`story.dlg.${dlgKey}.${i + 1}`);
  const full = shown >= text.length;
  const doneRef = useRef(onDone);
  doneRef.current = onDone;

  useEffect(() => {
    setShown(0);
    sfx('dialogOpen');
    const id = setInterval(() => setShown((n) => n + 1), 28);
    return () => clearInterval(id);
  }, [i]);
  // "voz" de máquina de escrever: um bip a cada 3 letras enquanto o texto aparece
  useEffect(() => {
    if (!full && shown % 3 === 1) sfx('blip');
  }, [shown, full]);

  const advance = () => {
    if (!full) setShown(text.length);
    else if (i + 1 < speakers.length) setI(i + 1);
    else doneRef.current();
  };

  useEffect(() => {
    const onKey = (e) => {
      if (e.key === ' ' || e.key === 'Enter') advance();
      if (e.key === 'Escape') doneRef.current();
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  });

  const who = speakers[i];
  const villain = who === 'illag' || who === 'algoritmo';
  return (
    <div className="bl-dialog" onClick={advance}>
      <button
        type="button"
        className="bl-btn bl-btn--neutral bl-btn--small bl-dialog__skip"
        onClick={(e) => {
          e.stopPropagation();
          doneRef.current();
        }}
      >
        {t('story.skip')} ▶▶
      </button>
      <div className={`bl-dialog__box ${villain ? 'is-villain' : ''}`}>
        <div className="bl-dialog__portrait" key={who}>
          <SpeakerArt id={who} data={data} />
        </div>
        <div className="bl-dialog__body">
          <div className="bl-dialog__name">{speakerName(who, data.roster)}</div>
          <p className="bl-dialog__text">{text.slice(0, shown)}</p>
          <div className="bl-dialog__foot">
            <span className="bl-num">
              {i + 1}/{speakers.length}
            </span>
            {full && <span className="bl-dialog__next">▼ {t('story.tapNext')}</span>}
          </div>
        </div>
      </div>
    </div>
  );
}

// ------------------------------------------------------------ resultado

export function StoryResult({ result, data, onNext, onRetry, onMap }) {
  const { win, chapter, stage, reward } = result;
  const [shownStars, setShownStars] = useState(0);
  useEffect(() => {
    if (!win) return undefined;
    const ids = [1, 2, 3].map((n) => setTimeout(() => setShownStars(n), 250 + n * 320));
    return () => ids.forEach(clearTimeout);
  }, [win]);
  const id = `${chapter}-${stage}`;
  const rescueHero = reward?.rescue ? data.roster.find((h) => h.id === reward.rescue.heroId) : null;
  return (
    <div className="bl-modal">
      <div className="bl-result">
        <Panel title={win ? t('story.victory') : t('story.defeat')}>
          <div className="bl-result__body">
            <div className="bl-result__title">{win ? t('story.resultWin', { id }) : t('story.resultLose', { id })}</div>
            {win ? (
              <>
                <div className="bl-result__stars">
                  {[1, 2, 3].map((n) => (
                    <span key={n} className={`bl-result__star ${n <= shownStars && n <= reward.stars ? 'is-on' : ''} ${n <= shownStars ? 'is-shown' : ''}`}>
                      <PixelIcon name="star" size={56} />
                    </span>
                  ))}
                </div>
                <div className="bl-label" style={{ textAlign: 'center' }}>
                  {t('story.starsHint')}
                </div>
                <div className="bl-label" style={{ marginTop: 8 }}>
                  {reward.first ? t('story.firstReward') : t('story.repeatReward')}
                </div>
                <RewardList r={reward} />
                {rescueHero && (
                  <div className="bl-result__rescue">
                    <SpriteView id={rescueHero.id} anim="victory" width={140} height={120} fallbackHero={rescueHero} />
                    <b>
                      {reward.rescue.isNew
                        ? t('story.rescueNew', { name: rescueHero.name })
                        : reward.rescue.seal
                          ? t('story.rescueSeal', { name: rescueHero.name })
                          : t('story.rescueCoins', { name: rescueHero.name, n: reward.rescue.coins })}
                    </b>
                  </div>
                )}
                {reward.unlocked?.map((u) => (
                  <div key={u} className="bl-result__unlock">
                    <PixelIcon name="key" size={20} /> {t(`story.unlock.${u}`)}
                  </div>
                ))}
              </>
            ) : (
              <p className="bl-label">{t('story.loseTip')}</p>
            )}
            <div className="bl-result__actions">
              <Button variant="neutral" onClick={onMap}>
                {t('story.toMap')}
              </Button>
              <Button variant={win ? 'neutral' : 'primary'} onClick={onRetry}>
                {t('story.retry')}
              </Button>
              {win && onNext && (
                <Button variant="primary" onClick={onNext}>
                  {stage >= STAGES_PER_CHAPTER ? t('story.nextChapter') : t('story.next')} ▶
                </Button>
              )}
            </div>
          </div>
        </Panel>
      </div>
    </div>
  );
}

// ------------------------------------------------------------ tutorial

/** Seta pulando com um balão de texto. (x, y) = ponta da seta em coordenadas do palco. */
export function TutorialArrow({ x, y, text, dir = 'down', edge = false }) {
  return (
    <div className={`bl-tut bl-tut--${dir} ${edge ? 'bl-tut--edge' : ''}`} style={{ left: x, top: y }}>
      <div className="bl-tut__bubble">{text}</div>
      <div className="bl-tut__arrow" />
    </div>
  );
}
