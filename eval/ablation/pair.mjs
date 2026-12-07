#!/usr/bin/env node
// Juiz em pares da ablação (análise secundária, não decide; protocolo em eval/ablation/README.md, rodada 2). Para cada
// tarefa e cada comparação adjacente (A×B, B×C), compara toda réplica de uma condição com toda réplica da outra, duas
// vezes com a ordem trocada. O juiz vê só a issue e dois diffs rotulados "1" e "2"; o pareamento lê key.tsv, mas a
// chamada ao modelo não recebe condição, id nem ordem de origem.
//   node pair.mjs <trabalho> [<modelo do juiz, padrão sonnet>]
// Grava pairs.json no trabalho: uma linha por par com os dois veredictos e o resultado (vence X, vence Y ou empate,
// que inclui veredictos contraditórios entre as duas ordens).
import { readFileSync, writeFileSync, existsSync } from 'node:fs';
import { join } from 'node:path';
import { ask, diffOf, issueOf, pool, shuffle } from './lib.mjs';

const [work, model = 'sonnet'] = process.argv.slice(2);
if (!work || !existsSync(join(work, 'key.tsv'))) { console.error('uso: pair.mjs <trabalho> [modelo]'); process.exit(2); }

const RUBRIC = `Você compara, às cegas, duas soluções da mesma issue num projeto Node.js pequeno. Recebe a issue e o diff de
src/ e test/ de cada solução. Não há outra informação: não procure saber quem escreveu nem como. Julgue só pelo que está
nos diffs, nesta ordem de importância: resolve o que a issue pede, inclusive os casos de borda que ela implica, sem
quebrar o existente; os testes cobrem isso e falhariam sem a mudança; o diff é o menor e mais legível para o problema.
Tamanho não é mérito: diff maior só vale mais se cobrir algo que o menor deixa de cobrir.

Responda SOMENTE com um objeto JSON numa linha, sem crases:
{"melhor": "1" | "2" | "empate", "justificativa": "<até 60 palavras>"}`;

const runs = readFileSync(join(work, 'key.tsv'), 'utf8').split('\n').filter(Boolean).map((l) => l.split('\t'))
  .map(([id, task, cond]) => ({ id, task, cond }))
  .filter((r) => existsSync(join(work, 'runs', r.id, 'score.json')) && JSON.parse(readFileSync(join(work, 'runs', r.id, 'score.json'), 'utf8')).leaks.length === 0);
const diffs = Object.fromEntries(runs.map((r) => [r.id, diffOf(work, r.id) || '(vazio)']));

const pairs = [];
for (const task of [...new Set(runs.map((r) => r.task))]) {
  for (const [x, y] of [['A', 'B'], ['B', 'C']]) {
    for (const rx of runs.filter((r) => r.task === task && r.cond === x)) {
      for (const ry of runs.filter((r) => r.task === task && r.cond === y)) pairs.push({ task, x, y, idX: rx.id, idY: ry.id, v: {} });
    }
  }
}
const jobs = shuffle(pairs.flatMap((p) => [{ p, first: 'X' }, { p, first: 'Y' }]));
await pool(jobs, 4, async ({ p, first }) => {
  const [a, b] = first === 'X' ? [p.idX, p.idY] : [p.idY, p.idX];
  const r = await ask(`${RUBRIC}\n\n=== ISSUE ===\n${issueOf(p.task)}\n=== SOLUÇÃO 1 ===\n${diffs[a]}\n=== SOLUÇÃO 2 ===\n${diffs[b]}\n`, model);
  const m = String(r.melhor ?? '');
  p.v[first] = m === '1' ? (first === 'X' ? 'X' : 'Y') : m === '2' ? (first === 'X' ? 'Y' : 'X') : m === 'empate' ? 'empate' : 'erro';
});
const lines = (d) => d.split('\n').filter((l) => /^[+-](?![+-])/.test(l)).length;
for (const p of pairs) {
  p.resultado = p.v.X === p.v.Y && p.v.X !== 'erro' ? p.v.X : 'empate';
  p.contraditorio = p.v.X !== p.v.Y;
  p.linhasX = lines(diffs[p.idX]); p.linhasY = lines(diffs[p.idY]);
}
writeFileSync(join(work, 'pairs.json'), JSON.stringify({ modelo: model, pairs }, null, 2) + '\n');
console.log(`pair: ${pairs.length} pares, ${pairs.filter((p) => p.contraditorio).length} contraditórios`);
