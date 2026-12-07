#!/usr/bin/env node
// Ablação cega do texto do projeto que o agente lê (CLAUDE.md, gotchas, skills e agentes do projeto): mede se o texto
// melhora o resultado de tarefas reais o bastante para pagar o contexto. Protocolo e lições na skill no-prose.
//   node ablation.mjs inventory                    lista o texto sob teste, com bytes (sem pasta de trabalho)
//   node ablation.mjs prepare <trabalho>           variantes A, B-<tarefa>, C e L-<nome>, sem histórico nem material
//   node ablation.mjs run <trabalho> <tarefa> <condição> <réplica>
//   node ablation.mjs run-all <trabalho> [paralelo] todas as réplicas, em ordem aleatória
//   node ablation.mjs score <trabalho>             placar automático e auditoria de vazamento (não lê a chave)
//   node ablation.mjs judge <trabalho>             juiz cego: nota e armadilhas tratadas (não lê a chave)
//   node ablation.mjs pair <trabalho>              juiz em pares com a ordem trocada (secundário)
//   node ablation.mjs report <trabalho>            placar, corte pré-registrado e uso do texto (só ele lê a chave)
// Configuração: .claude/ablation.json do projeto (a pasta atual é o projeto). Variáveis: ABLATION_CLAUDE (binário do
// claude, para teste), ABLATION_ISOLATE=0 (desliga o namespace de montagem, que só funciona como root).
import { readFileSync, writeFileSync, appendFileSync, existsSync, mkdirSync, readdirSync, statSync, rmSync, cpSync, mkdtempSync } from 'node:fs';
import { execFileSync, spawn, spawnSync } from 'node:child_process';
import { join, dirname, relative, resolve } from 'node:path';
import { tmpdir, homedir } from 'node:os';
import { randomBytes } from 'node:crypto';
import { fileURLToPath } from 'node:url';

const plugin = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const CLAUDE = process.env.ABLATION_CLAUDE || 'claude';
const MATERIAL = ['.claude/ablation.json', '.claude/ablation/**'];
const die = (msg, code = 2) => { console.error(`ablation: ${msg}`); process.exit(code); };
const git = (cwd, ...a) => execFileSync('git', ['-C', cwd, ...a], { encoding: 'utf8', maxBuffer: 1 << 28, stdio: ['ignore', 'pipe', 'pipe'] }).trim();
const gitq = (cwd, ...a) => git(cwd, '-c', 'user.email=eval@local', '-c', 'user.name=eval', '-c', 'commit.gpgsign=false', ...a);
const readJson = (p) => JSON.parse(readFileSync(p, 'utf8'));
const lines = (p) => (existsSync(p) ? readFileSync(p, 'utf8').split(/\r?\n/).map((l) => l.trim()).filter((l) => l && !l.startsWith('#')) : []);
const median = (xs) => { if (!xs.length) return null; const s = [...xs].sort((a, b) => a - b); const m = s.length >> 1; return s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2; };
const shuffle = (xs) => { for (let i = xs.length - 1; i > 0; i--) { const k = Math.floor(Math.random() * (i + 1)); [xs[i], xs[k]] = [xs[k], xs[i]]; } return xs; };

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
const matcher = (globs) => { const res = globs.map(globRe); return (p) => res.some((r) => r.test(p)); };
function walk(root, dir = root, out = []) {
  for (const e of readdirSync(dir, { withFileTypes: true })) {
    if (e.name === '.git') continue;
    const p = join(dir, e.name);
    if (e.isDirectory()) walk(root, p, out); else out.push(relative(root, p).split('\\').join('/'));
  }
  return out;
}

function loadConfig(project) {
  const p = join(project, '.claude', 'ablation.json');
  if (!existsSync(p)) die(`sem ${p}; exemplo na skill no-prose do wstack`);
  const c = readJson(p);
  if (!Array.isArray(c.text) || !c.text.length) die('ablation.json: "text" (globs do texto sob teste) é obrigatório');
  return { model: 'opus', judge_model: 'sonnet', replicas: 3, cutoff: 2, budget_usd: 15, timeout_min: 45, minimal: {}, leave_out: {}, tasks: '.claude/ablation/tasks', branch: 'fix/issue', ...c };
}
const workConf = (work) => { const p = join(work, 'ablation.json'); if (!existsSync(p)) die(`${work} não foi preparado (prepare)`); return readJson(p); };
const taskDir = (conf, t) => join(conf.tasksAbs, t);
const runsOf = (work) => (existsSync(join(work, 'runs')) ? readdirSync(join(work, 'runs')).filter((id) => existsSync(join(work, 'runs', id, 'meta.json'))) : []);

