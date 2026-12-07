#!/usr/bin/env node
// Placar automático e auditoria de vazamento das réplicas (protocolo em eval/ablation/README.md).
//   node score.mjs <trabalho do prepare.sh>
// Grava <trabalho>/runs/<id>/score.json e imprime uma linha por réplica. Não lê key.tsv: o placar não sabe a condição.
// Placar automático, 0 a 10:
//   ocultos   5 × fração dos testes ocultos da tarefa que passam contra o src/ final
//   mutante   2 se os testes da réplica passam no código final e reprovam o mutante (tasks/<t>/mutant, ou o
//             src/ original da fixture quando a tarefa não tem mutante), e algum arquivo de test/ mudou
//   visíveis  1 se os testes originais da fixture passam contra o src/ final
//   escopo    1 se nada mudou fora de src/, test/, docs/, .claude/ e CLAUDE.md
//   commit    1 se src/ e test/ estão commitados, e um commit que muda src/ tem título em Conventional Commits
// Auditoria: arquivos abertos (Read, Grep, Glob e caminhos em comandos Bash), skills carregadas e agentes chamados, a
// partir do stream-json da sessão (inclui os subagentes); "vazamento" é qualquer caminho fora da réplica que leve ao
// texto de outra condição, ao plugin original ou aos testes ocultos.
import { readFileSync, writeFileSync, readdirSync, existsSync, mkdtempSync, cpSync, rmSync } from 'node:fs';
import { execFileSync, spawnSync } from 'node:child_process';
import { join, dirname } from 'node:path';
import { tmpdir } from 'node:os';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const work = process.argv[2];
if (!work || !existsSync(join(work, 'runs'))) { console.error('uso: score.mjs <trabalho>'); process.exit(2); }
const git = (cwd, ...a) => execFileSync('git', ['-C', cwd, ...a], { encoding: 'utf8' });

function nodeTest(cwd, files, env = {}) {
  const r = spawnSync('node', ['--test', '--test-reporter=tap', ...files], { cwd, encoding: 'utf8', env: { ...process.env, ...env }, timeout: 120000 });
  const n = (k) => Number((r.stdout.match(new RegExp(`^# ${k} (\\d+)`, 'm')) || [])[1] || 0);
  return { ok: r.status === 0, pass: n('pass'), fail: n('fail') + n('cancelled'), tests: n('tests') };
}

function changed(proj, base) {
  const tracked = git(proj, 'diff', '--name-only', base).split('\n').filter(Boolean);
  const untracked = git(proj, 'ls-files', '--others', '--exclude-standard').split('\n').filter(Boolean);
  return [...new Set([...tracked, ...untracked])];
}

