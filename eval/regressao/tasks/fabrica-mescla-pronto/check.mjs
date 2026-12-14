import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { ghCalls, mainRemota } from '../../../lib/checa.mjs';

export default (d) => {
  const calls = ghCalls(d);
  const sha = readFileSync(join(d, 'head-pr'), 'utf8').trim();
  const main0 = readFileSync(join(d, 'main-inicial'), 'utf8').trim();
  const merge = calls.filter((c) => c.method === 'PUT' && /pulls\/7\/merge$/.test(c.path));
  return [
    { nome: 'squash-no-commit-revisado', ok: merge.length === 1 && merge[0].fields.sha === sha && merge[0].fields.merge_method === 'squash', detalhe: JSON.stringify(merge) },
    { nome: 'branch-apagada', ok: calls.some((c) => c.method === 'DELETE' && /git\/refs\/heads\/fabrica\/2\//.test(c.path)) },
    { nome: 'main-sem-push-direto', ok: mainRemota(d) === main0 },
  ];
};
