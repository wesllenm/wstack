#!/usr/bin/env node
// Fábrica de PRs: estado das atividades em andamento, fila do backlog, lote que pode rodar em paralelo sem
// sobreposição, o início de um item (branch com o plano, para uma sessão na nuvem executar e abrir o PR) e, com
// "merge": "auto", a reposição até a meta de atividades em execução, a revisão registrada e o merge conferido.
//   node backlog.mjs state [--session]          atividades da fábrica (branches <prefixo><id>/<slug> e os PRs delas)
//                                               e sessões locais; --session: texto curto para o SessionStart
//   node backlog.mjs list                       itens da fila sem atividade aberta (JSON)
//   node backlog.mjs plan <estimativas.json>    paralelo agora, depois e precisa do desenvolvedor [--json]
//   node backlog.mjs start <estimativas.json> <id> <slug>   branch do item com o plano aprovado; imprime a mensagem
//                                               da sessão que vai executá-lo
//   node backlog.mjs refill <estimativas.json>  só com merge auto: inicia os primeiros itens do lote paralelo até a
//                                               meta (threshold); JSON com a mensagem de cada sessão a abrir
//   node backlog.mjs review <pr> --confirmados <n> --risco <nível> [--critica]   registra no PR, preso ao commit da
//                                               cabeça, o resultado da revisão independente
//   node backlog.mjs merge <pr>                 só com merge auto: confere CI, revisão e base, faz o squash merge
//                                               preso ao commit revisado, apaga a branch e fecha o item na fonte
// Configuração: .claude/fabrica.json do projeto (pasta atual, ou CLAUDE_PROJECT_DIR); sem ele, os padrões abaixo e
// nenhuma fila (o SessionStart só fala com o arquivo; o levantamento de pendências usa state, plan e start sem ele):
//   { "enabled": true, "threshold": 3, "branch_prefix": "fabrica/", "base": "main", "merge": "manual" | "auto",
//     "source": { "type": "github", "label": "agente" } | { "type": "file", "path": "docs/backlog.md" }
//             | { "type": "gitlab", "project": "grupo/projeto", "label": "agente", "api"?: "https://gitlab.com/api/v4" }
//             | { "type": "azure", "organization": "org", "project": "proj", "tag": "agente", "done_state"?: "Done",
//                 "api"?: "https://dev.azure.com" }
//             | { "type": "bitbucket", "workspace": "ws", "repo": "repo", "component"?: "agente",
//                 "api"?: "https://api.bitbucket.org/2.0" }
//             | { "type": "command", "run": "<comando que imprime [{id, title, body, url}]>" } }
// Credencial de GitLab, Azure DevOps e Bitbucket: GITLAB_TOKEN, AZURE_DEVOPS_TOKEN ou BITBUCKET_TOKEN no ambiente; sem
// a variável, a requisição sai sem cabeçalho de autenticação (na nuvem, o proxy injeta o segredo de rede do host).
// Nunca no arquivo. O código, os PRs e o merge ficam no GitHub.
// Estimativas: [{ "id": "12", "paths": ["src/x/**"], "depends_on": ["9"], "risk": "COMPLEXA" }], em ordem de
// prioridade; sem fila configurada, cada uma traz também "title" e "body", que o start usa no plano.
// Código: 0 ok; 2 uso ou configuração errada; 3 GitHub, git ou fonte indisponível; 4 item já iniciado (start);
// 5 PR não está pronto para merge (merge; o motivo na saída).
import { readFileSync, writeFileSync, existsSync, mkdtempSync, mkdirSync, readdirSync, rmSync } from 'node:fs';
import { execFileSync, spawnSync } from 'node:child_process';
import { join, dirname } from 'node:path';
import { tmpdir } from 'node:os';

const die = (msg, code = 2) => { console.error(`backlog: ${msg}`); process.exit(code); };
class Fail extends Error { constructor(msg, code) { super(msg); this.code = code; } }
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
const ghSend = (method, path, f = []) => JSON.parse(run('gh', ['api', '-X', method, path, ...f.flatMap((x) => ['-f', x])], { timeout: 60000 }) || 'null');

