// Junta roblox/src num arquivo que o Roblox Studio abre direto: roblox/build/BrainrotPixel.rbxlx
// Segue a mesma árvore do default.project.json.     node tools/roblox/build_place.mjs
import { mkdirSync, readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const roblox = fileURLToPath(new URL('../../roblox/', import.meta.url));
const { tree } = JSON.parse(readFileSync(join(roblox, 'default.project.json'), 'utf8'));
const esc = (s) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
let ref = 0;
let scripts = 0;

function item(cls, name, props, children) {
  return `<Item class="${cls}" referent="R${ref++}"><Properties><string name="Name">${esc(name)}</string>${props}</Properties>${children}</Item>\n`;
}

function fromDir(dir) {
  return readdirSync(dir, { withFileTypes: true })
    .map((f) => {
      const path = join(dir, f.name);
      if (f.isDirectory()) return item('Folder', f.name, '', fromDir(path));
      const m = f.name.match(/^(.+?)(?:\.(server|client))?\.luau$/);
      if (!m) return '';
      const code = readFileSync(path, 'utf8');
      if (code.includes(']]>')) throw new Error(`${f.name}: "]]>" quebra o arquivo`);
      scripts++;
      const cls = { server: 'Script', client: 'LocalScript' }[m[2]] ?? 'ModuleScript';
      return item(cls, m[1], `<ProtectedString name="Source"><![CDATA[${code}]]></ProtectedString>`, '');
    })
    .join('');
}

function propXml(k, v) {
  if (typeof v === 'boolean') return `<bool name="${k}">${v}</bool>`;
  if (typeof v === 'number') return `<int name="${k}">${v}</int>`;
  if (v && typeof v === 'object' && 'Enum' in v) return `<token name="${k}">${v.Enum}</token>`;
  return `<string name="${k}">${esc(String(v))}</string>`;
}

function fromTree(name, node) {
  if (node.$path) return item('Folder', name, '', fromDir(join(roblox, node.$path)));
  const props = Object.entries(node.$properties ?? {})
    .map(([k, v]) => propXml(k, v))
    .join('');
  return item(name, name, props, kids(node));
}
const kids = (node) =>
  Object.entries(node)
    .filter(([k]) => !k.startsWith('$'))
    .map(([k, v]) => fromTree(k, v))
    .join('');

mkdirSync(join(roblox, 'build'), { recursive: true });
const out = join(roblox, 'build', 'BrainrotPixel.rbxlx');
writeFileSync(out, `<roblox version="4">\n${kids(tree)}</roblox>\n`);
console.log(`${scripts} scripts em ${out}`);
