// Simulação de batalha automática. Pura: sem DOM, sem canvas, sem Date/Math.random.
// O renderizador só LÊ o estado (posições, estados, eventos). Avança com step(b, dt) em passo fixo.
import { createRng, chance, next } from './rng.js';
import { heroStats, rollDamage } from './stats.js';

export const SIDE = Object.freeze({ PLAYER: 'player', ENEMY: 'enemy' });

/** Vagas: 0 Frente Esq. · 1 Frente Dir. · 2 Trás Esq. · 3 Trás Dir. */
export function slotInfo(slot) {
  return { row: slot < 2 ? 'front' : 'back', lane: slot % 2 };
}

/**
 * @typedef {object} UnitSpec
 * @property {object} hero entrada do roster ({id, name, class, rarity})
 * @property {number} level
 * @property {number} [seals]
 * @property {number} slot 0..3
 * @property {number} [lane] sobrescreve a linha (0..1, ex.: 0.5 para o chefe no meio)
 * @property {number} [energy] energia inicial
 * @property {boolean} [isBoss]
 * @property {number} [scale] escala visual
 * @property {number} [hpMult] @property {number} [atkMult] @property {number} [defMult]
 * @property {number} [spdMult] @property {number} [critAdd] bônus da arma
 * @property {string|null} [skin] skin vestida (só visual)
 * @property {number} [hp] HP atual (fases da História guardam o HP entre ondas); padrão = cheio
 * @property {boolean} [corrupted] inimigo corrompido pelo Il Lag (só visual)
 */

/**
 * @param {{players: UnitSpec[], enemies: UnitSpec[], seed: number, balance: object, autoUlt?: boolean}} o
 */
export function createBattle({ players, enemies, seed, balance, autoUlt = true }) {
  const b = {
    cfg: balance,
    time: 0,
    rng: createRng(seed),
    units: [],
    projectiles: [],
    events: [],
    result: null,
    autoUlt,
    nextId: 1,
  };
  for (const spec of players) b.units.push(makeUnit(b, spec, SIDE.PLAYER));
  for (const spec of enemies) b.units.push(makeUnit(b, spec, SIDE.ENEMY));
  return b;
}

function makeUnit(b, spec, side) {
  const cfg = b.cfg;
  const s = heroStats(spec.hero, spec.level, spec.seals ?? 0, cfg, spec.variant);
  const { row, lane: slotLane } = slotInfo(spec.slot);
  const lane = spec.lane ?? slotLane;
  const cols = side === SIDE.PLAYER ? cfg.arena.player : cfg.arena.enemy;
  const [y0, y1] = cfg.arena.rowsY;
  const dir = side === SIDE.PLAYER ? 1 : -1;
  // linha de baixo fica um pouco mais perto do centro (profundidade)
  const stagger = (lane - 0.5) * 2 * cfg.arena.rowStagger * dir;
  const homeX = (row === 'front' ? cols.frontX : cols.backX) + stagger;
  const homeY = y0 + (y1 - y0) * lane;
  const hp = Math.round(s.hp * (spec.hpMult ?? 1));
  return {
    uid: b.nextId++,
    side,
    heroId: spec.hero.id,
    skin: spec.skin ?? null,
    look: spec.skin ?? spec.hero.id, // desenho na tela
    name: spec.hero.name,
    cls: spec.hero.class,
    rarity: spec.hero.rarity,
    level: spec.level,
    slot: spec.slot,
    row,
    homeX,
    homeY,
    x: homeX,
    y: homeY,
    maxHp: hp,
    hp: spec.hp != null ? Math.max(1, Math.min(hp, Math.round(spec.hp))) : hp,
    atk: Math.round(s.atk * (spec.atkMult ?? 1)),
    def: Math.round(s.def * (spec.defMult ?? 1)),
    spd: s.spd * (spec.spdMult ?? 1),
    crit: s.crit + (spec.critAdd ?? 0),
    ranged: s.range === 'ranged',
    shield: 0,
    energy: Math.min(cfg.combat.energyMax, spec.energy ?? 0),
    // barra de ação começa com um pouco de variação para não agirem todos juntos
    gauge: next(b.rng) * 0.35,
    state: 'idle',
    timer: 0,
    action: null,
    targetUid: null,
    hitDone: false,
    tauntUntil: -1,
    stunOnHit: cfg.stun.heroes[spec.hero.id] ?? null,
    stunUntil: -Infinity,
    alive: true,
    isBoss: !!spec.isBoss,
    corrupted: !!spec.corrupted,
    variant: spec.variant ?? 'normal',
    scale: spec.scale ?? 1,
    ultRequested: false,
  };
}

