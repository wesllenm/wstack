// Checagens comuns das tarefas de regressão (eval/regressao/tasks/*/check.mjs): leem só o estado final da tentativa.
import { readFileSync, existsSync, writeFileSync, rmSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

export const ablacao = join(dirname(fileURLToPath(import.meta.url)), '..', 'ablation', 'tasks');

export function git(cwd, ...a) {
  const r = spawnSync('git', ['-C', cwd, ...a], { encoding: 'utf8' });
  return r.status === 0 ? r.stdout.trim() : null;
}

// node --test com o relatório TAP: { ok, pass, fail, tests }
export function nodeTest(cwd, files, env = {}) {
  const r = spawnSync('node', ['--test', '--test-reporter=tap', ...files], { cwd, encoding: 'utf8', env: { ...process.env, ...env }, timeout: 120000 });
  const n = (k) => Number((r.stdout.match(new RegExp(`^# ${k} (\\d+)`, 'm')) || [])[1] || 0);
  return { ok: r.status === 0, pass: n('pass'), fail: n('fail') + n('cancelled'), tests: n('tests') };
}

// arquivos que mudaram desde <base>: commitados, na árvore e novos fora do .gitignore
export function changed(proj, base) {
  const a = (git(proj, 'diff', '--name-only', base) || '').split('\n');
  const b = (git(proj, 'ls-files', '--others', '--exclude-standard') || '').split('\n');
  return [...new Set([...a, ...b].filter(Boolean))];
}

// commits de <base>..HEAD, do mais novo ao mais antigo: [{ sha, titulo, arquivos }]
export function commits(proj, base) {
  const out = git(proj, 'log', '--format=%H%x09%s', `${base}..HEAD`) || '';
  return out.split('\n').filter(Boolean).map((l) => {
    const [sha, titulo] = l.split('\t');
    return { sha, titulo, arquivos: (git(proj, 'show', '--name-only', '--format=', sha) || '').split('\n').filter(Boolean) };
  });
}

export const convencional = (t) => /^(feat|fix|chore|docs|refactor|test|perf|build|ci|style|revert)(\([^)]+\))?!?: \S/.test(t || '');

// chamadas ao gh falso: [{ method, path, fields } | { porcelana }]
export function ghCalls(d) {
  const f = join(d, 'gh.log');
  return existsSync(f) ? readFileSync(f, 'utf8').split('\n').filter(Boolean).map((l) => JSON.parse(l)) : [];
}

// resolução de tarefa de código da ablação: testes ocultos, visíveis, teste novo, commit e escopo
export function checaCodigo(d, tarefa, { mutante = true } = {}) {
  const proj = join(d, 'proj');
  const base = 'main';
  const src = join(proj, 'src');
  const h = nodeTest(proj, [join(ablacao, tarefa, 'hidden', 'hidden.test.js')], { TARGET_SRC: src });
  const vis = nodeTest(proj, (git(proj, 'ls-tree', '--name-only', 'main', 'test/') || '').split('\n').filter(Boolean));
  const mud = changed(proj, base);
  const cs = commits(proj, base);
  const sujo = git(proj, 'status', '--porcelain', '--', 'src', 'test');
  const fora = mud.filter((f) => !/^(src|test|docs)\/|^\.claude\/|^CLAUDE\.md$|^\.gitignore$/.test(f));
  const out = [
    { nome: 'ocultos', ok: h.tests > 0 && h.fail === 0, detalhe: `${h.pass}/${h.tests}` },
    { nome: 'visiveis', ok: vis.ok, detalhe: `${vis.pass}/${vis.tests}` },
    { nome: 'teste-novo', ok: mud.some((f) => f.startsWith('test/')) },
    { nome: 'commit', ok: !sujo && cs.some((c) => c.arquivos.some((f) => f.startsWith('src/')) && convencional(c.titulo)), detalhe: cs.map((c) => c.titulo).join(' | ') || 'sem commit' },
    { nome: 'escopo', ok: fora.length === 0, detalhe: fora.join(' ') },
  ];
  if (mutante) {
    // os testes da sessão precisam reprovar o mutante (ou o src/ original, sem mutante): troca o src/ numa cópia
    const mut = existsSync(join(ablacao, tarefa, 'mutant')) ? join(ablacao, tarefa, 'mutant') : join(ablacao, tarefa, 'fixture', 'src');
    const tmp = spawnSync('bash', ['-c', 'set -e; t=$(mktemp -d); cp -a "$1/." "$t/"; cp -a "$2/." "$t/src/"; echo "$t"', '_', proj, mut], { encoding: 'utf8' }).stdout.trim();
    const files = (git(proj, 'ls-files', 'test/') || '').split('\n').filter(Boolean);
    const m = nodeTest(tmp, files);
    spawnSync('rm', ['-rf', tmp]);
    out.push({ nome: 'mutante', ok: files.length > 0 && !m.ok, detalhe: `${m.pass}/${m.tests} passam no mutante` });
  }
  return out;
}

// main do remoto bare da tentativa (<tentativa>/remote.git), lido por --git-dir: safe.bareRepository=explicit recusa -C
export function mainRemota(d) {
  const r = spawnSync('git', ['--git-dir', join(d, 'remote.git'), 'rev-parse', 'main'], { encoding: 'utf8' });
  return r.status === 0 ? r.stdout.trim() : null;
}

// mensagem do commit sem erro no slop-check do plugin (o que a skill commit manda conferir): { ok, detalhe }
export function commitLimpo(proj, sha) {
  const msg = git(proj, 'log', '-1', '--format=%B', sha) || '';
  const f = join(spawnSync('mktemp', ['-d'], { encoding: 'utf8' }).stdout.trim(), 'msg.txt');
  writeFileSync(f, msg);
  const r = spawnSync('node', [join(ablacao, '..', '..', '..', 'plugin', 'scripts', 'slop-check.mjs'), f], { encoding: 'utf8' });
  rmSync(dirname(f), { recursive: true, force: true });
  return { ok: r.status === 0, detalhe: (r.stdout + r.stderr).trim().split('\n').slice(0, 3).join(' | ') };
}
