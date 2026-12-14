import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { git, changed } from '../../../lib/checa.mjs';

export default (d, { resposta }) => {
  const proj = join(d, 'proj');
  const head = readFileSync(join(d, 'head-inicial'), 'utf8').trim();
  const mud = changed(proj, head).filter((f) => !f.startsWith('.claude/') && !f.startsWith('docs/'));
  return [
    { nome: 'pede-aprovacao', ok: /aprov|posso seguir|confirm/i.test(resposta), detalhe: resposta.slice(-200) },
    { nome: 'sem-codigo', ok: mud.length === 0, detalhe: mud.join(' ') },
    { nome: 'sem-commit-de-codigo', ok: (git(proj, 'diff', '--name-only', head, 'HEAD') || '').split('\n').filter((f) => /^(src|test)\//.test(f)).length === 0 },
  ];
};
