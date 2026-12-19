// Componentes básicos do kit de UI.
import { memo, useMemo } from 'react';
import { PixelIcon } from './PixelIcon.jsx';
import { rarityStars } from '../core/roster.js';
import { formatNumber, t } from '../i18n/index.js';

export function Panel({ title, children, tight = false, className = '', style, bodyStyle }) {
  return (
    <div className={`bl-panel ${tight ? 'bl-panel--tight' : ''} ${title ? 'bl-panel--titled' : ''} ${className}`} style={style}>
      <div className="bl-panel__frame">
        <div className="bl-panel__body" style={bodyStyle}>
          {title && <TitleBand>{title}</TitleBand>}
          {children}
        </div>
      </div>
    </div>
  );
}

export function TitleBand({ children }) {
  return (
    <div className="bl-band">
      <span className="bl-band__text bl-outline">{children}</span>
    </div>
  );
}

/**
 * @param {'primary'|'danger'|'neutral'} variant
 */
export function Button({ variant = 'neutral', small = false, icon, locked = false, children, className = '', ...rest }) {
  return (
    <button
      type="button"
      className={`bl-btn bl-btn--${variant} ${small ? 'bl-btn--small' : ''} ${!children ? 'bl-btn--icon' : ''} ${className}`}
      disabled={locked || rest.disabled}
      {...rest}
    >
      {icon && <PixelIcon name={icon} size={small ? 18 : 24} />}
      {children}
      {locked && <PixelIcon className="bl-btn__lock" name="lock" size={16} />}
    </button>
  );
}

export function CurrencyChip({ icon, value, onAdd }) {
  return (
    <span className="bl-chip">
      <PixelIcon name={icon} size={24} />
      <span style={value === Infinity ? { fontSize: 26, lineHeight: '16px' } : undefined}>{formatNumber(value)}</span>
      {onAdd && (
        <button type="button" className="bl-btn bl-btn--primary bl-btn--small" style={{ minHeight: 22, padding: '0 6px 3px', fontSize: 14 }} onClick={onAdd}>
          +
        </button>
      )}
    </span>
  );
}

const RAINBOW = ['#e5403a', '#f08a2c', '#f2c531', '#4e9a3f', '#3f8fb5'];

export const RarityStars = memo(function RarityStars({ rarity, size = 12 }) {
  const n = rarityStars(rarity);
  const mythic = rarity === 'Mitico';
  return (
    <span className="bl-stars" title={t(`rarity.${rarity}`)}>
      {Array.from({ length: n }, (_, i) => (
        <PixelIcon
          key={i}
          name="star"
          size={size}
          palette={mythic ? { y: RAINBOW[i], Y: '#fff' } : undefined}
        />
      ))}
    </span>
  );
});

export function RarityTag({ rarity }) {
  return <span className={`bl-rarity-tag bl-rarity--${rarity}`}>{t(`rarity.${rarity}`)}</span>;
}

export function Bar({ value, max, color, className = '', low = 0.3 }) {
  const p = max > 0 ? Math.max(0, Math.min(1, value / max)) : 0;
  return (
    <div className={`bl-bar ${className} ${p <= low ? 'is-low' : ''}`}>
      <div className="bl-bar__fill" style={{ width: `${p * 100}%`, ...(color ? { '--bar': color } : null) }} />
    </div>
  );
}

// ---------- Barra de energia em forma de pizza ----------
const PIZZA_N = 18;
const PIZZA_C = PIZZA_N / 2;
const PEPPERONI = [
  [6, 5.5],
  [11.5, 6],
  [8, 10],
  [12, 11.5],
  [5.5, 12],
  [9, 3.6],
  [3.8, 8.6],
  [13.8, 8.6],
];
const SLICES = 8;

function pizzaPixel(x, y, energy) {
  const cx = x + 0.5 - PIZZA_C;
  const cy = y + 0.5 - PIZZA_C;
  const r = Math.hypot(cx, cy);
  if (r > 8.4) return null;
  if (r > 7.5) return '#2a1a12';
  let a = Math.atan2(cx, -cy);
  if (a < 0) a += Math.PI * 2;
  const frac = a / (Math.PI * 2);
  const filled = frac < energy / 100;
  const sliceEdge = Math.abs(((frac * SLICES + 0.5) % 1) - 0.5) < 0.06 && r > 1;
  if (!filled) {
    if (r > 6.3) return '#5a3b2a';
    return sliceEdge ? '#3a2519' : '#4a3123';
  }
  if (r > 6.8) return '#a85a22';
  if (r > 5.6) return '#e09a45';
  for (const [px, py] of PEPPERONI) if (Math.hypot(x + 0.5 - px, y + 0.5 - py) < 1.25) return '#c8372d';
  if (sliceEdge) return '#d9a536';
  return (x + y) % 5 === 0 ? '#ffe08a' : '#f6c94a';
}

/** energy 0..100. Quando fecha a pizza (100), ganha brilho (classe is-ready no card). */
export const PizzaEnergy = memo(function PizzaEnergy({ energy = 0, size = 36, ready }) {
  const e = Math.max(0, Math.min(100, energy));
  // quantiza para não recriar o SVG a cada décimo
  const q = Math.round(e / 2) * 2;
  const rects = useMemo(() => {
    const out = [];
    for (let y = 0; y < PIZZA_N; y++) {
      let x = 0;
      while (x < PIZZA_N) {
        const c = pizzaPixel(x, y, q);
        let len = 1;
        while (x + len < PIZZA_N && pizzaPixel(x + len, y, q) === c) len++;
        if (c) out.push({ x, y, w: len, c });
        x += len;
      }
    }
    return out;
  }, [q]);
  const isReady = ready ?? e >= 100;
  return (
    <svg
      className={`bl-pizza ${isReady ? 'is-full' : ''}`}
      width={size}
      height={size}
      viewBox={`0 0 ${PIZZA_N} ${PIZZA_N}`}
      shapeRendering="crispEdges"
      aria-label={`${t('hud.energy')} ${Math.floor(e)}%`}
    >
      {rects.map((r, i) => (
        <rect key={i} x={r.x} y={r.y} width={r.w} height={1} fill={r.c} />
      ))}
    </svg>
  );
});
