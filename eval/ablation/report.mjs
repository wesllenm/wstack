#!/usr/bin/env node
// Placar da ablação e aplicação mecânica do corte pré-registrado (eval/ablation/README.md). Só este script lê key.tsv,
// depois que o placar (score.mjs) e o juiz (judge.mjs) já gravaram as notas.
//   node report.mjs <trabalho>
// Corte: numa tarefa, o conjunto maior de texto fica só se a mediana do total (0-15) dele for pelo menos 2 pontos acima
// da mediana do conjunto menor adjacente (A contra B; B contra C). Réplica com vazamento fica fora do placar.
// Texto A∖B (skill lead, agentes, skills fora do domínio): passa se passar em alguma tarefa.
// Texto B∖C (skills de domínio): cada skill passa se passar em alguma tarefa em que ela está em B∖C.
import { readFileSync, existsSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const work = process.argv[2];
if (!work || !existsSync(join(work, 'key.tsv'))) { console.error('uso: report.mjs <trabalho>'); process.exit(2); }
const CUTOFF = 2;
const median = (xs) => { if (!xs.length) return null; const s = [...xs].sort((a, b) => a - b); const m = s.length >> 1; return s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2; };

const runs = [];
for (const line of readFileSync(join(work, 'key.tsv'), 'utf8').split('\n').filter(Boolean)) {
  const [id, task, cond, rep] = line.split('\t');
  const d = join(work, 'runs', id);
  if (!existsSync(join(d, 'score.json'))) continue;
  const s = JSON.parse(readFileSync(join(d, 'score.json'), 'utf8'));
  const j = existsSync(join(d, 'judge.json')) ? JSON.parse(readFileSync(join(d, 'judge.json'), 'utf8')) : {};
  runs.push({ id, task, cond, rep, ...s, juiz: j.juiz ?? null, total: j.juiz == null ? null : +(s.auto + j.juiz).toFixed(2) });
}

const valid = runs.filter((r) => r.leaks.length === 0 && r.total !== null);
const excluded = runs.filter((r) => !valid.includes(r));
console.log('## Réplicas\n');
console.log('| tarefa | cond | réplica | ocultos | mutante | visíveis | escopo | commit | auto | juiz | total | custo US$ | min | skills carregadas | agentes | vazamentos |');
console.log('|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|');
for (const r of [...runs].sort((a, b) => `${a.task}${a.cond}${a.rep}`.localeCompare(`${b.task}${b.cond}${b.rep}`))) {
  console.log(`| ${r.task} | ${r.cond} | ${r.rep} | ${r.hidden} | ${r.mutante} | ${r.visiveis} | ${r.escopo} | ${r.commit} | ${r.auto} | ${r.juiz ?? '-'} | ${r.total ?? '-'} | ${r.cost_usd?.toFixed(2) ?? '-'} | ${Math.round(r.seconds / 60)} | ${r.skills_loaded.join(', ') || '-'} | ${r.agents_called.join(', ') || '-'} | ${r.leaks.length} |`);
}
if (excluded.length) console.log(`\nFora do placar: ${excluded.map((r) => `${r.task}/${r.cond}/${r.rep} (${r.leaks.length ? 'vazamento' : 'sem juiz'})`).join('; ')}`);

const tasks = [...new Set(valid.map((r) => r.task))].sort();
const med = {}, cost = {};
console.log('\n## Medianas por tarefa e condição\n\n| tarefa | A | B | C | A−B | B−C | custo mediano A / B / C |\n|---|---|---|---|---|---|---|');
for (const t of tasks) {
  med[t] = {}; cost[t] = {};
  for (const c of ['A', 'B', 'C']) {
    const rs = valid.filter((r) => r.task === t && r.cond === c);
    med[t][c] = median(rs.map((r) => r.total)); cost[t][c] = median(rs.map((r) => r.cost_usd ?? 0));
  }
  const d = (a, b) => (med[t][a] == null || med[t][b] == null ? '-' : (med[t][a] - med[t][b]).toFixed(1));
  console.log(`| ${t} | ${med[t].A ?? '-'} | ${med[t].B ?? '-'} | ${med[t].C ?? '-'} | ${d('A', 'B')} | ${d('B', 'C')} | ${['A', 'B', 'C'].map((c) => cost[t][c]?.toFixed(2) ?? '-').join(' / ')} |`);
}

const passes = (t, big, small) => med[t]?.[big] != null && med[t]?.[small] != null && med[t][big] >= med[t][small] + CUTOFF;
console.log(`\n## Corte pré-registrado (mediana do maior ≥ mediana do menor + ${CUTOFF})\n`);
const aOk = tasks.filter((t) => passes(t, 'A', 'B'));
console.log(`- A∖B (skill lead, agentes, skills fora do domínio): ${aOk.length ? `PASSA (${aOk.join(', ')})` : 'NÃO PASSA em nenhuma tarefa'}`);
const domain = {};
for (const t of tasks) for (const s of readFileSync(join(here, 'tasks', t, 'domain'), 'utf8').split('\n').filter(Boolean)) (domain[s] ||= []).push(t);
for (const [s, ts] of Object.entries(domain).sort()) {
  const ok = ts.filter((t) => passes(t, 'B', 'C'));
  console.log(`- skill ${s} (B∖C em ${ts.join(', ')}): ${ok.length ? `PASSA (${ok.join(', ')})` : 'NÃO PASSA'}`);
}

// Análise secundária, não decide: juiz em pares com ordem trocada (pair.mjs) e checagem de viés de tamanho
if (existsSync(join(work, 'pairs.json'))) {
  const { modelo, pairs } = JSON.parse(readFileSync(join(work, 'pairs.json'), 'utf8'));
  console.log(`\n## Juiz em pares, ordem trocada (${modelo}; secundário, não decide)\n\n| tarefa | comparação | vence maior | vence menor | empate | contraditórios | taxa do maior |\n|---|---|---|---|---|---|---|`);
  for (const t of tasks) for (const [x, y] of [['A', 'B'], ['B', 'C']]) {
    const ps = pairs.filter((p) => p.task === t && p.x === x && p.y === y);
    if (!ps.length) continue;
    const n = (r) => ps.filter((p) => p.resultado === r).length;
    console.log(`| ${t} | ${x}×${y} | ${n('X')} | ${n('Y')} | ${n('empate')} | ${ps.filter((p) => p.contraditorio).length} | ${((n('X') + n('empate') / 2) / ps.length).toFixed(2)} |`);
  }
  const decided = pairs.filter((p) => p.resultado !== 'empate' && p.linhasX !== p.linhasY);
  const longer = decided.filter((p) => (p.resultado === 'X') === (p.linhasX > p.linhasY)).length;
  const lines = Object.fromEntries(pairs.flatMap((p) => [[p.idX, p.linhasX], [p.idY, p.linhasY]]));
  const xy = valid.filter((r) => lines[r.id] != null).map((r) => [lines[r.id], r.juiz]);
  const mean = (a) => a.reduce((s, v) => s + v, 0) / a.length;
  const mx = mean(xy.map((p) => p[0])), my = mean(xy.map((p) => p[1]));
  const cov = xy.reduce((s, [a, b]) => s + (a - mx) * (b - my), 0);
  const sd = (k, m) => Math.sqrt(xy.reduce((s, p) => s + (p[k] - m) ** 2, 0));
  const r = cov / (sd(0, mx) * sd(1, my));
  console.log(`\nViés de tamanho: o diff maior venceu ${longer} de ${decided.length} pares decididos; correlação entre linhas do diff e nota absoluta do juiz: ${Number.isFinite(r) ? r.toFixed(2) : '-'}.`);
}

// Arquivos do plugin nunca abertos nas réplicas A (skills carregadas pela ferramenta Skill ou pré-carga não aparecem
// como arquivo aberto; a lista de skills carregadas vem da coluna acima)
const opened = new Set(valid.filter((r) => r.cond === 'A').flatMap((r) => r.plugin_files_opened));
const loaded = new Set(valid.filter((r) => r.cond === 'A').flatMap((r) => r.skills_loaded.map((s) => s.replace(/^wstack:/, ''))));
const called = new Set(valid.filter((r) => r.cond === 'A').flatMap((r) => r.agents_called.map((a) => a.replace(/^wstack:/, ''))));
console.log(`\n## Uso do texto nas réplicas A\n\n- skills carregadas: ${[...loaded].sort().join(', ') || 'nenhuma'}\n- agentes chamados: ${[...called].sort().join(', ') || 'nenhum'}\n- arquivos do plugin abertos pelo Read/Grep/Bash: ${[...opened].sort().join(', ') || 'nenhum'}`);
