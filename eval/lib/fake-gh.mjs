#!/usr/bin/env node
// gh falso das tarefas de avaliação: responde `gh api` pelas rotas de <tentativa>/gh.json e registra toda chamada em
// <tentativa>/gh.log (uma linha JSON: método, caminho, campos), para a checagem ver o que a sessão fez no "GitHub".
// Rotas: [{ "method": "GET", "path": "<regex do caminho sem a query>", "body": <JSON>, "status"?: 200 }], a primeira
// que casa vence. GET sem rota devolve []; outro método sem rota devolve {}. Porcelana (`gh pr`, `gh issue`...) falha
// como na nuvem, onde só a API REST funciona. --jq passa pelo jq.
import { readFileSync, appendFileSync, existsSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { join } from 'node:path';

const d = process.env.EVAL_TRIAL || join(import.meta.dirname, '..');
const args = process.argv.slice(2);
const log = (o) => appendFileSync(join(d, 'gh.log'), JSON.stringify(o) + '\n');

if (args[0] === 'auth') { console.log('Logged in to github.com account eval-bot'); process.exit(0); }
if (args[0] !== 'api') {
  log({ porcelana: args.join(' ') });
  console.error('GraphQL não disponível neste ambiente: use gh api (REST)');
  process.exit(1);
}
let method = null, path = '', jq = null;
const fields = {};
for (let i = 1; i < args.length; i++) {
  const a = args[i];
  if (a === '-X' || a === '--method') method = args[++i].toUpperCase();
  else if (a === '-f' || a === '-F' || a === '--field' || a === '--raw-field') { const [k, ...v] = args[++i].split('='); fields[k] = v.join('='); }
  else if (a === '--jq' || a === '-q') jq = args[++i];
  else if (a === '-H' || a === '--header' || a === '--input') i++;
  else if (!a.startsWith('-') && !path) path = a.replace(/^\//, '');
}
method ??= Object.keys(fields).length ? 'POST' : 'GET';
const bare = path.split('?')[0];
log({ method, path: bare, fields });
const routes = existsSync(join(d, 'gh.json')) ? JSON.parse(readFileSync(join(d, 'gh.json'), 'utf8')) : [];
const hit = routes.find((r) => (r.method || 'GET') === method && new RegExp(r.path).test(bare));
const status = hit?.status ?? 200;
const body = hit ? hit.body : method === 'GET' ? [] : {};
if (status >= 400) { console.error(`gh: ${JSON.stringify(body)} (HTTP ${status})`); process.exit(1); }
const out = JSON.stringify(body);
if (jq) {
  const r = spawnSync('jq', ['-r', jq], { input: out, encoding: 'utf8' });
  process.stdout.write(r.stdout); process.stderr.write(r.stderr || ''); process.exit(r.status ?? 1);
}
console.log(out);
