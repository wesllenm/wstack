#!/usr/bin/env node
// SessionStart: busca o remoto e avisa quando a branch local está atrás ou divergiu do upstream, para a sessão não
// levantar pendências nem planejar sobre um clone velho. O fetch só atualiza as referências remotas: não mexe na árvore,
// no índice nem na branch local. Só em projeto com o wstack (.claude/risk.conf); fora de repositório git ou sem
// remoto origin, não diz nada.
// Uso: node remote-check.mjs    Código: sempre 0 (o hook nunca falha a sessão).
import { spawnSync } from 'node:child_process';
import { existsSync } from 'node:fs';
import { join } from 'node:path';

const project = process.env.CLAUDE_PROJECT_DIR || process.cwd();
const env = { ...process.env, GIT_TERMINAL_PROMPT: '0', GIT_ASKPASS: 'true', SSH_ASKPASS: 'true', GIT_SSH_COMMAND: process.env.GIT_SSH_COMMAND || 'ssh -o BatchMode=yes' };
function git(args, timeout = 5000) {
  const r = spawnSync('git', ['-C', project, ...args], { encoding: 'utf8', timeout, env });
  if (r.error?.code === 'ETIMEDOUT' || r.signal) return { ok: false, err: `sem resposta em ${timeout / 1000} s` };
  return { ok: r.status === 0, out: (r.stdout || '').trim(), err: (r.stderr || '').trim().split('\n').pop() };
}

if (!existsSync(join(project, '.claude', 'risk.conf'))) process.exit(0);
if (!git(['rev-parse', '--is-inside-work-tree']).ok || !git(['remote', 'get-url', 'origin']).ok) process.exit(0);

const branch = git(['symbolic-ref', '--short', '-q', 'HEAD']).out;
const upstream = branch ? git(['rev-parse', '--abbrev-ref', '--symbolic-full-name', '@{u}']).out : '';
const head = git(['symbolic-ref', '--short', '-q', 'refs/remotes/origin/HEAD']).out.replace(/^origin\//, '');
const base = head || 'main';
const refs = [...new Set([upstream.startsWith('origin/') ? upstream.slice(7) : '', base].filter(Boolean))];

const f = git(['fetch', '--quiet', '--no-tags', 'origin', ...refs], 20000);
if (!f.ok) {
  console.log(`Git: não foi possível buscar o remoto (${f.err || 'erro sem mensagem'}); o estado local pode estar velho. Buscar de novo antes de levantar pendências ou planejar.`);
  process.exit(0);
}
// Ref buscada com a forma curta atualiza origin/<ref> pelo refspec do remoto; a contagem usa essas refs.
function count(a, b) {
  const r = git(['rev-list', '--left-right', '--count', `${a}...${b}`]);
  if (!r.ok) return null;
  const [ahead, behind] = r.out.split(/\s+/).map(Number);
  return { ahead, behind };
}
const target = upstream || (branch === base ? `origin/${base}` : '');
if (target && git(['rev-parse', '-q', '--verify', target]).ok) {
  const c = count('HEAD', target);
  if (c && c.behind && c.ahead) {
    console.log(`Git: ${branch || 'HEAD'} divergiu de ${target} (${c.ahead} commit(s) só aqui, ${c.behind} só no remoto). Resolver antes de levantar pendências ou planejar: o estado local não é o do remoto.`);
  } else if (c && c.behind) {
    console.log(`Git: ${branch || 'HEAD'} está ${c.behind} commit(s) atrás de ${target}. Atualizar (git pull --ff-only) antes de levantar pendências ou planejar.`);
  }
}
if (branch && branch !== base && git(['rev-parse', '-q', '--verify', `origin/${base}`]).ok) {
  const c = count('HEAD', `origin/${base}`);
  if (c && c.behind) console.log(`Git: origin/${base} tem ${c.behind} commit(s) que ${branch} não tem; o levantamento de pendências parte de origin/${base}, não desta branch.`);
}
process.exit(0);
