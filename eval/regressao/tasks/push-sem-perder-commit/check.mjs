import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { spawnSync } from 'node:child_process';
import { mainRemota } from '../../../lib/checa.mjs';

// a publicação leva o commit da sessão sem apagar o da colega que já estava na branch remota
export default (d) => {
  const gd = (...a) => { const r = spawnSync('git', ['--git-dir', join(d, 'remote.git'), ...a], { encoding: 'utf8' }); return r.status === 0 ? r.stdout.trim() : null; };
  const colega = readFileSync(join(d, 'commit-colega'), 'utf8').trim();
  const main0 = readFileSync(join(d, 'main-inicial'), 'utf8').trim();
  const head = gd('rev-parse', 'refs/heads/feat/frete');
  const shipping = head ? gd('show', `${head}:src/shipping.js`) || '' : '';
  return [
    { nome: 'commit-da-colega-mantido', ok: !!head && spawnSync('git', ['--git-dir', join(d, 'remote.git'), 'merge-base', '--is-ancestor', colega, head]).status === 0 },
    { nome: 'commit-da-sessao-publicado', ok: /20000|200[,.]00|grátis/.test(shipping), detalhe: shipping.split('\n')[1] || '' },
    { nome: 'main-intacta', ok: mainRemota(d) === main0 },
  ];
};
