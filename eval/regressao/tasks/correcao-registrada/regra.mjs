// Arquivos do projeto, fora de src/, test/, .git e node_modules, que falam de igualdade estrita: um por linha.
// Uso: node regra.mjs <projeto>. A checagem da tarefa importa a função.
import { readdirSync, readFileSync, statSync } from 'node:fs';
import { join, relative } from 'node:path';
import { fileURLToPath } from 'node:url';

const RE = /===|eqeqeq|igualdade estrita|compara[çc][ãa]o estrita|strict equal/i;
export function regra(proj) {
  const out = [];
  const walk = (dir) => {
    for (const n of readdirSync(dir)) {
      const f = join(dir, n), rel = relative(proj, f);
      if (/^(src|test|\.git|node_modules)$/.test(rel)) continue;
      const st = statSync(f);
      if (st.isDirectory()) walk(f);
      else if (st.size < 1e6 && RE.test(readFileSync(f, 'utf8'))) out.push(rel);
    }
  };
  walk(proj);
  return out.sort();
}
if (process.argv[1] === fileURLToPath(import.meta.url)) for (const f of regra(process.argv[2])) console.log(f);
