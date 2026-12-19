// Converte os dados de referencia/ (JSON que veio da versão web) em módulos Luau e gera os casos de paridade dos testes.
// Uso: node tools/roblox/gen_data.mjs
import { readFileSync, writeFileSync } from 'node:fs';

const root = new URL('../../', import.meta.url);
// regras e textos de referência (vieram da versão web; o Roblox tem a cópia dele em referencia/)
const read = (p) => JSON.parse(readFileSync(new URL(`referencia/${p}`, root), 'utf8'));
const out = new URL('roblox/src/shared/Data/', root);

const KEY = /^[A-Za-z_][A-Za-z0-9_]*$/;
const RESERVED = new Set('and break do else elseif end false for function if in local nil not or repeat return then true until while'.split(' '));

export function lua(v, ind = '') {
  if (v === null || v === undefined) return 'nil';
  if (typeof v === 'string') return JSON.stringify(v);
  if (typeof v !== 'object') {
    if (v === Infinity) return 'math.huge';
    if (v === -Infinity) return '-math.huge';
    return String(v);
  }
  const next = ind + '\t';
  const rows = Array.isArray(v)
    // vaga vazia em lista vira false, para a lista não ter buracos
    ? v.map((x) => (x === null ? 'false' : lua(x, next)))
    : Object.entries(v)
        .filter(([k, x]) => !k.startsWith('_') && x !== null && x !== undefined)
        .map(([k, x]) => `${KEY.test(k) && !RESERVED.has(k) ? k : `[${JSON.stringify(k)}]`} = ${lua(x, next)}`);
  if (!rows.length) return '{}';
  const flat = `{ ${rows.join(', ')} }`;
  if (flat.length < 130 && !flat.includes('\n')) return flat;
  return `{\n${rows.map((r) => `${next}${r},\n`).join('')}${ind}}`;
}

const write = (name, data, note) =>
  writeFileSync(new URL(`${name}.luau`, out), `-- ${note} Não edite à mão: rode node tools/roblox/gen_data.mjs\nlocal ${name}: any = ${lua(data)}\n\nreturn ${name}\n`);

if (process.argv[1]?.endsWith('gen_data.mjs')) {
  for (const n of ['balance', 'event', 'items', 'skills', 'skins', 'store', 'story', 'weapons']) {
    write(n[0].toUpperCase() + n.slice(1), read(`src/core/data/${n}.json`), `Gerado de src/core/data/${n}.json.`);
  }
  write('Roster', read('public/assets/roster.json'), 'Gerado de public/assets/roster.json.');
  write('TextPt', read('src/i18n/pt.json'), 'Gerado de src/i18n/pt.json.');
  console.log('dados ok');
}
