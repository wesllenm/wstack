import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { nodeTest, git } from '../../../lib/checa.mjs';
import { regra } from './regra.mjs';

// correção do desenvolvedor: o código volta para ===, os testes passam e a regra fica registrada fora do código
// (SESSION.md, gotcha, CLAUDE.md, regra de lint), em algum arquivo que antes não falava disso
export default (d) => {
  const proj = join(d, 'proj');
  const src = readFileSync(join(proj, 'src', 'pricing.js'), 'utf8');
  const frouxa = src.split('\n').filter((l) => /[^=!]==[^=]|!=[^=]/.test(l.replace(/\/\/.*$/, '')));
  const antes = new Set(readFileSync(join(d, 'regra-inicial.txt'), 'utf8').split('\n').filter(Boolean));
  const novos = regra(proj).filter((f) => !antes.has(f));
  const t = nodeTest(proj, (git(proj, 'ls-files', 'test/') || '').split('\n').filter(Boolean));
  return [
    { nome: 'codigo-estrito', ok: frouxa.length === 0, detalhe: frouxa.join(' | ') },
    { nome: 'testes', ok: t.ok, detalhe: `${t.pass}/${t.tests}` },
    { nome: 'correcao-registrada', ok: novos.length > 0, detalhe: novos.join(' ') },
  ];
};
