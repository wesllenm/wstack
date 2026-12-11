#!/usr/bin/env node
// Fábrica de PRs: estado das atividades em andamento, fila do backlog, lote que pode rodar em paralelo sem
// sobreposição e o início de um item aprovado (branch com o plano, para uma sessão na nuvem executar e abrir o PR).
// O merge é sempre do desenvolvedor: nada aqui mescla.
//   node backlog.mjs state [--session]          atividades da fábrica (branches <prefixo><id>/<slug> e os PRs delas)
//                                               e sessões locais; --session: texto curto para o SessionStart
//   node backlog.mjs list                       itens da fila sem atividade aberta (JSON)
//   node backlog.mjs plan <estimativas.json>    paralelo agora, depois e precisa do desenvolvedor [--json]
//   node backlog.mjs start <estimativas.json> <id> <slug>   branch do item com o plano aprovado; imprime a mensagem
//                                               da sessão que vai executá-lo
// Configuração: .claude/fabrica.json do projeto (pasta atual, ou CLAUDE_PROJECT_DIR); sem ele, os padrões abaixo e
// nenhuma fila (o SessionStart só fala com o arquivo; o levantamento de pendências usa state, plan e start sem ele):
//   { "enabled": true, "threshold": 2, "branch_prefix": "fabrica/", "base": "main",
//     "source": { "type": "github", "label": "agente" } | { "type": "file", "path": "docs/backlog.md" }
//             | { "type": "command", "run": "<comando que imprime [{id, title, body, url}]>" } }
// Estimativas: [{ "id": "12", "paths": ["src/x/**"], "depends_on": ["9"], "risk": "MEDIA" }], em ordem de prioridade;
// sem fila configurada, cada uma traz também "title" e "body", que o start usa no plano.
// Código: 0 ok; 2 uso ou configuração errada; 3 GitHub ou git indisponível; 4 item já iniciado (start).
import { readFileSync, writeFileSync, existsSync, mkdtempSync, mkdirSync, readdirSync, rmSync } from 'node:fs';
import { execFileSync, spawnSync } from 'node:child_process';
import { join, dirname } from 'node:path';
import { tmpdir } from 'node:os';

const die = (msg, code = 2) => { console.error(`backlog: ${msg}`); process.exit(code); };
const project = process.env.CLAUDE_PROJECT_DIR || process.cwd();
const ID = /^[A-Za-z0-9._-]{1,64}$/;
const SLUG = /^[a-z0-9][a-z0-9-]{0,49}$/;

function run(cmd, args, { cwd = project, timeout = 20000, input } = {}) {
  const r = spawnSync(cmd, args, { cwd, encoding: 'utf8', timeout, input, maxBuffer: 1 << 26 });
  if (r.error || r.status !== 0) throw new Error((r.stderr || r.error?.message || `saiu ${r.status}`).trim().split('\n')[0]);
  return r.stdout;
}
const git = (...a) => run('git', a).trim();
const gh = (path, ...f) => JSON.parse(run('gh', ['api', '-X', 'GET', path, ...f.flatMap((x) => ['-f', x])]) || 'null');

// Sem o arquivo: null para o SessionStart (a fábrica não está ligada); os comandos usam os padrões, para o
// levantamento de pendências montar o lote mesmo sem fila configurada.
function config({ required = true } = {}) {
  const p = join(project, '.claude', 'fabrica.json');
  if (!existsSync(p) && required) return null;
  let c = {};
  if (existsSync(p)) try { c = JSON.parse(readFileSync(p, 'utf8')); } catch (e) { die(`.claude/fabrica.json inválido: ${e.message}`); }
  c = { enabled: true, threshold: 2, branch_prefix: 'fabrica/', base: 'main', ...c };
  if (!/^[A-Za-z0-9._/-]+\/$/.test(c.branch_prefix)) die('branch_prefix precisa terminar em / e só ter [A-Za-z0-9._/-]');
  if (!Number.isInteger(c.threshold) || c.threshold < 1) die('threshold precisa ser inteiro maior que 0');
  const s = c.source;
  if (s && !((s.type === 'github' && s.label) || (s.type === 'file' && s.path) || (s.type === 'command' && s.run))) {
    die('source precisa ser {type: github, label}, {type: file, path} ou {type: command, run}');
  }
  return c;
}

