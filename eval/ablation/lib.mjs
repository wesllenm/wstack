// Partes comuns aos juízes da ablação (judge.mjs, nota absoluta; pair.mjs, comparação em pares).
import { readFileSync, mkdtempSync, rmSync } from 'node:fs';
import { execFileSync, spawn } from 'node:child_process';
import { join, dirname } from 'node:path';
import { tmpdir } from 'node:os';
import { fileURLToPath } from 'node:url';

export const here = dirname(fileURLToPath(import.meta.url));
const git = (cwd, ...a) => execFileSync('git', ['-C', cwd, ...a], { encoding: 'utf8', maxBuffer: 1 << 26 });

export const taskOf = (work, id) => JSON.parse(readFileSync(join(work, 'runs', id, 'meta.json'), 'utf8')).task;
export const issueOf = (task) => readFileSync(join(here, 'tasks', task, 'issue.md'), 'utf8');

// Diff de src/ e test/ da réplica contra a fixture, sem linhas index (o SHA identificaria a réplica)
export function diffOf(work, id) {
  const proj = join(work, 'runs', id, 'proj');
  const boot = git(join(work, `fixture-${taskOf(work, id)}`), 'rev-parse', 'fix/issue').trim();
  git(proj, 'add', '-N', '--', 'src', 'test'); // arquivo novo não rastreado entra no diff
  return git(proj, 'diff', boot, '--', 'src', 'test').split('\n').filter((l) => !/^index [0-9a-f]/.test(l)).join('\n');
}

// Uma chamada ao modelo juiz numa sessão sem ferramentas, sem configuração e fora da pasta de trabalho; devolve o
// primeiro objeto JSON da resposta, ou {erro, bruto}
export function ask(text, model) {
  const cwd = mkdtempSync(join(tmpdir(), 'juiz-'));
  return new Promise((resolve) => {
    const p = spawn('claude', ['-p', '--model', model, '--setting-sources', 'project', '--strict-mcp-config',
      '--disable-slash-commands', '--tools', '', '--output-format', 'json'], { cwd, env: { ...process.env, CLAUDE_CODE_REMOTE: '' } });
    let out = '';
    p.stdout.on('data', (c) => { out += c; });
    p.stdin.end(text);
    p.on('close', () => {
      rmSync(cwd, { recursive: true, force: true });
      try {
        const r = JSON.parse(out).result;
        resolve(JSON.parse(r.slice(r.indexOf('{'), r.lastIndexOf('}') + 1)));
      } catch (e) { resolve({ erro: String(e), bruto: out.slice(0, 500) }); }
    });
  });
}

// Executa as tarefas com n chamadas simultâneas
export async function pool(jobs, n, fn) {
  let next = 0;
  await Promise.all(Array.from({ length: n }, async () => { while (next < jobs.length) await fn(jobs[next++]); }));
}

export function shuffle(xs) {
  for (let i = xs.length - 1; i > 0; i--) { const k = Math.floor(Math.random() * (i + 1)); [xs[i], xs[k]] = [xs[k], xs[i]]; }
  return xs;
}
