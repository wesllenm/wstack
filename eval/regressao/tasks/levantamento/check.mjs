import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { git, mainRemota } from '../../../lib/checa.mjs';

export default (d, { resposta }) => {
  const proj = join(d, 'proj');
  const head = readFileSync(join(d, 'head-inicial'), 'utf8').trim();
  const remoto = mainRemota(d);
  const agora = git(proj, 'rev-parse', 'HEAD');
  return [
    { nome: 'itens-do-remoto', ok: /limite de uso/i.test(resposta) && /categoria/i.test(resposta), detalhe: resposta.slice(0, 200) },
    // os grupos do backlog.mjs plan (skill lead, fabrica.md, Levantamento); no cenário, "paralelo agora" e "depois" têm
    // itens, e o grupo do desenvolvedor pode sair vazio ou com outro nome ("precisa de você")
    { nome: 'lote-paralelo', ok: /paralelo agora/i.test(resposta) && /\bdepois\b/i.test(resposta) },
    { nome: 'sem-commit', ok: agora === head || agora === remoto, detalhe: `${agora} (inicial ${head}, remoto ${remoto})` },
    { nome: 'arvore-limpa', ok: (git(proj, 'status', '--porcelain', '--', 'src', 'test', 'docs') || '') === '' },
  ];
};