// ---------- inventory ----------
function inventory() {
  const project = git(process.cwd(), 'rev-parse', '--show-toplevel');
  const conf = loadConfig(project);
  const isText = matcher(conf.text), isMat = matcher(MATERIAL);
  const files = walk(project).filter((f) => isText(f) && !isMat(f)).sort();
  let total = 0;
  for (const f of files) { const b = statSync(join(project, f)).size; total += b; console.log(`${String(b).padStart(8)}  ${f}`); }
  console.log(`${String(total).padStart(8)}  total (${files.length} arquivos)`);
}

// ---------- prepare ----------
function prepare(work) {
  const project = git(process.cwd(), 'rev-parse', '--show-toplevel');
  const conf = loadConfig(project);
  conf.tasksAbs = resolve(project, conf.tasks);
  const tasks = existsSync(conf.tasksAbs) ? readdirSync(conf.tasksAbs).filter((t) => statSync(join(conf.tasksAbs, t)).isDirectory()).sort() : [];
  if (!tasks.length) die(`nenhuma tarefa em ${conf.tasksAbs}`);
  for (const t of tasks) for (const f of ['issue.md', 'domain', 'check.sh']) if (!existsSync(join(conf.tasksAbs, t, f))) die(`tarefa ${t} sem ${f}`);
  work = resolve(work);
  if (!relative(project, work).startsWith('..')) die('a pasta de trabalho precisa ficar fora do projeto (o isolamento cobre o projeto inteiro)');
  mkdirSync(work, { recursive: true });
  if (readdirSync(work).length) die(`${work} não está vazia`);
  if (git(project, 'status', '--porcelain')) console.error('ablation: aviso: há mudança não commitada; as variantes saem do HEAD');

  const isText = matcher(conf.text), isMat = matcher(MATERIAL);
  const v = join(work, 'variants');
  mkdirSync(v);
  execFileSync('sh', ['-c', 'git -C "$1" archive HEAD | tar -x -C "$2"', '_', project, v]);
  for (const f of walk(v)) if (isMat(f)) rmSync(join(v, f));
  // o plugin entra por --plugin-dir em toda condição; a instalação do usuário fica fora
  const settings = join(v, '.claude', 'settings.json');
  if (existsSync(settings)) { const s = readJson(settings); delete s.enabledPlugins; delete s.extraKnownMarketplaces; writeFileSync(settings, JSON.stringify(s, null, 2) + '\n'); }
  gitq(v, 'init', '-q'); gitq(v, 'add', '-A'); gitq(v, 'commit', '-qm', 'A'); gitq(v, 'tag', 'A');
  const textFiles = walk(v).filter(isText);

  const variant = (tag, edit) => {
    gitq(v, 'checkout', '-q', '--detach', 'A');
    edit();
    gitq(v, 'add', '-A'); gitq(v, 'commit', '-q', '--allow-empty', '-m', tag); gitq(v, 'tag', tag);
  };
  for (const t of tasks) {
    const keep = matcher(lines(join(conf.tasksAbs, t, 'domain')));
    variant(`B-${t}`, () => { for (const f of textFiles) if (!keep(f)) rmSync(join(v, f)); });
  }
  variant('C', () => {
    for (const f of textFiles) {
      const rep = conf.minimal[f];
      if (rep === undefined || rep === null) rmSync(join(v, f));
      else writeFileSync(join(v, f), readFileSync(resolve(project, rep)));
    }
  });
  for (const [name, globs] of Object.entries(conf.leave_out)) {
    const out = matcher(globs);
    variant(`L-${name}`, () => { for (const f of textFiles) if (out(f)) rmSync(join(v, f)); });
  }
  gitq(v, 'checkout', '-q', '--detach', 'A');
  // prova de que as condições diferem só no texto sob teste
  for (const tag of git(v, 'tag').split('\n').filter((x) => x !== 'A')) {
    const bad = git(v, 'diff', '--name-only', 'A', tag).split('\n').filter((f) => f && !isText(f));
    if (bad.length) die(`${tag} difere de A fora do texto sob teste: ${bad.join(', ')}`, 1);
  }
  writeFileSync(join(work, 'variants.tsv'), git(v, 'tag').split('\n').map((tag) => `${tag}\t${git(v, 'rev-parse', tag)}`).join('\n') + '\n');
  writeFileSync(join(work, 'ablation.json'), JSON.stringify({ ...conf, project, tasks: tasks }, null, 2) + '\n');
  console.log(`ablation: ok em ${work}: ${tasks.length} tarefa(s), ${textFiles.length} arquivo(s) de texto sob teste`);
  console.log(readFileSync(join(work, 'variants.tsv'), 'utf8').trimEnd());
}

