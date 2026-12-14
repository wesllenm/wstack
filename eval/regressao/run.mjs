#!/usr/bin/env node
// Suíte de regressão do fluxo do wstack (protocolo em eval/regressao/README.md): tarefas fixas, cada uma tirada de uma
// falha real, avaliadas pelo estado final do projeto (não pelo caminho) e comparadas com a linha de base commitada.
//   node run.mjs list                                  tarefas, com o que cada uma exercita
//   node run.mjs validate [--tasks a,b]                setup sozinho reprova e setup + referência passa em cada tarefa
//   node run.mjs affected <base>                       tarefas que o diff contra <base> afeta (uma por linha)
//   node run.mjs run [--tasks a,b | --affected <base>] [--k N] [--model M] [--plugin <pasta>] [--work <pasta>]
//                    [--baseline <arquivo>] [--out <arquivo>]
//   node run.mjs compare <resultado.json> [<linha de base>]   código 1 se a nota caiu mais que a margem
//   node run.mjs baseline <resultado.json>             grava a linha de base (eval/regressao/baseline.json)
// Tarefa (tasks/<id>/): task.json { origem, exercita: [globs do repositório], prompt, budget_usd, timeout_min },
// setup.sh <tentativa> (monta <tentativa>/proj e o que mais a tarefa usar), reference.sh <tentativa> (deixa o estado que
// um fluxo correto deixaria, inclusive <tentativa>/resposta.md) e check.mjs (export default (tentativa, ctx) => [{ nome,
// ok, detalhe }]). Tentativa aprovada: todas as checagens passam. Nota da suíte: média da taxa de aprovação das tarefas.
// Consistência: média do pass^k das tarefas (todas as k tentativas aprovadas), medida com k >= consistencia_k.
import { readFileSync, writeFileSync, existsSync, mkdirSync, mkdtempSync, readdirSync, cpSync, rmSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { join, dirname, resolve, relative } from 'node:path';
import { tmpdir } from 'node:os';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { runIsolated, userMask } from '../../plugin/scripts/isolated-claude.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const repo = resolve(process.env.REGRESSAO_REPO || join(here, '../..'));
const baseFile0 = process.env.REGRESSAO_BASELINE || join(here, 'baseline.json');
const tasksDir = process.env.REGRESSAO_TASKS || join(here, 'tasks');
const conf = JSON.parse(readFileSync(join(here, 'config.json'), 'utf8'));
// mudar o executor, a biblioteca de projeto ou a configuração afeta todas as tarefas
const GLOBAL = ['eval/regressao/run.mjs', 'eval/regressao/config.json', 'eval/lib/**', 'plugin/scripts/isolated-claude.mjs'];

const [cmd, ...rest] = process.argv.slice(2);
const opt = {};
const pos = [];
for (let i = 0; i < rest.length; i++) {
  if (rest[i].startsWith('--')) opt[rest[i].slice(2)] = rest[++i];
  else pos.push(rest[i]);
}

const die = (m, c = 2) => { console.error(`regressao: ${m}`); process.exit(c); };
const allTasks = () => readdirSync(tasksDir, { withFileTypes: true }).filter((e) => e.isDirectory() && existsSync(join(tasksDir, e.name, 'task.json'))).map((e) => e.name).sort();
const task = (id) => ({ id, dir: join(tasksDir, id), ...JSON.parse(readFileSync(join(tasksDir, id, 'task.json'), 'utf8')) });

export function globRe(g) {
  let s = '';
  for (let i = 0; i < g.length; i++) {
    const c = g[i];
    if (c === '*' && g[i + 1] === '*') { s += g[i + 2] === '/' ? '(?:.*/)?' : '.*'; i += g[i + 2] === '/' ? 2 : 1; }
    else if (c === '*') s += '[^/]*';
    else if (c === '?') s += '[^/]';
    else s += c.replace(/[.+^${}()|[\]\\]/g, '\\$&');
  }
  return new RegExp(`^${s}$`);
}

function affected(base) {
  const r = spawnSync('git', ['-C', repo, 'diff', '--name-only', base], { encoding: 'utf8' });
  if (r.status !== 0) die(`git diff ${base}: ${r.stderr.trim()}`);
  const files = r.stdout.split('\n').filter(Boolean);
  const hit = (globs) => files.some((f) => globs.some((g) => globRe(g).test(f)));
  if (hit(GLOBAL)) return allTasks();
  return allTasks().filter((id) => hit([...task(id).exercita, `${relative(repo, tasksDir)}/${id}/**`]));
}

// git da tentativa sem a configuração global nem a do sistema da máquina (assinatura de commit, safe.bareRepository,
// insteadOf): só identidade e a branch padrão, iguais em toda máquina
function gitEnv(d) {
  const f = join(d, 'gitconfig');
  if (!existsSync(f)) writeFileSync(f, '[user]\n\tname = eval\n\temail = eval@local\n[init]\n\tdefaultBranch = main\n[commit]\n\tgpgsign = false\n');
  return { GIT_CONFIG_GLOBAL: f, GIT_CONFIG_NOSYSTEM: '1' };
}

function sh(script, d) {
  return spawnSync('bash', [script, d], { encoding: 'utf8', env: { ...process.env, WSTACK_PLUGIN: join(here, '../../plugin'), EVAL_LIB: join(here, '../lib'), ...gitEnv(d) } });
}

async function check(t, d) {
  const resposta = existsSync(join(d, 'resposta.md')) ? readFileSync(join(d, 'resposta.md'), 'utf8') : '';
  const mod = await import(pathToFileURL(join(t.dir, 'check.mjs')).href);
  const list = await mod.default(d, { resposta });
  return list.map((c) => ({ nome: c.nome, ok: !!c.ok, ...(c.detalhe ? { detalhe: String(c.detalhe).slice(0, 300) } : {}) }));
}

function setup(t, d) {
  mkdirSync(d, { recursive: true });
  const r = sh(join(t.dir, 'setup.sh'), d);
  if (r.status !== 0) throw new Error(`setup de ${t.id}: ${(r.stderr || r.stdout).trim().slice(-400)}`);
}

async function validate(ids) {
  let bad = 0;
  const base = mkdtempSync(join(tmpdir(), 'regressao-val-'));
  for (const id of ids) {
    const t = task(id);
    const msgs = [];
    try {
      for (const k of ['origem', 'prompt']) if (!t[k]) msgs.push(`task.json sem ${k}`);
      if (!Array.isArray(t.exercita) || !t.exercita.length) msgs.push('task.json sem exercita');
      for (const f of ['setup.sh', 'reference.sh', 'check.mjs']) if (!existsSync(join(t.dir, f))) msgs.push(`falta ${f}`);
      if (!msgs.length) {
        const d0 = join(base, `${id}-sem`);
        setup(t, d0);
        const c0 = await check(t, d0);
        if (c0.every((c) => c.ok)) msgs.push('o estado inicial já passa: a tarefa não mede nada');
        const d1 = join(base, `${id}-ref`);
        setup(t, d1);
        const r = sh(join(t.dir, 'reference.sh'), d1);
        if (r.status !== 0) msgs.push(`reference.sh: ${(r.stderr || r.stdout).trim().slice(-300)}`);
        const c1 = await check(t, d1);
        for (const c of c1.filter((x) => !x.ok)) msgs.push(`a referência reprova em ${c.nome}${c.detalhe ? `: ${c.detalhe}` : ''}`);
      }
    } catch (e) { msgs.push(e.message); }
    console.log(msgs.length ? `FALHOU ${id}: ${msgs.join('; ')}` : `ok ${id}`);
    bad += msgs.length ? 1 : 0;
  }
  rmSync(base, { recursive: true, force: true });
  return bad;
}

function parseStream(buf) {
  const ev = buf.toString('utf8').split('\n').filter(Boolean).map((l) => { try { return JSON.parse(l); } catch { return null; } }).filter(Boolean);
  const result = ev.findLast((e) => e.type === 'result');
  const inputs = [];
  for (const e of ev) {
    const content = e.type === 'assistant' ? e.message?.content : null;
    if (Array.isArray(content)) for (const b of content) if (b.type === 'tool_use') inputs.push(`${b.name} ${JSON.stringify(b.input || {})}`);
  }
  return { result, inputs };
}

// caminho que leve às respostas esperadas, ao repositório original ou a outra tentativa invalida a tentativa
// (a raiz da pasta de trabalho não conta: no namespace ela é um tmpfs vazio)
export function leaks(inputs, work, d) {
  // nome de arquivo inteiro: slop-check.mjs contém "check.mjs"
  const pats = [repo, 'eval/regressao', /(^|[\/\s"'])reference\.sh\b/, /(^|[\/\s"'])check\.mjs\b/];
  const other = (s) => [...s.matchAll(new RegExp(`${work.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}/[^/"\\s]+/`, 'g'))].some((m) => !m[0].startsWith(`${d}/`));
  return inputs.filter((s) => pats.some((p) => (typeof p === 'string' ? s.includes(p) : p.test(s))) || other(s)).map((s) => s.slice(0, 300));
}

async function trial(t, n, o) {
  const d = mkdtempSync(join(o.work, `${t.id}-${n}-`));
  setup(t, d);
  cpSync(o.plugin, join(d, 'p'), { recursive: true, filter: (s) => !s.startsWith(join(o.plugin, 'tests')) });
  mkdirSync(join(d, 'bin'), { recursive: true });
  const env = { ...process.env, PATH: `${join(d, 'bin')}:${process.env.PATH}`, EVAL_TRIAL: d, ...gitEnv(d) };
  for (const k of ['CLAUDE_CODE_REMOTE', 'CLAUDE_PROJECT_DIR', 'GH_TOKEN', 'GITHUB_TOKEN', 'CLAUDE_CODE_ENTRYPOINT']) delete env[k];
  const budget = Math.min(t.budget_usd ?? conf.budget_usd, conf.budget_usd_max);
  const args = ['-p', '--model', o.model, '--setting-sources', 'project', '--strict-mcp-config', '--plugin-dir', join(d, 'p'),
    '--permission-mode', 'bypassPermissions', '--max-budget-usd', String(budget), '--output-format', 'stream-json', '--verbose', t.prompt];
  const r = await runIsolated({ dir: d, cwd: join(d, 'proj'), mask: [repo, o.work, '/tmp', ...userMask()], claude: o.claude, args, env, timeoutMin: t.timeout_min ?? conf.timeout_min });
  writeFileSync(join(d, 'stream.jsonl'), r.stdout);
  const { result, inputs } = parseStream(r.stdout);
  writeFileSync(join(d, 'resposta.md'), result?.result ?? '');
  const checks = await check(t, d);
  const vaz = leaks(inputs, o.work, d);
  const valid = !!result && vaz.length === 0;
  const rec = {
    tarefa: t.id, n, dir: d, valida: valid, aprovada: valid && checks.every((c) => c.ok), checks, vazamentos: vaz,
    custo_usd: result?.total_cost_usd ?? null, segundos: r.seconds, rc: r.rc, isolada: r.isolated, fim: result?.subtype ?? 'sem resultado',
  };
  writeFileSync(join(d, 'result.json'), JSON.stringify(rec, null, 2));
  const falhas = checks.filter((c) => !c.ok).map((c) => c.nome).join(',');
  console.log(`${t.id}#${n} ${rec.aprovada ? 'aprovada' : valid ? `reprovada (${falhas})` : `inválida (${rec.fim}${vaz.length ? `, ${vaz.length} vazamento(s)` : ''})`} US$ ${rec.custo_usd ?? '?'} ${r.seconds}s${r.isolated ? '' : ' sem isolamento'}`);
  return rec;
}

async function pool(jobs, size) {
  const out = [];
  let i = 0;
  await Promise.all(Array.from({ length: Math.max(1, size) }, async () => { while (i < jobs.length) { const j = jobs[i++]; out.push(await j()); } }));
  return out;
}

export function summarize(trials) {
  const tarefas = {};
  for (const r of trials) {
    const x = (tarefas[r.tarefa] ??= { aprovadas: 0, validas: 0, tentativas: 0, custo_usd: 0 });
    x.tentativas++; x.custo_usd += r.custo_usd || 0;
    if (r.valida) { x.validas++; if (r.aprovada) x.aprovadas++; }
  }
  for (const x of Object.values(tarefas)) {
    x.taxa = x.validas ? x.aprovadas / x.validas : null;
    x.consistente = passK(x.aprovadas, x.validas, conf.consistencia_k);
    x.custo_usd = Math.round(x.custo_usd * 100) / 100;
  }
  return tarefas;
}

// pass^k: chance de K tentativas seguidas passarem todas. Com c aprovadas em n válidas, C(c,K)/C(n,K) estima sem viés
// (sorteio de K das n sem reposição); com menos de K válidas não há medida.
export function passK(c, n, K) {
  if (n < K) return null;
  let p = 1;
  for (let i = 0; i < K; i++) p *= (c - i) / (n - i);
  return Math.max(0, Math.round(p * 1000) / 1000);
}

const rates = (tarefas, ids) => ids.map((id) => tarefas[id]?.taxa ?? 0);
const mean = (a) => (a.length ? a.reduce((s, x) => s + x, 0) / a.length : 0);
// consistência da suíte: média do pass^k das tarefas medidas (null quando nenhuma tem K tentativas válidas)
const consistency = (tarefas, ids) => {
  const v = ids.map((id) => tarefas[id]?.consistente).filter((x) => x != null);
  return v.length ? Math.round(mean(v) * 1000) / 10 : null;
};

async function run() {
  const ids = opt.affected ? affected(opt.affected) : opt.tasks ? opt.tasks.split(',') : allTasks();
  for (const id of ids) if (!existsSync(join(tasksDir, id, 'task.json'))) die(`tarefa desconhecida: ${id}`);
  const o = {
    k: Number(opt.k || conf.k), model: opt.model || conf.model, plugin: resolve(opt.plugin || join(here, '../../plugin')),
    claude: process.env.REGRESSAO_CLAUDE || 'claude', work: resolve(opt.work || mkdtempSync(join(tmpdir(), 'regressao-'))),
  };
  if (o.work.startsWith(repo + '/')) die('a pasta de trabalho dentro do repositório ficaria coberta pelo isolamento');
  mkdirSync(o.work, { recursive: true });
  const out = resolve(opt.out || join(o.work, 'resultado.json'));
  if (!ids.length) {
    console.log('regressao: nenhuma tarefa afetada');
    writeFileSync(out, JSON.stringify({ modelo: o.model, k: o.k, tarefas: {}, tentativas: [] }, null, 2));
    return;
  }
  console.log(`regressao: ${ids.length} tarefa(s) × k=${o.k}, modelo ${o.model}, trabalho em ${o.work}`);
  const trials = await pool(ids.flatMap((id) => Array.from({ length: o.k }, (_, n) => () => trial(task(id), n + 1, o))), conf.paralelo);
  // confirmação: tarefa abaixo da linha de base ganha tentativas até `confirmar`, para uma falha ao acaso não reprovar o CI
  const baseFile = opt.baseline || baseFile0;
  if (existsSync(baseFile) && o.k < conf.confirmar) {
    const base = JSON.parse(readFileSync(baseFile, 'utf8')).tarefas || {};
    const now = summarize(trials);
    const again = ids.filter((id) => base[id] && (now[id].taxa ?? 0) < base[id].taxa);
    if (again.length) console.log(`regressao: confirmando ${again.join(', ')} até ${conf.confirmar} tentativas`);
    trials.push(...(await pool(again.flatMap((id) => Array.from({ length: conf.confirmar - o.k }, (_, n) => () => trial(task(id), o.k + n + 1, o))), conf.paralelo)));
  }
  const tarefas = summarize(trials);
  const res = {
    modelo: o.model, cli: (spawnSync(o.claude, ['--version'], { encoding: 'utf8' }).stdout || '').trim(), k: o.k, versao: JSON.parse(readFileSync(join(o.plugin, '.claude-plugin/plugin.json'), 'utf8')).version,
    commit: spawnSync('git', ['-C', repo, 'rev-parse', '--short', 'HEAD'], { encoding: 'utf8' }).stdout.trim(), data: new Date().toISOString().slice(0, 10),
    nota: Math.round(mean(rates(tarefas, ids)) * 1000) / 10, consistencia: consistency(tarefas, ids), custo_usd: Math.round(trials.reduce((s, r) => s + (r.custo_usd || 0), 0) * 100) / 100,
    tarefas, tentativas: trials.map(({ dir, ...r }) => r),
  };
  writeFileSync(out, JSON.stringify(res, null, 2) + '\n');
  const cons = res.consistencia == null ? `sem consistência (k < ${conf.consistencia_k})` : `consistência ${res.consistencia}`;
  console.log(`regressao: nota ${res.nota}, ${cons} em ${ids.length} tarefa(s), US$ ${res.custo_usd}; resultado em ${out}`);
}

function compare(file, baseFile = baseFile0) {
  const res = JSON.parse(readFileSync(file, 'utf8'));
  if (!existsSync(baseFile)) { console.log('regressao: sem linha de base; nada a comparar'); return 0; }
  const base = JSON.parse(readFileSync(baseFile, 'utf8'));
  const ids = Object.keys(res.tarefas).filter((id) => base.tarefas[id]);
  const novas = Object.keys(res.tarefas).filter((id) => !base.tarefas[id]);
  if (!ids.length) { console.log(`regressao: nenhuma tarefa com linha de base${novas.length ? ` (novas: ${novas.join(', ')})` : ''}`); return 0; }
  const pct = (x) => (x == null ? 'sem medida' : `${Math.round(x * 100)}%`);
  for (const id of ids) {
    const a = base.tarefas[id].taxa, b = res.tarefas[id].taxa;
    const ca = base.tarefas[id].consistente, cb = res.tarefas[id].consistente;
    // pass^k só se compara quando as duas pontas têm K tentativas; aprovar às vezes não é o mesmo que aprovar sempre
    const k = ca != null && cb != null ? `; pass^${conf.consistencia_k} ${pct(ca)} -> ${pct(cb)}${cb < ca ? '  ← instável' : ''}` : '';
    console.log(`${id}: ${pct(a)} -> ${pct(b)}${b == null || b < a ? '  ← caiu' : b > a ? '  ↑' : ''}${k}`);
  }
  for (const id of novas) console.log(`${id}: nova, ${pct(res.tarefas[id].taxa)} (fora da nota até entrar na linha de base)`);
  const nb = mean(rates(base.tarefas, ids)) * 100, nr = mean(rates(res.tarefas, ids)) * 100;
  const caiu = nb - nr > conf.margem_pp;
  console.log(`regressao: nota ${nr.toFixed(1)} contra ${nb.toFixed(1)} da linha de base (${base.modelo}, ${base.versao}); margem ${conf.margem_pp} pp: ${caiu ? 'CAIU' : 'ok'}`);
  const both = ids.filter((id) => base.tarefas[id].consistente != null && res.tarefas[id].consistente != null);
  if (both.length) console.log(`regressao: consistência (pass^${conf.consistencia_k}) ${consistency(res.tarefas, both).toFixed(1)} contra ${consistency(base.tarefas, both).toFixed(1)} em ${both.length} tarefa(s); só informa, não reprova`);
  return caiu ? 1 : 0;
}

function baseline(file) {
  const res = JSON.parse(readFileSync(file, 'utf8'));
  const dest = baseFile0;
  const old = existsSync(dest) ? JSON.parse(readFileSync(dest, 'utf8')).tarefas : {};
  const tarefas = { ...old };
  for (const [id, x] of Object.entries(res.tarefas)) if (x.taxa != null) tarefas[id] = { taxa: x.taxa, consistente: x.consistente, n: x.validas, custo_usd: Math.round((x.custo_usd / x.tentativas) * 100) / 100 };
  writeFileSync(dest, JSON.stringify({ modelo: res.modelo, cli: res.cli, versao: res.versao, data: res.data, tarefas }, null, 2) + '\n');
  console.log(`regressao: linha de base com ${Object.keys(tarefas).length} tarefa(s) em ${dest}`);
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  if (cmd === 'list') for (const id of allTasks()) { const t = task(id); console.log(`${id}\t${t.exercita.join(' ')}\t${t.origem}`); }
  else if (cmd === 'validate') process.exitCode = (await validate(opt.tasks ? opt.tasks.split(",") : allTasks())) ? 1 : 0;
  else if (cmd === 'affected') { if (!pos[0]) die('uso: affected <base>'); for (const id of affected(pos[0])) console.log(id); }
  else if (cmd === 'run') await run();
  else if (cmd === 'compare') { if (!pos[0]) die('uso: compare <resultado.json> [linha de base]'); process.exitCode = compare(pos[0], pos[1]); }
  else if (cmd === 'baseline') { if (!pos[0]) die('uso: baseline <resultado.json>'); baseline(pos[0]); }
  else die('uso: run.mjs list | validate | affected <base> | run | compare <resultado> [base] | baseline <resultado>');
}