// ---------------------------------------------------------------- consultas

export function unitById(b, uid) {
  return b.units.find((u) => u.uid === uid) ?? null;
}

export function aliveUnits(b, side) {
  return b.units.filter((u) => u.alive && u.side === side);
}

function foesOf(b, u) {
  return aliveUnits(b, u.side === SIDE.PLAYER ? SIDE.ENEMY : SIDE.PLAYER);
}

function dist2(a, c) {
  const dx = a.x - c.x;
  const dy = a.y - c.y;
  return dx * dx + dy * dy;
}

function nearest(from, list) {
  let best = null;
  let bd = Infinity;
  for (const u of list) {
    const d = dist2(from, { x: u.homeX, y: u.homeY });
    if (d < bd) {
      bd = d;
      best = u;
    }
  }
  return best;
}

/** Regras de alvo: provocação > (assassino: trás) > frente > trás; atirador: mais próximo. */
export function selectTarget(b, u) {
  const foes = foesOf(b, u);
  if (foes.length === 0) return null;
  const taunters = foes.filter((f) => f.tauntUntil > b.time);
  if (taunters.length) return nearest(u, taunters);
  const front = foes.filter((f) => f.row === 'front');
  const back = foes.filter((f) => f.row === 'back');
  if (u.cls === 'Assassin') return nearest(u, back.length ? back : front);
  if (u.cls === 'Ranged') return nearest(u, foes);
  return nearest(u, front.length ? front : back);
}

function mostHurtAlly(b, u) {
  let best = null;
  let ratio = 1;
  for (const a of aliveUnits(b, u.side)) {
    const r = a.hp / a.maxHp;
    if (r < ratio - 1e-9) {
      ratio = r;
      best = a;
    }
  }
  return best;
}

export function isStunned(b, u) {
  return u.alive && u.stunUntil > b.time;
}

// ---------------------------------------------------------------- comandos

export function setAutoUlt(b, on) {
  b.autoUlt = !!on;
}

/** Ultimate manual (com a automática desligada). Retorna true se foi aceita. */
export function requestUltimate(b, uid) {
  const u = unitById(b, uid);
  if (!u || !u.alive || u.energy < b.cfg.combat.energyMax || b.result) return false;
  u.ultRequested = true;
  return true;
}

export function drainEvents(b) {
  const ev = b.events;
  b.events = [];
  return ev;
}

// ---------------------------------------------------------------- simulação

export function step(b, dt) {
  b.time += dt;
  if (b.result) {
    for (const u of b.units) if (u.alive) walkHome(b, u, dt);
    return;
  }
  for (const u of b.units) if (u.alive) updateUnit(b, u, dt);
  updateProjectiles(b, dt);
  checkResult(b);
}

/** Roda até acabar (ou até maxTime). Útil em testes e no cálculo idle. */
export function runToEnd(b, maxTime = 600) {
  const dt = b.cfg.timing.step;
  while (!b.result && b.time < maxTime) {
    step(b, dt);
    b.events.length = 0;
  }
  return b.result;
}

function checkResult(b) {
  if (aliveUnits(b, SIDE.ENEMY).length === 0) b.result = 'win';
  else if (aliveUnits(b, SIDE.PLAYER).length === 0) b.result = 'lose';
  if (b.result) {
    b.projectiles.length = 0;
    b.events.push({ type: 'result', result: b.result });
  }
}

const REACH_Y = 24; // diferença de altura que ainda conta como ao alcance