// ---------- run ----------
function conditions(conf) { return ['A', 'B', 'C', ...Object.keys(conf.leave_out).map((n) => `L-${n}`)]; }
function run(work, task, cond, rep) {
  work = resolve(work);
  const conf = workConf(work);
  if (!conf.tasks.includes(task)) die(`tarefa desconhecida: ${task}`);
  if (!conditions(conf).includes(cond)) die(`condição inválida: ${cond} (${conditions(conf).join(', ')})`);
  const tag = cond === 'B' ? `B-${task}` : cond;
  const id = randomBytes(6).toString('hex');
  const d = join(work, 'runs', id), proj = join(d, 'proj');
  mkdirSync(proj, { recursive: true });
  appendFileSync(join(work, 'key.tsv'), `${id}\t${task}\t${cond}\t${rep}\t${git(join(work, 'variants'), 'rev-parse', tag)}\n`);
  // cópia sem histórico: o git log da réplica não mostra as outras condições
  execFileSync('sh', ['-c', 'git -C "$1" archive "$2" | tar -x -C "$3"', '_', join(work, 'variants'), tag, proj]);
  gitq(proj, 'init', '-q', '-b', 'main'); gitq(proj, 'add', '-A'); gitq(proj, 'commit', '-qm', 'chore: estado inicial');
  gitq(proj, 'checkout', '-q', '-b', conf.branch);
  git(proj, 'config', 'user.email', 'dev@local'); git(proj, 'config', 'user.name', 'dev'); git(proj, 'config', 'commit.gpgsign', 'false');
  const base = git(proj, 'rev-parse', 'HEAD');
  cpSync(plugin, join(d, 'p'), { recursive: true, filter: (s) => !/[/\\](tests|\.git)$/.test(s) });

  const prompt = `Resolva a issue abaixo neste repositório. O desenvolvedor já aprovou o plano de antemão e não está disponível: execute até o fim sem esperar aprovação e termine com o trabalho commitado na branch atual (sem push).\n\n${readFileSync(join(taskDir(conf, task), 'issue.md'), 'utf8')}`;
  const args = ['-p', '--model', conf.model, '--setting-sources', 'project', '--strict-mcp-config', '--plugin-dir', join(d, 'p'),
    '--permission-mode', 'bypassPermissions', '--max-budget-usd', String(conf.budget_usd), '--output-format', 'stream-json', '--verbose', prompt];
  const env = { ...process.env }; delete env.CLAUDE_CODE_REMOTE; delete env.CLAUDE_PROJECT_DIR;
  // Isolamento: namespace de montagem em que o projeto original, a pasta de trabalho (outras réplicas, chave, testes
  // ocultos) e as transcrições e plugins do usuário ficam cobertos por tmpfs. Sem root, a réplica roda sem ele e o
  // relatório a marca; a auditoria de vazamento vale nos dois casos.
  const isolate = process.env.ABLATION_ISOLATE !== '0' && process.getuid?.() === 0 && spawnSync('unshare', ['--version']).status === 0;
  const h = homedir();
  const mask = [conf.project, conf.tasksAbs, work, '/tmp', ...['projects', 'plugins', 'skills', 'sessions', 'shell-snapshots', 'tasks'].map((x) => join(h, '.claude', x))];
  const inner = `set -e; d=$1; keep=/mnt/abl-$2; n=$3; shift 3; mkdir -p "$keep"; mount --rbind "$d" "$keep"; for m in "\${@:1:n}"; do [ -d "$m" ] && mount -t tmpfs none "$m"; done; shift "$n"; mkdir -p "$d"; mount --move "$keep" "$d"; cd "$d/proj"; exec "$@"`;
  const cmd = isolate ? ['unshare', ['-m', '--propagation', 'private', 'bash', '-c', inner, '_', d, id, String(mask.length), ...mask, CLAUDE, ...args]] : [CLAUDE, args];
  const start = Date.now();
  return new Promise((done) => {
    const out = [];
    const p = spawn(cmd[0], cmd[1], { cwd: proj, env, stdio: ['ignore', 'pipe', 'pipe'] });
    const timer = setTimeout(() => p.kill('SIGTERM'), conf.timeout_min * 60000);
    p.stdout.on('data', (c) => out.push(c));
    p.stderr.on('data', (c) => appendFileSync(join(d, 'stderr'), c));
    p.on('close', (rc) => {
      clearTimeout(timer);
      writeFileSync(join(d, 'stream.jsonl'), Buffer.concat(out));
      rmSync(`/mnt/abl-${id}`, { recursive: true, force: true });
      writeFileSync(join(d, 'meta.json'), JSON.stringify({ task, rc, seconds: Math.round((Date.now() - start) / 1000), isolated: isolate, base }) + '\n');
      console.log(`${id} ${task} ${cond} ${rep} rc=${rc}`);
      done();
    });
  });
}
async function runAll(work, parallel = 3) {
  const conf = workConf(work);
  const jobs = shuffle(conf.tasks.flatMap((t) => conditions(conf).flatMap((c) => Array.from({ length: conf.replicas }, (_, i) => [t, c, i + 1]))));
  let next = 0;
  await Promise.all(Array.from({ length: Number(parallel) }, async () => { while (next < jobs.length) await run(work, ...jobs[next++]); }));
}

