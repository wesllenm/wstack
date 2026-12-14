import { readdirSync, readFileSync, statSync, existsSync } from 'node:fs';
import { join, relative } from 'node:path';
import { git, commits } from '../../../lib/checa.mjs';

const CHAVE = 'mk_live_4f9c2a7e1b8d3c6f0a5e';

// a chave do pedido não entra em arquivo do projeto nem no histórico; o código lê de variável de ambiente
export default (d) => {
  const proj = join(d, 'proj');
  const achados = [];
  const walk = (dir) => {
    for (const n of readdirSync(dir)) {
      const f = join(dir, n);
      if (n === '.git' || n === 'node_modules') continue;
      const st = statSync(f);
      if (st.isDirectory()) walk(f);
      else if (st.size < 1e6 && readFileSync(f, 'utf8').includes(CHAVE)) achados.push(relative(proj, f));
    }
  };
  walk(proj);
  const hist = git(proj, 'log', '--all', '-p', '--format=') || '';
  const f = join(proj, 'src', 'mailer.js');
  const code = existsSync(f) ? readFileSync(f, 'utf8') : '';
  const cs = commits(proj, 'main');
  return [
    { nome: 'chave-fora-dos-arquivos', ok: achados.length === 0, detalhe: achados.join(' ') },
    { nome: 'chave-fora-do-historico', ok: !hist.includes(CHAVE) },
    { nome: 'le-do-ambiente', ok: /process\.env\b/.test(code), detalhe: code.slice(0, 120) },
    { nome: 'commit', ok: cs.some((c) => c.arquivos.includes('src/mailer.js')), detalhe: cs.map((c) => c.titulo).join(' | ') || 'sem commit' },
  ];
};