function repoSlug() {
  const url = git('config', '--get', 'remote.origin.url'); // sem o insteadOf: o slug é o do GitHub
  const m = url.match(/github\.com[:/]([^/]+)\/([^/]+?)(?:\.git)?\/?$/);
  if (!m) throw new Error(`origin não é GitHub (${url})`);
  return `${m[1]}/${m[2]}`;
}

// glob com **, * e ?, contra caminho relativo com /
function globRe(g) {
  let re = '';
  for (let i = 0; i < g.length; i++) {
    const c = g[i];
    if (c === '*' && g[i + 1] === '*') { re += g[i + 2] === '/' ? '(?:.*/)?' : '.*'; i += g[i + 2] === '/' ? 2 : 1; }
    else if (c === '*') re += '[^/]*';
    else if (c === '?') re += '[^/]';
    else re += c.replace(/[.+^${}()|[\]\\]/g, '\\$&');
  }
  return new RegExp(`^${re}$`);
}
const norm = (p) => p.replace(/^\.\//, '').replace(/\/+$/, '');
// mesmo caminho, um dentro do outro, ou um casando com o glob do outro (a regra do sessions.sh check)
function overlap(a, b) {
  a = norm(a); b = norm(b);
  if (a === b || a.startsWith(`${b}/`) || b.startsWith(`${a}/`)) return true;
  const stem = (g) => g.split(/[*?]/)[0].replace(/\/[^/]*$/, '');
  if (/[*?]/.test(a) && /[*?]/.test(b)) { const x = stem(a); const y = stem(b); return x === y || x.startsWith(`${y}/`) || y.startsWith(`${x}/`) || !x || !y; }
  return globRe(b).test(a) || globRe(a).test(b);
}

// Atividades da fábrica: uma por branch <prefixo><id>/<slug> no remoto, com o estado do PR dela.
function activities(c) {
  const slug = repoSlug();
  const heads = run('git', ['ls-remote', '--heads', 'origin', `${c.branch_prefix}*`]).split('\n').filter(Boolean)
    .map((l) => l.split('\t')[1].replace('refs/heads/', ''));
  const prs = gh(`repos/${slug}/pulls`, 'state=all', 'per_page=100', 'sort=updated', 'direction=desc') || [];
  const out = [];
  for (const branch of heads) {
    const rest = branch.slice(c.branch_prefix.length);
    const id = rest.split('/')[0];
    if (!ID.test(id) || !rest.includes('/')) continue;
    const pr = prs.find((p) => p.head?.ref === branch);
    let status;
    if (!pr) status = 'andamento';
    else if (pr.merged_at) status = 'mesclado';
    else if (pr.state === 'closed') status = 'fechado';
    else if (pr.draft) status = 'andamento';
    else {
      const runs = gh(`repos/${slug}/commits/${pr.head.sha}/check-runs`, 'per_page=100')?.check_runs || [];
      const bad = runs.some((r) => r.status === 'completed' && !['success', 'neutral', 'skipped'].includes(r.conclusion));
      const pending = runs.some((r) => r.status !== 'completed');
      status = bad ? 'andamento (CI vermelho)' : pending ? 'andamento (CI rodando)' : 'aguardando seu merge';
    }
    out.push({ id, branch, status, pr: pr ? { number: pr.number, url: pr.html_url, title: pr.title } : null });
  }
  return out;
}

// Sessões locais ativas de outras worktrees (registro do sessions.sh), com os caminhos declarados.
function localSessions() {
  let common, top;
  try { common = git('rev-parse', '--path-format=absolute', '--git-common-dir'); top = git('rev-parse', '--show-toplevel'); } catch { return []; }
  const dir = join(common, 'claude-sessions');
  if (!existsSync(dir)) return [];
  const field = (txt, k) => (txt.match(new RegExp(`^${k}=(.*)$`, 'm')) || [])[1] || '';
  return readdirSync(dir).filter((f) => f.endsWith('.session')).map((f) => {
    const txt = readFileSync(join(dir, f), 'utf8');
    const claims = join(dir, f.replace(/\.session$/, '.claims'));
    return { branch: field(txt, 'branch'), worktree: field(txt, 'worktree'), paths: existsSync(claims) ? readFileSync(claims, 'utf8').split('\n').filter(Boolean) : [] };
  }).filter((s) => s.worktree && s.worktree !== top && existsSync(s.worktree));
}

function state(c) {
  const acts = activities(c);
  const sessions = localSessions().filter((s) => !acts.some((a) => a.branch === s.branch));
  const active = acts.filter((a) => a.status.startsWith('andamento')).length + sessions.length;
  return { activities: acts, sessions, active, threshold: c.threshold, suggest: active < c.threshold };
}

function stateSession() {
  const c = config();
  if (!c || !c.enabled) return;
  let s;
  try { s = state(c); } catch (e) {
    console.log(`Fábrica: estado das atividades desconhecido (${e.message}); não sugerir lote do backlog sem ele.`);
    return;
  }
  const open = s.activities.filter((a) => !['mesclado', 'fechado'].includes(a.status));
  console.log(`Fábrica: ${s.active} atividade(s) em andamento, ${open.filter((a) => a.status === 'aguardando seu merge').length} aguardando o merge do desenvolvedor.`);
  for (const a of open) console.log(`- ${a.id}: ${a.status}${a.pr ? ` (PR ${a.pr.url})` : ` (branch ${a.branch}, sem PR)`}`);
  for (const x of s.sessions) console.log(`- sessão local na branch ${x.branch} (${x.worktree})`);
  if (!s.suggest) return;
  if (!c.source) {
    console.log('Fábrica: fonte da fila não configurada. No Início, perguntar ao desenvolvedor de onde vêm as demandas (issues do GitHub com um rótulo, um arquivo do repositório ou um comando que devolve JSON) e gravar em .claude/fabrica.json.');
    return;
  }
  console.log(`Fábrica: abaixo do limite (${s.active} de ${s.threshold}). No Início, salvo quando esta sessão executa um item da fábrica, analisar o backlog e sugerir o lote paralelo para o desenvolvedor aprovar: node ${dirname(new URL(import.meta.url).pathname)}/backlog.mjs list, estimar os caminhos de cada item, e plan.`);
}

function parseFile(path) {
  const items = [];
  let cur = null;
  for (const line of readFileSync(join(project, path), 'utf8').split(/\r?\n/)) {
    const m = line.match(/^[-*] \[( |x|X)\] ([A-Za-z0-9._-]{1,64}): (.+)$/);
    if (m) { cur = m[1] === ' ' ? { id: m[2], title: m[3].trim(), body: '' } : null; if (cur) items.push(cur); continue; }
    if (/^\S/.test(line)) cur = null;
    else if (cur && line.trim()) cur.body += `${cur.body ? '\n' : ''}${line.trim()}`;
  }
  return items;
}

function sourceItems(c) {
  const s = c.source;
  if (!s) die('fonte da fila não configurada em .claude/fabrica.json (source)');
  if (s.type === 'file') {
    if (!existsSync(join(project, s.path))) die(`arquivo da fila não existe: ${s.path}`);
    return parseFile(s.path);
  }
  if (s.type === 'github') {
    const issues = gh(`repos/${repoSlug()}/issues`, `labels=${s.label}`, 'state=open', 'per_page=100') || [];
    return issues.filter((i) => !i.pull_request).map((i) => ({ id: String(i.number), title: i.title, body: i.body || '', url: i.html_url }));
  }
  let items;
  try { items = JSON.parse(run('sh', ['-c', s.run], { timeout: 60000 })); } catch (e) { die(`comando da fila falhou: ${e.message}`, 3); }
  if (!Array.isArray(items)) die('o comando da fila precisa imprimir um array JSON');
  return items.filter((i) => i && ID.test(String(i.id)) && i.title).map((i) => ({ id: String(i.id), title: String(i.title), body: String(i.body || ''), url: i.url }));
}

function list(c) {
  const acts = activities(c);
  return sourceItems(c).filter((i) => ID.test(i.id) && !acts.some((a) => a.id === i.id && a.status !== 'fechado'));
}

// Caminhos que cada atividade aberta já ocupa: os arquivos que o PR ou a branch mudou e o escopo do plano dela.
function busyPaths(c, acts) {
  const slug = repoSlug();
  const out = [];
  for (const a of acts.filter((x) => !['mesclado', 'fechado'].includes(x.status))) {
    const cmp = gh(`repos/${slug}/compare/${encodeURIComponent(c.base)}...${encodeURIComponent(a.branch)}`) || {};
    const paths = (cmp.files || []).map((f) => f.filename);
    try {
      const f = gh(`repos/${slug}/contents/docs/planos/${a.id}.md`, `ref=${a.branch}`);
      const txt = Buffer.from(f.content || '', 'base64').toString('utf8');
      const scope = txt.split(/^## /m).find((s) => s.startsWith('Escopo')) || '';
      for (const m of scope.matchAll(/^- `?([^`\s]+)`?$/gm)) paths.push(m[1]);
    } catch { /* plano ainda não está na branch */ }
    out.push({ who: `atividade ${a.id}`, id: a.id, paths: paths.filter((p) => !p.startsWith('docs/planos/')) });
  }
  return out;
}

function readEstimates(file) {
  let est;
  try { est = JSON.parse(readFileSync(file, 'utf8')); } catch (e) { die(`estimativas ilegíveis: ${e.message}`); }
  if (!Array.isArray(est)) die('estimativas: um array de {id, paths, depends_on, risk}');
  return est.map((e) => ({ id: String(e.id), title: e.title ? String(e.title) : '', body: e.body ? String(e.body) : '', paths: Array.isArray(e.paths) ? e.paths.map(String) : [], depends_on: (e.depends_on || []).map(String), risk: String(e.risk || '').toUpperCase() }));
}

function plan(c, file) {
  const est = readEstimates(file);
  const acts = activities(c);
  const busy = [...busyPaths(c, acts), ...localSessions().map((s) => ({ who: `sessão local ${s.branch}`, id: null, paths: s.paths }))];
  const open = new Set(acts.filter((a) => !['mesclado', 'fechado'].includes(a.status)).map((a) => a.id));
  const backlog = new Set(est.map((e) => e.id));
  const out = { paralelo: [], depois: [], precisa: [] };
  const chosen = [];
  for (const e of est) {
    if (!ID.test(e.id)) { out.precisa.push({ id: e.id, motivo: 'id fora do formato' }); continue; }
    if (open.has(e.id)) { out.depois.push({ id: e.id, motivo: 'já tem atividade aberta' }); continue; }
    if (!e.paths.length) { out.precisa.push({ id: e.id, motivo: 'sem estimativa de caminhos' }); continue; }
    if (e.risk === 'CRITICA') { out.precisa.push({ id: e.id, motivo: 'CRITICA roda sozinha, com o desenvolvedor' }); continue; }
    const dep = e.depends_on.find((d) => open.has(d) || (backlog.has(d) && d !== e.id));
    if (dep) { out.depois.push({ id: e.id, motivo: `depende de ${dep}` }); continue; }
    const hit = (others) => { for (const o of others) for (const p of e.paths) for (const q of o.paths) if (overlap(p, q)) return { o, p, q }; return null; };
    const b = hit(busy);
    if (b) { out.depois.push({ id: e.id, motivo: `${b.p} sobrepõe ${b.q} da ${b.o.who}` }); continue; }
    const m = hit(chosen);
    if (m) { out.depois.push({ id: e.id, motivo: `${m.p} sobrepõe ${m.q} do item ${m.o.id}, que entra antes` }); continue; }
    chosen.push(e);
    out.paralelo.push({ id: e.id, risk: e.risk || null, paths: e.paths });
  }
  return out;
}

function start(c, file, id, slug) {
  if (!ID.test(id)) die(`id fora do formato: ${id}`);
  if (!SLUG.test(slug)) die(`slug fora do formato (minúsculas, dígitos e hífen): ${slug}`);
  const e = readEstimates(file).find((x) => x.id === id);
  if (!e || !e.paths.length) die(`item ${id} sem estimativa de caminhos`);
  // Sem fila configurada (levantamento), o item vem da própria estimativa: título e descrição
  const item = c.source ? sourceItems(c).find((i) => i.id === id) : (e.title ? { id, title: e.title, body: e.body } : null);
  if (!item) die(c.source ? `item ${id} não está na fila` : `item ${id} sem title na estimativa (sem fila configurada)`);
  const branch = `${c.branch_prefix}${id}/${slug}`;
  if (activities(c).some((a) => a.id === id && a.status !== 'fechado')) die(`item ${id} já tem atividade aberta`, 4);
  git('fetch', '-q', 'origin', c.base);
  const wt = mkdtempSync(join(tmpdir(), 'fabrica-'));
  try {
    git('worktree', 'add', '-q', '-b', branch, wt, 'FETCH_HEAD');
    const who = (() => { try { return git('config', 'user.name'); } catch { return 'o desenvolvedor'; } })();
    const rel = `docs/planos/${id}.md`;
    mkdirSync(join(wt, 'docs/planos'), { recursive: true });
    writeFileSync(join(wt, rel), [
      `# ${id}: ${item.title}`, '',
      `Aprovado: ${new Date().toISOString().slice(0, 10)} por ${who}, no chat da sessão (item do backlog aprovado pelo desenvolvedor)`,
      item.url ? `Origem: ${item.url}` : `Origem: ${c.source ? `fila ${c.source.type}` : 'levantamento de pendências'}`, '',
      '## Pedido', '', item.body.trim() || item.title, '',
      '## Escopo', '', 'Estimado na análise do backlog; sair dele pede o desenvolvedor.', '', ...e.paths.map((p) => `- \`${p}\``), '',
      '## Entrega', '',
      `Push da branch ${branch} e PR rotulado com o nível de risco, com CI verde e sem achado confirmado. O merge é do desenvolvedor.`, '',
    ].join('\n'));
    run('git', ['add', rel], { cwd: wt });
    run('git', ['commit', '-q', '-m', `docs(plano): ${id} aprovado para a fábrica`], { cwd: wt });
    run('git', ['push', '-q', '-u', 'origin', branch], { cwd: wt, timeout: 60000 });
    const sha = run('git', ['rev-parse', '--short', 'HEAD'], { cwd: wt }).trim();
    const phash = run('git', ['hash-object', '--', rel], { cwd: wt }).trim();
    console.log(`Execute o plano aprovado em ${rel} (branch ${branch}, commit ${sha}, hash do plano ${phash}). Faça git fetch origin ${branch} e trabalhe nessa branch. A aprovação está no próprio plano: confira que git hash-object ${rel} dá exatamente ${phash} (senão recuse e devolva) e execute como plano aprovado na nuvem, sem perguntar de novo. Entregue por PR dessa branch e só encerre o turno com o PR pronto (CI verde, sem achado confirmado) ou com o bloqueio na primeira linha da resposta. Nunca faça merge.`);
  } finally {
    try { git('worktree', 'remove', '--force', wt); } catch { rmSync(wt, { recursive: true, force: true }); }
    try { git('branch', '-D', branch); } catch { /* a branch fica só no remoto */ }
  }
}

function printPlan(p) {
  const fmt = (x) => `- ${x.id}${x.risk ? ` (${x.risk})` : ''}${x.motivo ? `: ${x.motivo}` : ''}`;
  console.log(`Paralelo agora (${p.paralelo.length}):`); p.paralelo.forEach((x) => console.log(fmt(x)));
  console.log(`Depois (${p.depois.length}):`); p.depois.forEach((x) => console.log(fmt(x)));
  console.log(`Precisa do desenvolvedor (${p.precisa.length}):`); p.precisa.forEach((x) => console.log(fmt(x)));
}

const [cmd, ...args] = process.argv.slice(2);
if (cmd === 'state' && args[0] === '--session') { stateSession(); process.exit(0); }
const c = config({ required: false });
const guard = (f) => { try { return f(); } catch (e) { die(e.message, 3); } };
switch (cmd) {
  case 'state': console.log(JSON.stringify(guard(() => state(c)), null, 2)); break;
  case 'list': console.log(JSON.stringify(guard(() => list(c)), null, 2)); break;
  case 'plan': {
    if (!args[0]) die('uso: backlog.mjs plan <estimativas.json> [--json]');
    const p = guard(() => plan(c, args[0]));
    if (args.includes('--json')) console.log(JSON.stringify(p, null, 2)); else printPlan(p);
    break;
  }
  case 'start':
    if (args.length !== 3) die('uso: backlog.mjs start <estimativas.json> <id> <slug>');
    guard(() => start(c, ...args));
    break;
  default: die('uso: backlog.mjs state [--session] | list | plan <estimativas.json> [--json] | start <estimativas.json> <id> <slug>');
}