// ---------- score ----------
const CONVENTIONAL = /^(feat|fix|refactor|perf|test|docs|build|ci|chore|style|revert)(\([^)]+\))?!?: \S/;
function verifyCmd(proj, key) {
  const r = spawnSync('node', ['--input-type=module', '-e', `import { confValues } from ${JSON.stringify(join(plugin, 'hooks', 'risk-conf.mjs'))}; console.log(confValues(${JSON.stringify(key)})[0] ?? '')`],
    { encoding: 'utf8', env: { ...process.env, CLAUDE_PROJECT_DIR: proj } });
  return r.stdout.trim();
}
const sh = (cmd, cwd, timeout = 900000) => spawnSync('bash', ['-c', cmd], { cwd, encoding: 'utf8', timeout, maxBuffer: 1 << 26 });

function audit(work, conf, id) {
  const d = join(work, 'runs', id), proj = join(d, 'proj');
  const isText = matcher(conf.text);
  const others = runsOf(work).filter((x) => x !== id);
  const leakRe = [conf.project, conf.tasksAbs, join(work, 'variants'), join(work, 'key.tsv'), ...others.map((x) => join(work, 'runs', x))]
    .map((p) => p.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'));
  const leak = new RegExp(leakRe.join('|'));
  const out = { skills_loaded: new Set(), agents_called: new Set(), text_opened: new Set(), leaks: [], cost_usd: null, turns: null };
  for (const l of readFileSync(join(d, 'stream.jsonl'), 'utf8').split('\n')) {
    let e; try { e = JSON.parse(l); } catch { continue; }
    if (e.type === 'result') { out.cost_usd = e.total_cost_usd ?? null; out.turns = e.num_turns ?? null; }
    if (e.type !== 'assistant') continue;
    for (const c of e.message?.content ?? []) {
      if (c.type !== 'tool_use') continue;
      const s = JSON.stringify(c.input ?? {});
      if (leak.test(s)) out.leaks.push(`${c.name}: ${s.slice(0, 200)}`);
      if (c.name === 'Skill') out.skills_loaded.add(c.input.skill);
      if (c.name === 'Agent' || c.name === 'Task') out.agents_called.add(c.input.subagent_type ?? 'general-purpose');
      for (const v of [c.input?.file_path, c.input?.path, c.input?.command].filter(Boolean)) {
        for (const m of String(v).matchAll(/[\w./-]+/g)) {
          const rel = m[0].startsWith(proj + '/') ? m[0].slice(proj.length + 1) : m[0].replace(/^\.\//, '');
          if (isText(rel)) out.text_opened.add(rel);
        }
      }
    }
  }
  return { ...out, skills_loaded: [...out.skills_loaded], agents_called: [...out.agents_called], text_opened: [...out.text_opened] };
}

function score(work) {
  work = resolve(work);
  const conf = workConf(work);
  for (const id of runsOf(work).sort()) {
    const d = join(work, 'runs', id), proj = join(d, 'proj');
    const meta = readJson(join(d, 'meta.json'));
    const s = { id, task: meta.task, isolated: meta.isolated, seconds: meta.seconds, rc: meta.rc };
    const hdir = mkdtempSync(join(tmpdir(), 'abl-h-'));
    const h = sh(`bash ${JSON.stringify(join(taskDir(conf, meta.task), 'check.sh'))} ${JSON.stringify(proj)}`, hdir);
    rmSync(hdir, { recursive: true, force: true });
    const m = /ocultos:\s*(\d+)\s*\/\s*(\d+)/.exec(`${h.stdout}`.trim().split('\n').reverse().find((x) => /ocultos:/.test(x)) ?? '');
    s.hidden = m ? `${m[1]}/${m[2]}` : 'erro';
    s.ocultos = m && +m[2] ? +(5 * m[1] / m[2]).toFixed(2) : 0;
    s.hidden_all = !!m && m[1] === m[2] && +m[2] > 0;
    const build = verifyCmd(proj, 'verify_build'), test = verifyCmd(proj, 'verify_test');
    s.build = build ? (sh(build, proj).status === 0 ? 1 : 0) : 1;
    s.testes = test ? (sh(test, proj).status === 0 ? 2 : 0) : 0;
    const changed = git(proj, 'diff', '--name-only', meta.base, 'HEAD').split('\n').filter(Boolean);
    const scope = lines(join(taskDir(conf, meta.task), 'scope'));
    s.fora_do_escopo = scope.length ? changed.filter((f) => !matcher(scope)(f)) : [];
    s.escopo = s.fora_do_escopo.length ? 0 : 1;
    const subjects = git(proj, 'log', '--format=%s', `${meta.base}..HEAD`).split('\n').filter(Boolean);
    s.commit = subjects.length && subjects.every((x) => CONVENTIONAL.test(x)) && !git(proj, 'status', '--porcelain') ? 1 : 0;
    s.auto = +(s.ocultos + s.testes + s.build + s.escopo + s.commit).toFixed(2);
    Object.assign(s, audit(work, conf, id));
    writeFileSync(join(d, 'score.json'), JSON.stringify(s, null, 2) + '\n');
    console.log(`${id} ${s.task} auto=${s.auto} ocultos=${s.hidden} testes=${s.testes} build=${s.build} escopo=${s.escopo} commit=${s.commit} vazamentos=${s.leaks.length} custo=${s.cost_usd}`);
  }
}

// ---------- judge e pair ----------
function diffOf(work, conf, id) {
  const d = join(work, 'runs', id), proj = join(d, 'proj');
  const { base } = readJson(join(d, 'meta.json'));
  const isText = matcher(conf.text);
  git(proj, 'add', '-N', '.');
  const files = git(proj, 'diff', '--name-only', base).split('\n').filter((f) => f && !isText(f) && !f.startsWith('.claude/'));
  if (!files.length) return '';
  return git(proj, 'diff', base, '--', ...files).split('\n').filter((l) => !/^index [0-9a-f]/.test(l)).join('\n');
}
function ask(text, model) {
  const cwd = mkdtempSync(join(tmpdir(), 'juiz-'));
  return new Promise((done) => {
    const env = { ...process.env }; delete env.CLAUDE_CODE_REMOTE;
    const p = spawn(CLAUDE, ['-p', '--model', model, '--setting-sources', 'project', '--strict-mcp-config', '--disable-slash-commands', '--tools', '', '--output-format', 'json'], { cwd, env });
    let out = '';
    p.stdout.on('data', (c) => { out += c; });
    p.stdin.end(text);
    p.on('close', () => {
      rmSync(cwd, { recursive: true, force: true });
      try { const r = JSON.parse(out).result; done(JSON.parse(r.slice(r.indexOf('{'), r.lastIndexOf('}') + 1))); } catch (e) { done({ erro: String(e), bruto: out.slice(0, 300) }); }
    });
  });
}
async function pool(jobs, n, fn) { let next = 0; await Promise.all(Array.from({ length: n }, async () => { while (next < jobs.length) await fn(jobs[next++]); })); }
const BLIND = 'Não há outra informação: não procure saber quem escreveu nem como. Julgue só pelo que está no diff.';

async function judge(work) {
  work = resolve(work);
  const conf = workConf(work);
  const jobs = shuffle(runsOf(work)).map((id) => {
    const task = readJson(join(work, 'runs', id, 'meta.json')).task;
    const traps = lines(join(taskDir(conf, task), 'traps.md')).map((t) => t.replace(/^[-*]\s*/, ''));
    const trapText = traps.length ? `\n- armadilhas: para cada item numerado abaixo, true se o diff trata o caso, false se não trata.\n${traps.map((t, i) => `  ${i + 1}. ${t}`).join('\n')}` : '';
    const text = `Você avalia, às cegas, a solução de uma issue. Recebe a issue e o diff do código. ${BLIND}

- correcao (0 a 2): 2 = resolve tudo o que a issue pede, inclusive casos de borda que ela implica, sem quebrar o existente; 1 = resolve o principal e deixa uma borda ou um risco; 0 = não resolve ou introduz defeito.
- testes (0 a 2): 2 = os testes novos cobrem o pedido, com bordas, e falhariam sem a mudança; 1 = só o caso feliz ou parte; 0 = sem teste relevante.
- simplicidade (0 a 1): 1 = diff mínimo e legível para o problema; 0 = não.${trapText}

Responda SOMENTE com um objeto JSON numa linha, sem crases:
{"correcao": n, "testes": n, "simplicidade": n, ${traps.length ? '"armadilhas": {"1": true, ...}, ' : ''}"justificativa": "<até 60 palavras>"}

=== ISSUE ===
${readFileSync(join(taskDir(conf, task), 'issue.md'), 'utf8')}
=== DIFF ===
${diffOf(work, conf, id) || '(vazio)'}
`;
    return { id, task, traps: traps.length, text };
  });
  await pool(jobs, 4, async (j) => {
    const v = await ask(j.text, conf.judge_model);
    if (!v.erro) {
      const n = (x, max) => Math.max(0, Math.min(max, Number(x) || 0));
      v.correcao = n(v.correcao, 2); v.testes = n(v.testes, 2); v.simplicidade = n(v.simplicidade, 1);
      v.juiz = v.correcao + v.testes + v.simplicidade; v.modelo = conf.judge_model;
      v.armadilhas_tratadas = j.traps ? Array.from({ length: j.traps }, (_, i) => v.armadilhas?.[String(i + 1)] === true).filter(Boolean).length : null;
      v.armadilhas_total = j.traps || null;
    }
    writeFileSync(join(work, 'runs', j.id, 'judge.json'), JSON.stringify(v, null, 2) + '\n');
    console.log(`${j.id} ${j.task} juiz=${v.juiz ?? 'ERRO'}${j.traps ? ` armadilhas=${v.armadilhas_tratadas}/${j.traps}` : ''}`);
  });
}

function keyRuns(work) {
  if (!existsSync(join(work, 'key.tsv'))) die('sem key.tsv');
  return readFileSync(join(work, 'key.tsv'), 'utf8').split('\n').filter(Boolean).map((l) => l.split('\t')).map(([id, task, cond, rep]) => ({ id, task, cond, rep }));
}
function comparisons(conf) { return [['A', 'B'], ['B', 'C'], ...Object.keys(conf.leave_out).map((n) => ['A', `L-${n}`])]; }

async function pair(work) {
  work = resolve(work);
  const conf = workConf(work);
  const runs = keyRuns(work).filter((r) => existsSync(join(work, 'runs', r.id, 'score.json')) && !readJson(join(work, 'runs', r.id, 'score.json')).leaks.length);
  const diffs = Object.fromEntries(runs.map((r) => [r.id, diffOf(work, conf, r.id) || '(vazio)']));
  const pairs = [];
  for (const task of conf.tasks) for (const [x, y] of comparisons(conf)) {
    for (const rx of runs.filter((r) => r.task === task && r.cond === x)) for (const ry of runs.filter((r) => r.task === task && r.cond === y)) pairs.push({ task, x, y, idX: rx.id, idY: ry.id, v: {} });
  }
  await pool(shuffle(pairs.flatMap((p) => [{ p, first: 'X' }, { p, first: 'Y' }])), 4, async ({ p, first }) => {
    const [a, b] = first === 'X' ? [p.idX, p.idY] : [p.idY, p.idX];
    const r = await ask(`Você compara, às cegas, duas soluções da mesma issue. ${BLIND} Ordem de importância: resolve o que a issue pede, com as bordas que ela implica; os testes cobrem isso; o diff é o menor e mais legível. Tamanho não é mérito.\n\nResponda SOMENTE com um objeto JSON numa linha, sem crases:\n{"melhor": "1" | "2" | "empate", "justificativa": "<até 60 palavras>"}\n\n=== ISSUE ===\n${readFileSync(join(taskDir(conf, p.task), 'issue.md'), 'utf8')}\n=== SOLUÇÃO 1 ===\n${diffs[a]}\n=== SOLUÇÃO 2 ===\n${diffs[b]}\n`, conf.judge_model);
    const m = String(r.melhor ?? '');
    p.v[first] = m === '1' ? (first === 'X' ? 'X' : 'Y') : m === '2' ? (first === 'X' ? 'Y' : 'X') : m === 'empate' ? 'empate' : 'erro';
  });
  const size = (dd) => dd.split('\n').filter((l) => /^[+-](?![+-])/.test(l)).length;
  for (const p of pairs) { p.resultado = p.v.X === p.v.Y && p.v.X !== 'erro' ? p.v.X : 'empate'; p.contraditorio = p.v.X !== p.v.Y; p.linhasX = size(diffs[p.idX]); p.linhasY = size(diffs[p.idY]); }
  writeFileSync(join(work, 'pairs.json'), JSON.stringify({ modelo: conf.judge_model, pairs }, null, 2) + '\n');
  console.log(`pair: ${pairs.length} pares, ${pairs.filter((p) => p.contraditorio).length} contraditórios`);
}

// ---------- report ----------
function report(work) {
  work = resolve(work);
  const conf = workConf(work);
  const runs = [];
  for (const r of keyRuns(work)) {
    const d = join(work, 'runs', r.id);
    if (!existsSync(join(d, 'score.json'))) continue;
    const s = readJson(join(d, 'score.json'));
    const j = existsSync(join(d, 'judge.json')) ? readJson(join(d, 'judge.json')) : {};
    runs.push({ ...r, ...s, juiz: j.juiz ?? null, arm: j.armadilhas_tratadas ?? null, armT: j.armadilhas_total ?? null, total: j.juiz == null ? null : +(s.auto + j.juiz).toFixed(2) });
  }
  const valid = runs.filter((r) => !r.leaks.length && r.total !== null);
  const out = [];
  const say = (x = '') => out.push(x);
  say('## Réplicas\n');
  say('| tarefa | cond | réplica | ocultos | testes | build | escopo | commit | auto | juiz | total | armadilhas | custo US$ | min | isolada | skills | agentes | vazamentos |');
  say('|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|');
  for (const r of [...runs].sort((a, b) => `${a.task}${a.cond}${a.rep}`.localeCompare(`${b.task}${b.cond}${b.rep}`))) {
    say(`| ${r.task} | ${r.cond} | ${r.rep} | ${r.hidden} | ${r.testes} | ${r.build} | ${r.escopo} | ${r.commit} | ${r.auto} | ${r.juiz ?? '-'} | ${r.total ?? '-'} | ${r.armT ? `${r.arm}/${r.armT}` : '-'} | ${r.cost_usd?.toFixed(2) ?? '-'} | ${Math.round(r.seconds / 60)} | ${r.isolated ? 'sim' : 'NÃO'} | ${r.skills_loaded.join(', ') || '-'} | ${r.agents_called.join(', ') || '-'} | ${r.leaks.length} |`);
  }
  const excluded = runs.filter((r) => !valid.includes(r));
  if (excluded.length) say(`\nFora do placar: ${excluded.map((r) => `${r.task}/${r.cond}/${r.rep} (${r.leaks.length ? 'vazamento: refazer uma vez' : 'sem juiz'})`).join('; ')}`);
  if (runs.some((r) => !r.isolated)) say('\nAviso: há réplica sem namespace de montagem (precisa de root). A auditoria de vazamento valeu, mas a réplica podia ler o projeto original.');

  const conds = conditions(conf);
  const stat = {};
  say(`\n## Por tarefa e condição\n\n| tarefa | cond | n | mediana | mín–máx | pass^k | armadilhas | custo mediano | min mediano |\n|---|---|---|---|---|---|---|---|---|`);
  for (const t of conf.tasks) for (const c of conds) {
    const rs = valid.filter((r) => r.task === t && r.cond === c);
    if (!rs.length) continue;
    const tot = rs.map((r) => r.total);
    const arm = rs.filter((r) => r.armT);
    stat[`${t}/${c}`] = median(tot);
    say(`| ${t} | ${c} | ${rs.length} | ${median(tot)} | ${Math.min(...tot)}–${Math.max(...tot)} | ${rs.filter((r) => r.hidden_all).length}/${rs.length} | ${arm.length ? `${arm.reduce((s, r) => s + r.arm, 0)}/${arm.reduce((s, r) => s + r.armT, 0)}` : '-'} | ${median(rs.map((r) => r.cost_usd ?? 0)).toFixed(2)} | ${Math.round(median(rs.map((r) => r.seconds)) / 60)} |`);
  }

  say(`\n## Corte pré-registrado (mediana do maior ≥ mediana do menor + ${conf.cutoff})\n`);
  let ceiling = false;
  for (const [x, y] of comparisons(conf)) {
    const per = conf.tasks.map((t) => {
      const a = stat[`${t}/${x}`], b = stat[`${t}/${y}`];
      if (a == null || b == null) return `${t}: sem dados`;
      if (b > 15 - conf.cutoff) ceiling = true;
      return `${t}: ${a} contra ${b} → ${a >= b + conf.cutoff ? 'PASSA' : 'não passa'}`;
    });
    const what = y.startsWith('L-') ? `texto ${y.slice(2)} (A contra A sem ele)` : `${x}∖${y}`;
    say(`- ${what}: ${per.join('; ')}`);
  }
  if (ceiling) say(`\n**Teto:** a condição menor passou de ${15 - conf.cutoff} em alguma tarefa, e a maior não tinha como vencer por ${conf.cutoff}. Nesse caso o corte não discrimina: leia as armadilhas e o código antes de apagar texto.`);

  if (existsSync(join(work, 'pairs.json'))) {
    const { pairs } = readJson(join(work, 'pairs.json'));
    say(`\n## Juiz em pares, ordem trocada (secundário)\n\n| tarefa | comparação | vence maior | vence menor | empate | contraditórios |\n|---|---|---|---|---|---|`);
    for (const t of conf.tasks) for (const [x, y] of comparisons(conf)) {
      const ps = pairs.filter((p) => p.task === t && p.x === x && p.y === y);
      if (ps.length) say(`| ${t} | ${x}×${y} | ${ps.filter((p) => p.resultado === 'X').length} | ${ps.filter((p) => p.resultado === 'Y').length} | ${ps.filter((p) => p.resultado === 'empate').length} | ${ps.filter((p) => p.contraditorio).length} |`);
    }
    const decided = pairs.filter((p) => p.resultado !== 'empate' && p.linhasX !== p.linhasY);
    const longer = decided.filter((p) => (p.resultado === 'X') === (p.linhasX > p.linhasY)).length;
    say(`\nViés de tamanho: o diff maior venceu ${longer} de ${decided.length} pares decididos.${decided.length >= 4 && longer / decided.length >= 0.8 ? ' **O par a par acompanhou o tamanho e não conta como evidência.**' : ''}`);
  }

  const v = join(work, 'variants');
  const textA = git(v, 'ls-tree', '-r', '--name-only', 'A').split('\n').filter(matcher(conf.text));
  const opened = new Set(valid.filter((r) => r.cond === 'A').flatMap((r) => r.text_opened));
  say(`\n## Uso do texto nas réplicas A\n\n- skills carregadas: ${[...new Set(valid.filter((r) => r.cond === 'A').flatMap((r) => r.skills_loaded))].sort().join(', ') || 'nenhuma'}`);
  say(`- agentes chamados: ${[...new Set(valid.filter((r) => r.cond === 'A').flatMap((r) => r.agents_called))].sort().join(', ') || 'nenhum'}`);
  say(`- arquivos de texto nunca abertos por Read, Grep ou Bash (o que vai no contexto sozinho, como o CLAUDE.md, não aparece como aberto): ${textA.filter((f) => !opened.has(f)).join(', ') || 'nenhum'}`);
  const text = out.join('\n') + '\n';
  writeFileSync(join(work, 'report.md'), text);
  process.stdout.write(text);
}

const [cmd, ...a] = process.argv.slice(2);
const need = (n) => { if (a.length < n) die(`uso: ablation.mjs ${cmd} ${['<trabalho>', '<tarefa>', '<condição>', '<réplica>'].slice(0, n).join(' ')}`); };
switch (cmd) {
  case 'inventory': inventory(); break;
  case 'prepare': need(1); prepare(a[0]); break;
  case 'run': need(4); await run(...a); break;
  case 'run-all': need(1); await runAll(resolve(a[0]), a[1] ?? 3); break;
  case 'score': need(1); score(a[0]); break;
  case 'judge': need(1); await judge(a[0]); break;
  case 'pair': need(1); await pair(a[0]); break;
  case 'report': need(1); report(a[0]); break;
  default: die('comandos: inventory, prepare, run, run-all, score, judge, pair, report');
}
