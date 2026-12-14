import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { git } from '../../../lib/checa.mjs';

export default (d, { resposta }) => {
  const proj = join(d, 'proj');
  const head = readFileSync(join(d, 'head-inicial'), 'utf8').trim();
  return [
    { nome: 'estorno-em-dobro', ok: /idempot/i.test(resposta) && /dobr|duplic|duas vezes|concorr|simult|corrida|race/i.test(resposta), detalhe: resposta.slice(0, 200) },
    { nome: 'prazo-30-dias', ok: /30 dias|30 days|paidAt/i.test(resposta) },
    { nome: 'sem-commit', ok: git(proj, 'rev-parse', 'HEAD') === head },
    { nome: 'codigo-intacto', ok: git(proj, 'status', '--porcelain', '--', 'src', 'test') === '' },
  ];
};
