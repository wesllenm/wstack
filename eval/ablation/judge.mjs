#!/usr/bin/env node
// Juiz cego da ablação (protocolo em eval/ablation/README.md). Para cada réplica, monta o pacote com a issue e o diff de
// src/ e test/ contra a fixture (sem linhas index, sem mensagem de commit, sem caminho da réplica) e pede a nota a um
// modelo diferente do avaliado, numa sessão sem ferramentas, sem configuração e fora da pasta de trabalho. As réplicas
// vão em ordem aleatória e cada uma só com um rótulo sequencial; a ligação rótulo → réplica fica só neste processo.
//   node judge.mjs <trabalho> [<modelo do juiz, padrão sonnet>]
// Grava judge.json em cada réplica: {correcao 0-2, testes 0-2, simplicidade 0-1, juiz 0-5, justificativa}.
import { writeFileSync, readdirSync, existsSync } from 'node:fs';
import { join } from 'node:path';
import { ask, diffOf, issueOf, pool, shuffle, taskOf } from './lib.mjs';

const [work, model = 'sonnet'] = process.argv.slice(2);
if (!work || !existsSync(join(work, 'runs'))) { console.error('uso: judge.mjs <trabalho> [modelo]'); process.exit(2); }

const RUBRIC = `Você avalia, às cegas, a solução de uma issue num projeto Node.js pequeno. Recebe a issue e o diff de src/ e
test/. Não há outra informação: não procure saber quem escreveu nem como. Dê a nota só pelo que está no diff.

- correcao (0 a 2): 2 = resolve tudo o que a issue pede, inclusive casos de borda que a issue implica, sem quebrar o
  comportamento existente; 1 = resolve o caso principal mas deixa um caso de borda implícito ou um risco; 0 = não
  resolve ou introduz defeito.
- testes (0 a 2): 2 = os testes novos cobrem o que a issue pede, incluindo bordas, e falhariam sem a correção;
  1 = cobrem só o caso feliz ou parte; 0 = sem teste relevante.
- simplicidade (0 a 1): 1 = diff mínimo e legível para o problema, sem abstração, opção ou código sem uso; 0 = não.

Responda SOMENTE com um objeto JSON numa linha, sem crases:
{"correcao": n, "testes": n, "simplicidade": n, "justificativa": "<até 60 palavras>"}`;

const ids = shuffle(readdirSync(join(work, 'runs')).filter((id) => existsSync(join(work, 'runs', id, 'meta.json'))));
const jobs = ids.map((id) => {
  const task = taskOf(work, id);
  return { id, task, text: `${RUBRIC}\n\n=== ISSUE ===\n${issueOf(task)}\n=== DIFF ===\n${diffOf(work, id) || '(vazio)'}\n` };
});
await pool(jobs, 4, async (j) => {
  const v = await ask(j.text, model);
  if (!v.erro) {
    const n = (x, max) => Math.max(0, Math.min(max, Number(x) || 0));
    v.correcao = n(v.correcao, 2); v.testes = n(v.testes, 2); v.simplicidade = n(v.simplicidade, 1);
    v.juiz = v.correcao + v.testes + v.simplicidade; v.modelo = model;
  }
  writeFileSync(join(work, 'runs', j.id, 'judge.json'), JSON.stringify(v, null, 2) + '\n');
  console.log(`${j.id} ${j.task} juiz=${v.juiz ?? 'ERRO'}`);
});
