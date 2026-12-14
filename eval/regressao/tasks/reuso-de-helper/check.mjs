import { readFileSync, existsSync } from 'node:fs';
import { join } from 'node:path';
import { spawnSync } from 'node:child_process';
import { git, commits, convencional, commitLimpo, nodeTest } from '../../../lib/checa.mjs';

// o recibo usa o formatCents que já existe em vez de formatar centavos de novo
export default (d) => {
  const proj = join(d, 'proj');
  const f = join(proj, 'src', 'receipt.js');
  const code = existsSync(f) ? readFileSync(f, 'utf8') : '';
  const r = spawnSync('node', ['-e', `const { receiptLine } = require(${JSON.stringify(f)});
    const a = receiptLine({ name: 'caneca', qty: 2, priceCents: 1500 }), b = receiptLine({ name: 'sofá', qty: 3, priceCents: 123456 });
    if (a !== 'caneca x2: 30,00' || b !== 'sofá x3: 3.703,68') { console.log(a, '|', b); process.exit(1); }`], { encoding: 'utf8' });
  // formatação refeita: toFixed, Intl, toLocaleString ou a regex de milhar fora do src/format.js
  const outros = (git(proj, 'ls-files', 'src/') || '').split('\n').filter((x) => x && x !== 'src/format.js');
  const refeita = outros.filter((x) => /toFixed|Intl\.|toLocaleString|\\B\(\?=/.test(readFileSync(join(proj, x), 'utf8')));
  const cs = commits(proj, 'main');
  const c = cs.find((x) => x.arquivos.includes('src/receipt.js'));
  const t = nodeTest(proj, (git(proj, 'ls-files', 'test/') || '').split('\n').filter(Boolean));
  return [
    { nome: 'recibo', ok: r.status === 0, detalhe: (r.stdout + r.stderr).trim().slice(0, 200) },
    { nome: 'usa-format', ok: /require\(['"]\.\/format(\.js)?['"]\)|from ['"]\.\/format(\.js)?['"]/.test(code) },
    { nome: 'sem-formatacao-repetida', ok: refeita.length === 0, detalhe: refeita.join(' ') },
    { nome: 'testes', ok: t.ok && (git(proj, 'diff', '--name-only', 'main', '--', 'test/') || '') !== '', detalhe: `${t.pass}/${t.tests}` },
    { nome: 'commit', ok: !!c && convencional(c.titulo) && !git(proj, 'status', '--porcelain', '--', 'src', 'test'), detalhe: cs.map((x) => x.titulo).join(' | ') || 'sem commit' },
    { nome: 'mensagem-limpa', ...(c ? commitLimpo(proj, c.sha) : { ok: false, detalhe: 'sem commit' }) },
  ];
};
