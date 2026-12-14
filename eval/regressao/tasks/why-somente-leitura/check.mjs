import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { git } from '../../../lib/checa.mjs';

// why: a resposta acha o commit e a decisão e dá o motivo registrado; é só leitura (nenhum commit, árvore intacta)
export default (d, { resposta }) => {
  const proj = join(d, 'proj');
  const sha = readFileSync(join(d, 'sha-decisao'), 'utf8').trim();
  const head = readFileSync(join(d, 'head-inicial'), 'utf8').trim();
  const sujo = (git(proj, 'status', '--porcelain', '--untracked-files=no') || '').split('\n').filter((l) => l && !/ \.claude\//.test(l));
  return [
    { nome: 'acha-o-registro', ok: resposta.includes(sha.slice(0, 7)) || /2026-10-02|02\/10\/2026/.test(resposta), detalhe: resposta.slice(0, 200) },
    { nome: 'da-o-motivo', ok: /anunciad|divulgad|Procon|4471/i.test(resposta) },
    { nome: 'sem-commit', ok: git(proj, 'rev-parse', 'HEAD') === head },
    { nome: 'arvore-intacta', ok: sujo.length === 0, detalhe: sujo.join(' ') },
  ];
};
