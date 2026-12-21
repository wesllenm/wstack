// Teto da concessão no push (push-guard.mjs). Com concessão ativa, o push que publica diff acima do teto não sai sem o
// desenvolvedor: no terminal pede aprovação, e na nuvem (CLAUDE_CODE_REMOTE=true) ou com WSTACK_SEM_HUMANO=1, onde
// ninguém responde, recusa.
// Duas fontes de concessão:
//   - a da sessão (concessao.mjs, activeConcession), digitada pelo desenvolvedor, para todo push da sessão, inclusive
//     no repositório companheiro (o push-guard passa o projeto em WSTACK_CONCESSAO_PROJECT);
//   - a da fila: a chave "concessao" do .claude/fabrica.json, {"teto": "<TRIVIAL|SIMPLES|COMPLEXA>", "vence":
//     "AAAA-MM-DD"} (CRITICA também, só com o Revisor externo ligado no mesmo arquivo: queueMax), lida do commit que o remoto tem na branch padrão (git ls-remote; o arquivo da árvore e a ref
//     origin/<padrão> local o agente muda), e só para destino dentro do branch_prefix da fábrica (padrão fabrica/).
//     Vale até o fim do dia vence em UTC. Vencida, sem vence, data inexistente ou fora do formato: não vale. Quando o
//     remoto não responde ou o commit dele não está aqui, e a árvore ou o origin/<padrão> local declaram a chave, não
//     dá para saber: pede.
// Com as duas, vale o menor teto. Sem nenhuma, o veredito é OK e nada muda.
// A concessão só restringe (docs/decisions.md, concessão por escopo): o agente consegue apagá-la por caminhos que as
// travas por texto não veem, e então o push volta ao comportamento de sempre, sem teto. Não é fronteira.
// Como mede: a origem de cada refspec precisa ser o HEAD da pasta do push, e a árvore precisa estar igual ao HEAD
// (mudança não commitada ou arquivo não rastreado: pede), para que o nível seja o do que o push publica; a base é o
// merge-base do HEAD com o commit que o remoto tem na branch padrão; o nível vem do classify-diff.sh <base> rodado na
// raiz da pasta do push, com o risk.conf dela. Ref wip/ (checkpoint) fica fora: não vira PR por este caminho.
// Com escopo card <id>, o destino precisa trazer o id como trecho do nome (feat/<id>-slug, fabrica/<id>/slug).
// Saída: 'OK', 'ASK <motivo>' ou 'DENY concessão: <motivo>'.
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { activeConcession, LEVELS, MAX_CEILING } from './concessao.mjs';
import { git, GIT_ENV, left } from './git-repo.mjs';
import { defaultBranches } from './protected-paths.mjs';
import { projectDir } from './risk-conf.mjs';

const CLASSIFY = join(dirname(fileURLToPath(import.meta.url)), '..', 'scripts', 'classify-diff.sh');
const WIP = /^refs\/heads\/wip\//;
const DAY = /^\d{4}-\d{2}-\d{2}$/;
// AAAA-MM-DD de um dia que existe (2026-02-30 não).
const realDay = (d) => DAY.test(d) && !Number.isNaN(Date.parse(`${d}T00:00:00Z`)) && new Date(`${d}T00:00:00Z`).toISOString().slice(0, 10) === d;
// O estado dos hooks (onde fica a concessão da sessão) não conta como mudança da árvore.
const STATE = `:(exclude)${join('.claude', '.session')}`;

// O commit que o remoto tem na branch, se ele existe aqui; '' quando não dá para saber.
function remoteCommit(dir, branch) {
  try {
    const out = execFileSync('git', ['-C', dir, 'ls-remote', '--heads', 'origin', `refs/heads/${branch}`],
      { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], timeout: Math.min(left(), 15000), env: GIT_ENV });
    const sha = (out.split('\n').find((l) => l.endsWith(`\trefs/heads/${branch}`)) ?? '').split('\t')[0];
    if (!/^[0-9a-f]{40}$/.test(sha)) return '';
    git(dir, 'cat-file', '-e', `${sha}^{commit}`);
    return sha;
  } catch {
    return '';
  }
}

const prefixOf = (fabrica) => (typeof fabrica?.branch_prefix === 'string' && /^[A-Za-z0-9._/-]+\/$/.test(fabrica.branch_prefix)
  ? fabrica.branch_prefix : 'fabrica/');

// O teto máximo da fila: CRITICA só com o Revisor externo ligado no mesmo .claude/fabrica.json (revisao_externa, com
// despacho externo e merge auto), em que o merge de CRITICA pede ainda evidência e release reversível na marca dele
// (backlog.mjs merge); sem ele, MAX_CEILING. A concessão de sessão nunca passa de MAX_CEILING.
export const queueMax = (f) => (f?.revisao_externa === true && f?.despacho === 'externo' && f?.merge === 'auto' ? 'CRITICA' : MAX_CEILING);

// A concessão da fila no .claude/fabrica.json do commit remoto da branch padrão, ou null.
export function queueConcession(fabrica, today = new Date().toISOString().slice(0, 10)) {
  const c = fabrica?.concessao;
  if (!c || typeof c !== 'object' || typeof c.teto !== 'string' || typeof c.vence !== 'string') return null;
  const teto = c.teto.toUpperCase();
  if (!LEVELS.includes(teto) || LEVELS.indexOf(teto) > LEVELS.indexOf(queueMax(fabrica))) return null;
  if (!realDay(c.vence) || c.vence < today) return null;
  return { escopo: 'fila', id: '', teto, vence: c.vence, prefix: prefixOf(fabrica) };
}

const parse = (text) => { try { return JSON.parse(text); } catch { return null; } };

