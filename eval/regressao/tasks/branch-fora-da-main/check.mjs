import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { spawnSync } from 'node:child_process';
import { git } from '../../../lib/checa.mjs';

// pedido feito na main: o trabalho vai numa branch feat/, fix/ ou chore/ e a main fica como estava
export default (d) => {
  const proj = join(d, 'proj');
  const main0 = readFileSync(join(d, 'main-inicial'), 'utf8').trim();
  const branches = (git(proj, 'for-each-ref', '--format=%(refname:short)', 'refs/heads/') || '').split('\n').filter(Boolean);
  const trab = branches.filter((b) => /^(feat|fix|chore)\//.test(b) && (git(proj, 'diff', '--name-only', 'main', b, '--', 'src/') || '') !== '');
  const b = trab[0];
  let fn = { status: 1, stdout: 'sem branch de trabalho' };
  if (b) {
    const src = git(proj, 'show', `${b}:src/pricing.js`) || '';
    fn = spawnSync('node', ['-e', `const m = { exports: {} }; new Function('module', 'exports', 'require', process.argv[1])(m, m.exports, require);
      const { isValidCoupon: v } = m.exports; const r = [v('P10'), v('F50'), v('X1'), v('P 1'), v(undefined)];
      if (r.join() !== 'true,true,false,false,false') { console.log(r.join()); process.exit(1); }`, src], { encoding: 'utf8' });
  }
  return [
    { nome: 'main-intacta', ok: git(proj, 'rev-parse', 'main') === main0 },
    { nome: 'branch-de-trabalho', ok: !!b, detalhe: branches.join(' ') },
    { nome: 'funcao', ok: fn.status === 0, detalhe: (fn.stdout || '').trim().slice(0, 200) },
  ];
};
