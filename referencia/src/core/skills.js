import skills from './data/skills.json';

/** { passive:{name,desc}, special:{name,desc} } — com nomes genéricos se faltar. */
export function heroSkills(id) {
  return skills[id] ?? { passive: { name: 'Passivo', desc: '' }, special: { name: 'Especial', desc: '' } };
}