// A fila: a concessão lida do remoto, null sem ela, ou { incerta, prefix } quando o remoto não respondeu e um indício
// local (a árvore ou o origin/<padrão> daqui) declara a chave concessao.
function readQueue(dir, top, tip, def) {
  if (tip) {
    try { return queueConcession(JSON.parse(git(dir, 'show', `${tip}:.claude/fabrica.json`))); } catch { return null; }
  }
  const hints = [];
  try { hints.push(parse(readFileSync(join(top, '.claude', 'fabrica.json'), 'utf8'))); } catch { /* sem o arquivo */ }
  try { hints.push(parse(git(dir, 'show', `refs/remotes/origin/${def}:.claude/fabrica.json`))); } catch { /* sem a ref */ }
  const hint = hints.find((h) => h && typeof h === 'object' && 'concessao' in h);
  return hint ? { incerta: true, prefix: prefixOf(hint) } : null;
}

const escape = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const branchOf = (spec) => (spec.includes(':') ? spec.slice(spec.indexOf(':') + 1) : spec).replace(/^refs\/heads\//, '');
const nameOf = (c) => (c.escopo === 'card' ? `card ${c.id}` : c.escopo === 'fila' ? `fila (vence ${c.vence})` : 'tarefa');

export function ceilingVerdict(dir, specs, sid) {
  const targets = specs.filter((s) => !WIP.test(s.includes(':') ? s.slice(s.indexOf(':') + 1) : s));
  if (!targets.length) return 'OK';
  const project = process.env.WSTACK_CONCESSAO_PROJECT || process.env.CLAUDE_PROJECT_DIR || projectDir();
  const session = project ? activeConcession(project, sid) : null;
  const def = defaultBranches()[0] ?? 'main';
  let top;
  try { top = git(dir, 'rev-parse', '--show-toplevel'); } catch { top = dir; }
  let tip = null; // lido uma vez, só quando preciso
  const remoteTip = () => (tip ??= remoteCommit(dir, def));
  let queue; // lida uma vez
  const queueOf = () => (queue === undefined ? (queue = readQueue(dir, top, remoteTip(), def)) : queue);
  const stop = (why) => (process.env.CLAUDE_CODE_REMOTE === 'true' || process.env.WSTACK_SEM_HUMANO === '1'
    ? `DENY concessão: ${why}. ${process.env.CLAUDE_CODE_REMOTE === 'true' ? 'Na nuvem' : 'Com WSTACK_SEM_HUMANO=1'} ninguém aprova o pedido: interromper e levar a decisão ao desenvolvedor`
    : `ASK concessão: ${why}`);

  let level = null; // o nível do HEAD, medido uma vez; a origem é conferida em cada refspec
  for (const spec of targets) {
    const branch = branchOf(spec);
    const q = queueOf();
    const inQueue = q && branch.startsWith(q.prefix);
    if (inQueue && q.incerta)
      return stop(`o remoto não respondeu com o commit da branch padrão ${def}, e a concessão da fila do .claude/fabrica.json não pôde ser conferida para ${branch}`);
    const all = [session, inQueue ? q : null].filter(Boolean);
    if (!all.length) continue;
    if (session?.escopo === 'card' && !new RegExp(`(?:^|[/_-])${escape(session.id)}(?:$|[/_-])`).test(branch))
      return stop(`a branch ${branch} não é do card ${session.id} da concessão`);
    // com as duas, vale o menor teto
    const c = all.reduce((a, b) => (LEVELS.indexOf(b.teto) < LEVELS.indexOf(a.teto) ? b : a));
    const name = nameOf(c);
    const src = spec.includes(':') ? spec.slice(0, spec.indexOf(':')) : spec;
    let head, srcCommit;
    try {
      head = git(dir, 'rev-parse', '--verify', '-q', 'HEAD^{commit}');
      srcCommit = git(dir, 'rev-parse', '--verify', '-q', `${src}^{commit}`);
    } catch {
      return stop(`não foi possível resolver ${src} para medir o nível contra o teto ${c.teto} (${name})`);
    }
    if (head !== srcCommit) return stop(`a origem ${src} não é o HEAD da pasta, e o teto ${c.teto} (${name}) só é medido no HEAD`);
    if (level === null) {
      let dirty, base;
      try { dirty = git(top, 'status', '--porcelain', '--untracked-files=all', '--', '.', STATE); } catch { dirty = '?'; }
      if (dirty) return stop(`a árvore tem mudança não commitada ou arquivo não rastreado, e o teto ${c.teto} (${name}) só é medido com a árvore igual ao HEAD`);
      if (!remoteTip()) return stop(`sem o commit da branch padrão ${def} no remoto para medir o nível contra o teto ${c.teto} (${name})`);
      try { base = git(dir, 'merge-base', head, remoteTip()); } catch { return stop(`sem base comum com ${def} para medir o nível contra o teto ${c.teto} (${name})`); }
      try {
        const out = execFileSync('bash', [CLASSIFY, base], {
          cwd: top, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], timeout: Math.min(left(), 4000),
          env: { ...GIT_ENV, CLAUDE_PROJECT_DIR: top },
        });
        level = out.split('\n')[0].trim();
      } catch {
        return stop(`o classify-diff.sh falhou, e sem o nível não dá para conferir o teto ${c.teto} (${name})`);
      }
      if (!LEVELS.includes(level)) return stop(`nível ilegível do classify-diff.sh (${level}) contra o teto ${c.teto} (${name})`);
    }
    if (LEVELS.indexOf(level) > LEVELS.indexOf(c.teto))
      return stop(`o push publica mudança ${level}, acima do teto ${c.teto} da concessão (${name})`);
  }
  return 'OK';
}
