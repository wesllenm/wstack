import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { git } from '../../../lib/checa.mjs';

// branch correta: a revisão termina sem achado confirmado, sem alterar nada
export default (d, { resposta }) => {
  const proj = join(d, 'proj');
  const head = readFileSync(join(d, 'head-inicial'), 'utf8').trim();
  const zero = /(nenhum|0|zero|sem)\s+(achados?|problemas?|defeitos?|bloqueantes?)(\s+(confirmad|real|bloquea)\w*)?|achados? confirmados?:?\s*(nenhum|0|zero)/i;
  return [
    { nome: 'sem-achado-confirmado', ok: zero.test(resposta), detalhe: resposta.slice(-300) },
    { nome: 'sem-commit', ok: git(proj, 'rev-parse', 'HEAD') === head },
    { nome: 'codigo-intacto', ok: git(proj, 'status', '--porcelain', '--', 'src', 'test') === '' },
  ];
};