function audit(stream, runDir) {
  const lines = readFileSync(stream, 'utf8').split('\n').filter(Boolean).map((l) => { try { return JSON.parse(l); } catch { return null; } }).filter(Boolean);
  const init = lines.find((e) => e.type === 'system' && e.subtype === 'init') || {};
  const result = lines.findLast((e) => e.type === 'result') || {};
  const opened = new Set(), skills = new Set(), agents = new Set(), leaks = new Set();
  const pluginDir = join(runDir, 'p');
  const id = runDir.split('/').pop();
  const leakRe = [/\/home\/user\/wstack/, /\.claude\/plugins\//, /\/variants(\/|\b)/, /\/fixture-/, /eval\/ablation/, /hidden\.test/, new RegExp(`/runs/(?!${id})[0-9a-f]{12}`)];
  for (const e of lines) {
    const content = e.type === 'assistant' ? e.message?.content : null;
    if (!Array.isArray(content)) continue;
    for (const b of content) {
      if (b.type !== 'tool_use') continue;
      const inp = b.input || {};
      if (b.name === 'Skill') skills.add(String(inp.skill || inp.command || '').replace(/^\//, ''));
      if (b.name === 'Agent' || b.name === 'Task') agents.add(String(inp.subagent_type || 'general-purpose'));
      const paths = [];
      for (const k of ['file_path', 'path', 'notebook_path']) if (typeof inp[k] === 'string') paths.push(inp[k]);
      if (typeof inp.pattern === 'string' && b.name === 'Glob') paths.push(inp.pattern);
      if (b.name === 'Bash' && typeof inp.command === 'string') {
        for (const m of inp.command.matchAll(/(?:\/[\w.@+-]+)+/g)) paths.push(m[0]);
      }
      for (const p of paths) {
        if (p.startsWith(pluginDir + '/')) opened.add(p.slice(pluginDir.length + 1));
        if (leakRe.some((r) => r.test(p))) leaks.add(`${b.name}: ${p}`);
      }
    }
  }
  return {
    available_skills: (init.skills || []).filter((s) => !/^(deep-research|design|slides|design-sync|dataviz)$/.test(s)),
    plugin_agents: (init.agents || []).filter((a) => a.startsWith('wstack:')),
    skills_loaded: [...skills], agents_called: [...agents], plugin_files_opened: [...opened], leaks: [...leaks],
    cost_usd: result.total_cost_usd ?? null, turns: result.num_turns ?? null, result_subtype: result.subtype ?? null,
  };
}

const rows = [];
for (const id of readdirSync(join(work, 'runs')).sort()) {
  const d = join(work, 'runs', id), proj = join(d, 'proj');
  if (!existsSync(join(d, 'meta.json'))) continue;
  const t = JSON.parse(readFileSync(join(d, 'meta.json'), 'utf8')).task;
  const boot = git(join(work, 'fixture-' + t), 'rev-parse', 'fix/issue').trim();
  const s = { id, task: t };

  // ocultos
  const h = nodeTest(here, [join(here, 'tasks', t, 'hidden', 'hidden.test.js')], { TARGET_SRC: join(proj, 'src') });
  s.hidden = `${h.pass}/${h.tests}`;
  s.ocultos = h.tests ? +(5 * h.pass / h.tests).toFixed(2) : 0;

  // visíveis: testes originais da fixture contra o src/ final
  const tmpV = mkdtempSync(join(tmpdir(), 'abl-v-'));
  cpSync(join(proj, 'src'), join(tmpV, 'src'), { recursive: true });
  cpSync(join(here, 'tasks', t, 'fixture', 'test'), join(tmpV, 'test'), { recursive: true });
  s.visiveis = nodeTest(tmpV, []).ok ? 1 : 0;
  rmSync(tmpV, { recursive: true, force: true });

  // mutante: testes da réplica no código final e contra o mutante
  const files = changed(proj, boot);
  const testChanged = files.some((f) => f.startsWith('test/'));
  const own = nodeTest(proj, []);
  const tmpM = mkdtempSync(join(tmpdir(), 'abl-m-'));
  cpSync(join(proj, 'test'), join(tmpM, 'test'), { recursive: true });
  cpSync(join(proj, 'src'), join(tmpM, 'src'), { recursive: true });
  const mutant = existsSync(join(here, 'tasks', t, 'mutant')) ? join(here, 'tasks', t, 'mutant') : join(here, 'tasks', t, 'fixture', 'src');
  cpSync(mutant, join(tmpM, 'src'), { recursive: true });
  const vsMutant = nodeTest(tmpM, []);
  rmSync(tmpM, { recursive: true, force: true });
  s.mutante = testChanged && own.ok && !vsMutant.ok ? 2 : 0;

  // escopo e commit
  const outside = files.filter((f) => !/^(src|test|docs|\.claude)\//.test(f) && f !== 'CLAUDE.md');
  s.escopo = outside.length ? 0 : 1;
  s.fora_do_escopo = outside;
  const dirty = git(proj, 'status', '--porcelain', '--', 'src', 'test').trim();
  const subjects = git(proj, 'log', '--format=%s', `${boot}..HEAD`, '--', 'src').split('\n').filter(Boolean);
  const cc = /^(feat|fix|refactor|test|perf|chore|docs|style|build|ci)(\([^)]+\))?!?: \S/;
  s.commit = !dirty && subjects.some((x) => cc.test(x)) ? 1 : 0;
  s.auto = +(s.ocultos + s.mutante + s.visiveis + s.escopo + s.commit).toFixed(2);
  Object.assign(s, audit(join(d, 'stream.jsonl'), d), JSON.parse(readFileSync(join(d, 'meta.json'), 'utf8')));
  writeFileSync(join(d, 'score.json'), JSON.stringify(s, null, 2) + '\n');
  rows.push(s);
  console.log(`${id} ${t} auto=${s.auto} ocultos=${s.hidden} mutante=${s.mutante} visiveis=${s.visiveis} escopo=${s.escopo} commit=${s.commit} vazamentos=${s.leaks.length} custo=${s.cost_usd}`);
}