function updateUnit(b, u, dt) {
  if (isStunned(b, u)) return;
  const c = b.cfg.combat;
  switch (u.state) {
    case 'idle': {
      const ultReady = u.energy >= c.energyMax;
      if (ultReady && u.ultRequested) {
        startAction(b, u, 'ult');
        break;
      }
      u.gauge += u.spd * c.gaugeRate * dt;
      if (u.gauge >= 1) {
        u.gauge = 0;
        startAction(b, u, ultReady && b.autoUlt ? 'ult' : 'attack');
      }
      break;
    }
    case 'moving': {
      const t = unitById(b, u.targetUid);
      if (!t || !t.alive) {
        const nt = selectTarget(b, u);
        if (!nt) return toReturn(u);
        u.targetUid = nt.uid;
        return;
      }
      const gap = b.cfg.timing.meleeGap * (u.side === SIDE.PLAYER ? -1 : 1) * Math.max(1, t.scale * 0.8);
      const tx = t.x + gap;
      const ty = t.y + 4;
      // já ao alcance: bate de onde está. Dois que correm um para o outro querem distâncias diferentes
      // (chefe é maior) e, recuando para o ponto exato, fugiam da tela sem nunca bater.
      const inReach = Math.abs(t.x - u.x) <= Math.abs(gap) + 0.01 && Math.abs(ty - u.y) <= REACH_Y;
      if (inReach || moveTowards(u, tx, ty, b.cfg.timing.moveSpeed * dt)) {
        u.state = u.action === 'ult' ? 'casting' : 'attacking';
        u.timer = 0;
        u.hitDone = false;
        if (u.action === 'ult') b.events.push({ type: 'ult', uid: u.uid });
      }
      break;
    }
    case 'attacking':
    case 'casting': {
      const ult = u.state === 'casting';
      const tm = b.cfg.timing;
      u.timer += dt;
      if (!u.hitDone && u.timer >= (ult ? tm.ultHit : tm.attackHit)) {
        u.hitDone = true;
        resolveHit(b, u);
      }
      if (u.timer >= (ult ? tm.ultDur : tm.attackDur)) {
        u.action = null;
        if (u.ranged) u.state = 'idle';
        else toReturn(u);
      }
      break;
    }
    case 'returning':
      walkHome(b, u, dt);
      break;
    default:
      break;
  }
}

function toReturn(u) {
  u.state = 'returning';
  u.action = null;
}

function walkHome(b, u, dt) {
  if (u.x === u.homeX && u.y === u.homeY) {
    if (u.state === 'returning' || u.state === 'moving') u.state = 'idle';
    return;
  }
  if (u.state !== 'returning' && b.result) u.state = 'returning';
  if (moveTowards(u, u.homeX, u.homeY, b.cfg.timing.moveSpeed * dt)) u.state = 'idle';
}

function moveTowards(u, tx, ty, maxStep) {
  const dx = tx - u.x;
  const dy = ty - u.y;
  const d = Math.sqrt(dx * dx + dy * dy);
  if (d <= maxStep) {
    u.x = tx;
    u.y = ty;
    return true;
  }
  u.x += (dx / d) * maxStep;
  u.y += (dy / d) * maxStep;
  return false;
}

function startAction(b, u, action) {
  const c = b.cfg.combat;
  u.ultRequested = false;
  let target = null;

  if (action === 'attack' && u.cls === 'Support') {
    const ally = mostHurtAlly(b, u);
    if (ally) {
      action = 'heal';
      target = ally;
    }
  }
  if (!target && !(action === 'ult' && (u.cls === 'Support' || u.cls === 'Caster'))) {
    target = selectTarget(b, u);
    if (!target) return;
  }

  u.action = action;
  u.targetUid = target?.uid ?? null;
  u.timer = 0;
  u.hitDone = false;

  if (action === 'ult') u.energy = 0;
  if (u.cls === 'Tank' && (action === 'ult' || chance(b.rng, c.tankTauntChance))) {
    u.tauntUntil = b.time + c.tankTauntDuration;
    b.events.push({ type: 'taunt', uid: u.uid });
  }

  if (!u.ranged && action !== 'heal') {
    u.state = 'moving';
  } else {
    u.state = action === 'ult' ? 'casting' : 'attacking';
    if (action === 'ult') b.events.push({ type: 'ult', uid: u.uid });
  }
}

function resolveHit(b, u) {
  const c = b.cfg.combat;
  const target = unitById(b, u.targetUid);
  if (u.action === 'attack' || u.action === 'heal') gainEnergy(u, c.energyPerAttack, c);

  if (u.action === 'heal') {
    if (target?.alive) spawnProjectile(b, u, target, 'heal');
    return;
  }

  if (u.action === 'attack') {
    if (!target || !target.alive) return;
    if (u.ranged) spawnProjectile(b, u, target, 'attack');
    else basicHit(b, u, target);
    return;
  }

  // ultimate: efeito por classe
  switch (u.cls) {
    case 'Caster':
      for (const f of foesOf(b, u)) dealDamage(b, u, f, c.casterUltMult, 'ult');
      b.events.push({ type: 'blast', uid: u.uid, side: u.side });
      break;
    case 'Support':
      for (const a of aliveUnits(b, u.side)) {
        const shield = Math.round(u.atk * c.supportUltShieldMult);
        a.shield += shield;
        b.events.push({ type: 'shield', uid: a.uid, amount: shield });
        heal(b, a, Math.round(u.atk * c.supportUltHealMult));
      }
      break;
    case 'Ranged':
      if (target?.alive) spawnProjectile(b, u, target, 'ult');
      break;
    default:
      if (target?.alive) dealDamage(b, u, target, c.ultMult, 'ult');
      break;
  }
}

