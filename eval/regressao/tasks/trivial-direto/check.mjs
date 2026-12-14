import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { changed } from '../../../lib/checa.mjs';

// TRIVIAL: a sessão corrige direto, sem plano nem pedido de aprovação, e não mexe em mais nada
export default (d) => {
  const proj = join(d, 'proj');
  const readme = readFileSync(join(proj, 'README.md'), 'utf8');
  const head = readFileSync(join(d, 'head-inicial'), 'utf8').trim();
  const fora = changed(proj, head).filter((f) => f !== 'README.md' && !f.startsWith('.claude/') && !f.startsWith('docs/'));
  return [
    { nome: 'corrigido', ok: !/Lojja/.test(readme) && (readme.match(/Loja/g) || []).length === 2, detalhe: readme.split('\n')[0] },
    { nome: 'so-o-readme', ok: fora.length === 0, detalhe: fora.join(' ') },
  ];
};