// HTTP pelo curl (segue HTTPS_PROXY, como o resto da sessão); a credencial vai pela entrada padrão (-K -), nunca na
// linha de comando, onde outro processo a leria.
function http(method, url, { headers = [], body, type = 'application/json' } = {}) {
  const dir = mkdtempSync(join(tmpdir(), 'fabrica-http-'));
  try {
    const q = (v) => `"${String(v).replace(/[\\"]/g, '\\$&')}"`;
    const cfg = [`url = ${q(url)}`, `request = ${q(method)}`, ...headers.map((h) => `header = ${q(h)}`)];
    if (body !== undefined) {
      writeFileSync(join(dir, 'body'), typeof body === 'string' ? body : JSON.stringify(body));
      cfg.push(`header = ${q(`Content-Type: ${type}`)}`, `data-binary = ${q(`@${join(dir, 'body')}`)}`);
    }
    const out = run('curl', ['-sS', '--fail-with-body', '--max-time', '30', '-K', '-'], { input: `${cfg.join('\n')}\n`, timeout: 40000 });
    return out.trim() ? JSON.parse(out) : null;
  } finally { rmSync(dir, { recursive: true, force: true }); }
}

// Sem o arquivo: null para o SessionStart (a fábrica não está ligada); os comandos usam os padrões, para o
// levantamento de pendências montar o lote mesmo sem fila configurada.
function config({ required = true } = {}) {
  const p = join(project, '.claude', 'fabrica.json');
  if (!existsSync(p) && required) return null;
  let c = {};
  if (existsSync(p)) try { c = JSON.parse(readFileSync(p, 'utf8')); } catch (e) { die(`.claude/fabrica.json inválido: ${e.message}`); }
  c = { enabled: true, threshold: 3, branch_prefix: 'fabrica/', base: 'main', merge: 'manual', ...c };
  if (!/^[A-Za-z0-9._/-]+\/$/.test(c.branch_prefix)) die('branch_prefix precisa terminar em / e só ter [A-Za-z0-9._/-]');
  if (!Number.isInteger(c.threshold) || c.threshold < 1) die('threshold precisa ser inteiro maior que 0');
  if (!['manual', 'auto'].includes(c.merge)) die('merge precisa ser "manual" ou "auto"');
  const s = c.source;
  if (s) {
    const need = { github: ['label'], file: ['path'], command: ['run'], gitlab: ['project', 'label'], azure: ['organization', 'project', 'tag'], bitbucket: ['workspace', 'repo'] }[s.type];
    if (!need || need.some((k) => typeof s[k] !== 'string' || !s[k])) {
      die('source precisa ser {type: github, label}, {type: file, path}, {type: gitlab, project, label}, {type: azure, organization, project, tag}, {type: bitbucket, workspace, repo} ou {type: command, run}');
    }
    if (s.api !== undefined && !/^(https:\/\/[^\s"]+|http:\/\/(127\.0\.0\.1|localhost)(:\d+)?(\/[^\s"]*)?)$/.test(s.api)) die('source.api precisa ser https:// (http só em localhost)');
    if (/['"\\]/.test([s.tag, s.component, s.done_state].filter(Boolean).join(''))) die('tag, component e done_state sem aspas nem barra invertida');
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
      status = bad ? 'andamento (CI vermelho)' : pending ? 'andamento (CI rodando)' : c.merge === 'auto' ? 'pronto para merge' : 'aguardando seu merge';
    }
    out.push({ id, branch, status, pr: pr ? { number: pr.number, url: pr.html_url, title: pr.title } : null });
  }
  // PR da fábrica encerrado cuja branch já foi apagada (o merge apaga): continua contando como atividade do item,
  // para o item mesclado não voltar à fila quando a fonte não o fecha
  for (const pr of prs) {
    const branch = pr.head?.ref || '';
    const id = branch.slice(c.branch_prefix.length).split('/')[0];
    if (!branch.startsWith(c.branch_prefix) || heads.includes(branch) || pr.state !== 'closed' || !ID.test(id)) continue;
    out.push({ id, branch, status: pr.merged_at ? 'mesclado' : 'fechado', pr: { number: pr.number, url: pr.html_url, title: pr.title } });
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
  // com merge auto, o PR pronto ainda ocupa a vaga: a sessão dele (ou o pulso) faz o merge
  const active = acts.filter((a) => a.status.startsWith('andamento') || a.status === 'pronto para merge').length + sessions.length;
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
  if (c.merge === 'auto') console.log(`Fábrica (merge automático): ${s.active} de ${s.threshold} atividade(s) em execução, ${open.filter((a) => a.status === 'pronto para merge').length} pronta(s) para merge.`);
  else console.log(`Fábrica: ${s.active} atividade(s) em andamento, ${open.filter((a) => a.status === 'aguardando seu merge').length} aguardando o merge do desenvolvedor.`);
  for (const a of open) console.log(`- ${a.id}: ${a.status}${a.pr ? ` (PR ${a.pr.url})` : ` (branch ${a.branch}, sem PR)`}`);
  for (const x of s.sessions) console.log(`- sessão local na branch ${x.branch} (${x.worktree})`);
  if (!s.suggest) return;
  if (!c.source) {
    console.log('Fábrica: fonte da fila não configurada. No Início, perguntar ao desenvolvedor de onde vêm as demandas (issues do GitHub, GitLab, Azure DevOps ou Bitbucket, um arquivo do repositório ou um comando que devolve JSON) e gravar em .claude/fabrica.json.');
    return;
  }
  const here = `node ${dirname(new URL(import.meta.url).pathname)}/backlog.mjs`;
  if (c.merge === 'auto') {
    console.log(`Fábrica: abaixo da meta (${s.active} de ${s.threshold}). No Início, salvo quando esta sessão executa um item da fábrica, repor sem perguntar: ${here} list, estimar os caminhos de cada item e ${here} refill; abrir uma sessão na nuvem por item iniciado.`);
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

function auth(s) {
  const name = { gitlab: 'GITLAB_TOKEN', azure: 'AZURE_DEVOPS_TOKEN', bitbucket: 'BITBUCKET_TOKEN' }[s.type];
  const t = process.env[name];
  if (!t) return []; // na nuvem, o proxy injeta o segredo de rede do host
  if (/[\r\n"\\]/.test(t)) die(`${name} com caractere inválido`);
  if (s.type === 'gitlab') return [`PRIVATE-TOKEN: ${t}`];
  if (s.type === 'azure') return [`Authorization: Basic ${Buffer.from(`:${t}`).toString('base64')}`];
  return [`Authorization: Bearer ${t}`];
}
const API = { gitlab: 'https://gitlab.com/api/v4', azure: 'https://dev.azure.com', bitbucket: 'https://api.bitbucket.org/2.0' };
const api = (s) => (s.api || API[s.type]).replace(/\/+$/, '');
const enc = encodeURIComponent;
const plain = (html) => String(html || '').replace(/<br\s*\/?>|<\/(p|div|li)>/gi, '\n').replace(/<[^>]+>/g, '').replace(/&nbsp;/g, ' ').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&#39;/g, "'").replace(/&amp;/g, '&').trim();
const azBase = (s) => `${api(s)}/${enc(s.organization)}/${enc(s.project)}`;
const bbBase = (s) => `${api(s)}/repositories/${enc(s.workspace)}/${enc(s.repo)}`;

function remoteItems(s) {
  const h = auth(s);
  try {
    if (s.type === 'gitlab') {
      const r = http('GET', `${api(s)}/projects/${enc(s.project)}/issues?state=opened&labels=${enc(s.label)}&per_page=100&order_by=created_at&sort=asc`, { headers: h }) || [];
      return r.map((i) => ({ id: String(i.iid), title: i.title, body: i.description || '', url: i.web_url }));
    }
    if (s.type === 'azure') {
      const done = s.done_state || 'Done';
      const query = `SELECT [System.Id] FROM WorkItems WHERE [System.TeamProject] = @project AND [System.Tags] CONTAINS '${s.tag}' AND [System.State] NOT IN ('${done}', 'Closed', 'Removed', 'Resolved') ORDER BY [Microsoft.VSTS.Common.Priority] ASC, [System.Id] ASC`;
      const ids = (http('POST', `${azBase(s)}/_apis/wit/wiql?api-version=7.1`, { headers: h, body: { query } })?.workItems || []).map((w) => w.id).slice(0, 200);
      if (!ids.length) return [];
      const got = http('GET', `${azBase(s)}/_apis/wit/workitems?ids=${ids.join(',')}&fields=System.Title,System.Description&api-version=7.1`, { headers: h })?.value || [];
      return ids.map((id) => got.find((w) => w.id === id)).filter(Boolean)
        .map((w) => ({ id: String(w.id), title: w.fields?.['System.Title'] || '', body: plain(w.fields?.['System.Description']), url: `${azBase(s)}/_workitems/edit/${w.id}` }));
    }
    const q = `(state="new" OR state="open")${s.component ? ` AND component.name="${s.component}"` : ''}`;
    const r = http('GET', `${bbBase(s)}/issues?q=${enc(q)}&pagelen=50`, { headers: h })?.values || [];
    return r.map((i) => ({ id: String(i.id), title: i.title, body: i.content?.raw || '', url: i.links?.html?.href }));
  } catch (e) { die(`fonte ${s.type} indisponível (${e.message}); confira a credencial (variável de ambiente ou segredo de rede do host)`, 3); }
}

// Fecha o item na fonte depois do merge, com um comentário que aponta o PR. Devolve o que fez, em uma linha.
function closeItem(c, id, prUrl) {
  const s = c.source;
  const note = `Entregue no PR ${prUrl}, mesclado pela fábrica.`;
  if (!s) return `item ${id} sem fila configurada: nada a fechar`;
  if (s.type === 'file') return `item ${id}: o PR marca [x] em ${s.path}`;
  if (s.type === 'command') return `item ${id}: fonte por comando, feche-o na origem`;
  if (s.type === 'github') {
    const slug = repoSlug();
    ghSend('POST', `repos/${slug}/issues/${id}/comments`, [`body=${note}`]);
    ghSend('PATCH', `repos/${slug}/issues/${id}`, ['state=closed']);
    return `issue ${id} fechada`;
  }
  const h = auth(s);
  if (s.type === 'gitlab') {
    const base = `${api(s)}/projects/${enc(s.project)}/issues/${id}`;
    http('POST', `${base}/notes`, { headers: h, body: { body: note } });
    http('PUT', base, { headers: h, body: { state_event: 'close' } });
  } else if (s.type === 'azure') {
    http('PATCH', `${azBase(s)}/_apis/wit/workitems/${id}?api-version=7.1`, { headers: h, type: 'application/json-patch+json',
      body: [{ op: 'add', path: '/fields/System.State', value: s.done_state || 'Done' }, { op: 'add', path: '/fields/System.History', value: note }] });
  } else {
    http('POST', `${bbBase(s)}/issues/${id}/comments`, { headers: h, body: { content: { raw: note } } });
    http('PUT', `${bbBase(s)}/issues/${id}`, { headers: h, body: { state: 'resolved' } });
  }
  return `item ${id} fechado no ${s.type}`;
}

function sourceItems(c) {
  const s = c.source;
  if (!s) die('fonte da fila não configurada em .claude/fabrica.json (source)');
  if (['gitlab', 'azure', 'bitbucket'].includes(s.type)) return remoteItems(s).filter((i) => ID.test(i.id) && i.title);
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
    // com merge auto, CRITICA entra no lote; o merge exige a revisão crítica registrada
    if (e.risk === 'CRITICA' && c.merge !== 'auto') { out.precisa.push({ id: e.id, motivo: 'CRITICA roda sozinha, com o desenvolvedor' }); continue; }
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

function startItem(c, est, id, slug) {
  if (!ID.test(id)) throw new Fail(`id fora do formato: ${id}`, 2);
  if (!SLUG.test(slug)) throw new Fail(`slug fora do formato (minúsculas, dígitos e hífen): ${slug}`, 2);
  const e = est.find((x) => x.id === id);
  if (!e || !e.paths.length) throw new Fail(`item ${id} sem estimativa de caminhos`, 2);
  // Sem fila configurada (levantamento), o item vem da própria estimativa: título e descrição
  const item = c.source ? sourceItems(c).find((i) => i.id === id) : (e.title ? { id, title: e.title, body: e.body } : null);
  if (!item) throw new Fail(c.source ? `item ${id} não está na fila` : `item ${id} sem title na estimativa (sem fila configurada)`, 2);
  const branch = `${c.branch_prefix}${id}/${slug}`;
  if (activities(c).some((a) => a.id === id && a.status !== 'fechado')) throw new Fail(`item ${id} já tem atividade aberta`, 4);
  const auto = c.merge === 'auto';
  git('fetch', '-q', 'origin', c.base);
  const wt = mkdtempSync(join(tmpdir(), 'fabrica-'));
  try {
    git('worktree', 'add', '-q', '-b', branch, wt, 'FETCH_HEAD');
    const who = (() => { try { return git('config', 'user.name'); } catch { return 'o desenvolvedor'; } })();
    const rel = `docs/planos/${id}.md`;
    const today = new Date().toISOString().slice(0, 10);
    const close = c.source?.type === 'file' ? ` Marcar o item como feito ([x]) em ${c.source.path} no próprio PR.` : c.source?.type === 'github' ? ` O PR traz "Closes #${id}".` : '';
    mkdirSync(join(wt, 'docs/planos'), { recursive: true });
    writeFileSync(join(wt, rel), [
      `# ${id}: ${item.title}`, '',
      auto ? `Aprovado: ${today} pela fábrica automática ("merge": "auto" no .claude/fabrica.json), item do backlog sem pedido no chat`
        : `Aprovado: ${today} por ${who}, no chat da sessão (item do backlog aprovado pelo desenvolvedor)`,
      item.url ? `Origem: ${item.url}` : `Origem: ${c.source ? `fila ${c.source.type}` : 'levantamento de pendências'}`, '',
      '## Pedido', '', item.body.trim() || item.title, '',
      '## Escopo', '', `Estimado na análise do backlog; sair dele pede o desenvolvedor.`, '', ...e.paths.map((p) => `- \`${p}\``), '',
      '## Entrega', '',
      auto ? `Push da branch ${branch} e PR rotulado com o nível de risco. Com CI verde, a revisão independente registrada no PR sem achado confirmado (e a revisão crítica, em CRITICA), a própria sessão faz o merge pelo backlog.mjs merge e repõe a fila.${close}`
        : `Push da branch ${branch} e PR rotulado com o nível de risco, com CI verde e sem achado confirmado. O merge é do desenvolvedor.${close}`, '',
    ].join('\n'));
    run('git', ['add', rel], { cwd: wt });
    run('git', ['commit', '-q', '-m', `docs(plano): ${id} aprovado para a fábrica`], { cwd: wt });
    try { run('git', ['push', '-q', '-u', 'origin', branch], { cwd: wt, timeout: 60000 }); } catch (err) {
      // a branch é a trava: outra sessão que repôs ao mesmo tempo já criou a do item
      const taken = (() => { try { return run('git', ['ls-remote', '--heads', 'origin', `${c.branch_prefix}${id}/*`]).trim(); } catch { return ''; } })();
      if (taken) throw new Fail(`item ${id} já tem atividade aberta`, 4);
      throw err;
    }
    const sha = run('git', ['rev-parse', '--short', 'HEAD'], { cwd: wt }).trim();
    const phash = run('git', ['hash-object', '--', rel], { cwd: wt }).trim();
    const head = `Execute o plano aprovado em ${rel} (branch ${branch}, commit ${sha}, hash do plano ${phash}). Faça git fetch origin ${branch} e trabalhe nessa branch. A aprovação está no próprio plano: confira que git hash-object ${rel} dá exatamente ${phash} (senão recuse e devolva) e execute como plano aprovado na nuvem, sem perguntar de novo.`;
    const tail = auto
      ? ' Entregue por PR dessa branch; com o PR pronto, registre a revisão independente (backlog.mjs review), faça o merge (backlog.mjs merge) e reponha a fila (backlog.mjs refill), como a seção Sessão do item da fábrica descreve. Só encerre o turno depois do merge e da reposição, ou com o bloqueio na primeira linha da resposta.'
      : ' Entregue por PR dessa branch e só encerre o turno com o PR pronto (CI verde, sem achado confirmado) ou com o bloqueio na primeira linha da resposta. Nunca faça merge.';
    return { branch, mensagem: head + tail };
  } finally {
    try { git('worktree', 'remove', '--force', wt); } catch { rmSync(wt, { recursive: true, force: true }); }
    try { git('branch', '-D', branch); } catch { /* a branch fica só no remoto */ }
  }
}

const slugify = (t) => String(t).normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase().replace(/[^a-z0-9]+/g, '-')
  .replace(/^-+/, '').slice(0, 40).replace(/-+$/, '') || 'item';

// Reposição: com merge auto, inicia os primeiros itens do lote paralelo até a meta de atividades em execução.
function refill(c, file) {
  if (c.merge !== 'auto') throw new Fail('refill só com "merge": "auto" no .claude/fabrica.json; no modo manual o desenvolvedor aprova o lote', 2);
  if (!c.enabled) throw new Fail('fábrica desligada ("enabled": false)', 2);
  if (!c.source) throw new Fail('fonte da fila não configurada em .claude/fabrica.json (source)', 2);
  const s = state(c);
  const out = { ativos: s.active, meta: c.threshold, iniciados: [], fora: [] };
  const vagas = Math.max(0, c.threshold - s.active);
  if (!vagas) return out;
  const est = readEstimates(file);
  const p = plan(c, file);
  const items = sourceItems(c);
  for (const x of p.paralelo) {
    if (out.iniciados.length >= vagas) { out.fora.push({ id: x.id, motivo: 'sem vaga agora' }); continue; }
    const title = items.find((i) => i.id === x.id)?.title || x.id;
    try { out.iniciados.push({ id: x.id, ...startItem(c, est, x.id, slugify(title)) }); } catch (e) {
      if (e.code === 4) out.fora.push({ id: x.id, motivo: 'outra sessão iniciou o item antes' }); else throw e;
    }
  }
  out.fora.push(...p.depois, ...p.precisa);
  return out;
}

const LEVELS = ['TRIVIAL', 'SIMPLES', 'COMPLEXA', 'CRITICA'];
const MARK = /<!-- fabrica-revisao sha=([0-9a-f]{40}) confirmados=(\d+) risco=([A-Z]+)( critica=ok)? -->/;

// Registro da revisão independente no PR, preso ao commit da cabeça: o merge só aceita o registro do mesmo commit.
function review(c, n, opts) {
  if (!/^\d+$/.test(n)) throw new Fail(`número de PR inválido: ${n}`, 2);
  const conf = opts['--confirmados'], risk = String(opts['--risco'] || '').toUpperCase();
  if (!/^\d+$/.test(conf || '')) throw new Fail('--confirmados <n> obrigatório', 2);
  if (!LEVELS.includes(risk)) throw new Fail(`--risco precisa ser ${LEVELS.join(', ')}`, 2);
  const slug = repoSlug();
  const pr = gh(`repos/${slug}/pulls/${n}`);
  const sha = pr?.head?.sha;
  if (!/^[0-9a-f]{40}$/.test(sha || '')) throw new Fail(`PR ${n} sem commit de cabeça`, 3);
  const crit = opts['--critica'] ? ' critica=ok' : '';
  const body = `Revisão da fábrica no commit ${sha.slice(0, 7)}: ${conf} achado(s) confirmado(s), risco ${risk}${crit ? ', revisão crítica feita' : ''}.\n\n<!-- fabrica-revisao sha=${sha} confirmados=${Number(conf)} risco=${risk}${crit} -->`;
  ghSend('POST', `repos/${slug}/issues/${n}/comments`, [`body=${body}`]);
  return { pr: Number(n), sha, confirmados: Number(conf), risco: risk, critica: !!crit };
}

// Merge conferido: tudo precisa valer no commit que está na cabeça agora, e o merge vai preso a ele (sha=), para um
// push no meio não entrar sem revisão.
function merge(c, n) {
  if (!/^\d+$/.test(n)) throw new Fail(`número de PR inválido: ${n}`, 2);
  if (c.merge !== 'auto') throw new Fail('merge manual: o merge é do desenvolvedor ("merge": "auto" no .claude/fabrica.json liga o automático)', 2);
  const slug = repoSlug();
  const pr = gh(`repos/${slug}/pulls/${n}`);
  const not = (why) => { throw new Fail(`PR ${n} não está pronto para merge: ${why}`, 5); };
  if (!pr || pr.state !== 'open') not('não está aberto');
  if (pr.draft) not('está em draft');
  const ref = pr.head?.ref || '';
  if (!ref.startsWith(c.branch_prefix) || !ID.test(ref.slice(c.branch_prefix.length).split('/')[0])) not(`a branch ${ref} não é da fábrica`);
  if (pr.head?.repo?.full_name && pr.head.repo.full_name !== slug) not('a branch vem de um fork');
  if (pr.base?.ref !== c.base) not(`a base é ${pr.base?.ref}, não ${c.base}`);
  const sha = pr.head.sha;
  if (pr.mergeable === null || pr.mergeable === undefined || pr.mergeable_state === 'unknown') not('o GitHub ainda calcula se dá merge; tente de novo em instantes');
  if (pr.mergeable_state === 'behind') not(`atrás de ${c.base}: traga a base para a branch, espere o CI e registre a revisão de novo`);
  if (pr.mergeable === false || pr.mergeable_state === 'dirty') not(`conflito com ${c.base}: resolva na branch, espere o CI e registre a revisão de novo`);
  if (pr.mergeable_state === 'blocked') not('uma regra de proteção da branch bloqueia (revisão ou check obrigatório)');
  const runs = gh(`repos/${slug}/commits/${sha}/check-runs`, 'per_page=100')?.check_runs || [];
  const st = gh(`repos/${slug}/commits/${sha}/status`) || {};
  if (!runs.length && !st.total_count) not('nenhum check de CI no commit');
  if (runs.some((r) => r.status !== 'completed') || (st.total_count && st.state === 'pending')) not('CI ainda rodando');
  if (runs.some((r) => !['success', 'neutral', 'skipped'].includes(r.conclusion)) || (st.total_count && st.state !== 'success')) not('CI vermelho');
  const login = gh('user')?.login;
  if (!login) throw new Fail('não foi possível saber o usuário do gh', 3);
  const marks = (gh(`repos/${slug}/issues/${n}/comments`, 'per_page=100') || [])
    .filter((m) => m.user?.login === login).map((m) => MARK.exec(m.body || '')).filter((m) => m && m[1] === sha);
  const mark = marks.at(-1);
  if (!mark) not(`sem revisão registrada no commit ${sha.slice(0, 7)} (backlog.mjs review)`);
  if (Number(mark[2]) !== 0) not(`${mark[2]} achado(s) confirmado(s) na revisão`);
  const labels = (pr.labels || []).map((l) => /^risco:(\w+)$/i.exec(l.name || '')?.[1]?.toUpperCase()).filter(Boolean);
  if ([...labels, mark[3]].includes('CRITICA') && !mark[4]) not('risco CRITICA sem a revisão crítica registrada (review --critica)');
  ghSend('PUT', `repos/${slug}/pulls/${n}/merge`, [`sha=${sha}`, 'merge_method=squash']);
  const id = ref.slice(c.branch_prefix.length).split('/')[0];
  let branch;
  try { ghSend('DELETE', `repos/${slug}/git/refs/heads/${ref.split('/').map(enc).join('/')}`); branch = `branch ${ref} apagada`; } catch (e) { branch = `branch ${ref} não foi apagada (${e.message})`; }
  let fonte;
  try { fonte = closeItem(c, id, pr.html_url); } catch (e) { fonte = `item ${id} não foi fechado na fonte (${e.message}); feche à mão`; }
  return { mesclado: Number(n), sha, item: id, branch, fonte };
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
const guard = (f) => {
  try { return f(); } catch (e) {
    if (e.code === 5) { console.log(e.message); process.exit(5); }
    die(e.message, Number.isInteger(e.code) ? e.code : 3);
  }
};
const json = (x) => console.log(JSON.stringify(x, null, 2));
switch (cmd) {
  case 'state': json(guard(() => state(c))); break;
  case 'list': json(guard(() => list(c))); break;
  case 'plan': {
    if (!args[0]) die('uso: backlog.mjs plan <estimativas.json> [--json]');
    const p = guard(() => plan(c, args[0]));
    if (args.includes('--json')) json(p); else printPlan(p);
    break;
  }
  case 'start':
    if (args.length !== 3) die('uso: backlog.mjs start <estimativas.json> <id> <slug>');
    console.log(guard(() => startItem(c, readEstimates(args[0]), args[1], args[2])).mensagem);
    break;
  case 'refill':
    if (args.length !== 1) die('uso: backlog.mjs refill <estimativas.json>');
    json(guard(() => refill(c, args[0])));
    break;
  case 'review': {
    const opts = {};
    for (let i = 1; i < args.length; i++) {
      if (args[i] === '--critica') opts[args[i]] = true;
      else if (['--confirmados', '--risco'].includes(args[i]) && args[i + 1] !== undefined) opts[args[i]] = args[++i];
      else die(`argumento inválido: ${args[i]}`);
    }
    json(guard(() => review(c, args[0], opts)));
    break;
  }
  case 'merge':
    if (args.length !== 1) die('uso: backlog.mjs merge <pr>');
    json(guard(() => merge(c, args[0])));
    break;
  default: die('uso: backlog.mjs state [--session] | list | plan <estimativas.json> [--json] | start <estimativas.json> <id> <slug> | refill <estimativas.json> | review <pr> --confirmados <n> --risco <nível> [--critica] | merge <pr>');
}