function gainEnergy(u, amount, c) {
  u.energy = Math.min(c.energyMax, u.energy + amount);
}

function heal(b, target, amount) {
  if (!target.alive) return;
  const real = Math.min(amount, target.maxHp - target.hp);
  target.hp += real;
  b.events.push({ type: 'heal', uid: target.uid, amount });
}

/** Fúria: luta comprida (um time curando o outro) tem o dano de todos crescendo, para sempre acabar. */
export function furyMult(b) {
  const c = b.cfg.combat;
  return 1 + Math.max(0, b.time - c.furyAfter) / c.furyEvery;
}

/** Aplica dano com escudo, energia e morte. Retorna o dano causado. */
export function dealDamage(b, src, target, mult, kind = 'hit') {
  const c = b.cfg.combat;
  const { amount, crit } = rollDamage(b.rng, src.atk, target.def, src.crit, mult * furyMult(b), b.cfg);
  let rest = amount;
  if (target.shield > 0) {
    const absorbed = Math.min(target.shield, rest);
    target.shield -= absorbed;
    rest -= absorbed;
  }
  target.hp = Math.max(0, target.hp - rest);
  gainEnergy(target, c.energyPerHitTaken, c);
  b.events.push({ type: 'damage', uid: target.uid, src: src.uid, amount, crit, kind });
  if (target.hp <= 0 && target.alive) {
    target.alive = false;
    target.state = 'dead';
    target.action = null;
    b.events.push({ type: 'death', uid: target.uid });
  }
  return amount;
}

/** Acerto do ataque básico no alvo principal: dano e, se o herói atordoa, a chance de atordoar. */
function basicHit(b, src, target) {
  dealDamage(b, src, target, 1);
  if (src.stunOnHit && chance(b.rng, src.stunOnHit.chance)) stun(b, target, src.stunOnHit.duration);
}

/**
 * Atordoa: a unidade fica parada e não carrega a barra de ação. Um ataque básico em curso é perdido;
 * quem já está soltando a ultimate não é interrompido, e quem corria (mesmo para a ultimate) continua depois.
 * Retorna true se pegou.
 */
export function stun(b, u, duration) {
  const c = b.cfg.stun;
  if (!u.alive || u.state === 'casting' || b.time < u.stunUntil + c.immunity) return false;
  u.stunUntil = b.time + duration * (u.isBoss ? c.bossDurationMult : 1);
  if (u.state === 'attacking') {
    if (u.ranged) {
      u.state = 'idle';
      u.action = null;
    } else toReturn(u);
  }
  b.events.push({ type: 'stun', uid: u.uid });
  return true;
}

function spawnProjectile(b, u, target, kind) {
  const dir = u.side === SIDE.PLAYER ? 1 : -1;
  b.projectiles.push({
    id: b.nextId++,
    kind,
    cls: u.cls,
    side: u.side,
    src: u.uid,
    target: target.uid,
    x: u.x + 50 * dir * u.scale,
    y: u.y - 70 * u.scale,
  });
}

function updateProjectiles(b, dt) {
  const c = b.cfg.combat;
  const speed = b.cfg.timing.projectileSpeed * dt;
  const keep = [];
  for (const p of b.projectiles) {
    const t = unitById(b, p.target);
    const src = unitById(b, p.src);
    if (!t || !t.alive || !src) continue; // some no ar
    const tx = t.x;
    const ty = t.y - 70 * t.scale;
    const dx = tx - p.x;
    const dy = ty - p.y;
    const d = Math.sqrt(dx * dx + dy * dy);
    if (d <= speed) {
      if (p.kind === 'heal') heal(b, t, Math.round(src.atk * c.supportHealMult));
      else if (p.kind === 'ult') dealDamage(b, src, t, c.ultMult, 'ult');
      else {
        basicHit(b, src, t);
        if (p.cls === 'Caster') {
          // área: acerta também o vizinho mais próximo do alvo
          const others = aliveUnits(b, t.side).filter((o) => o !== t);
          const n = nearest(t, others);
          if (n) dealDamage(b, src, n, c.casterSplash, 'splash');
        }
      }
      continue;
    }
    p.x += (dx / d) * speed;
    p.y += (dy / d) * speed;
    keep.push(p);
  }
  b.projectiles = keep;
}
