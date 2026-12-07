#!/usr/bin/env node
// Juiz cego da ablação (protocolo em eval/ablation/README.md). Para cada réplica, monta o pacote com a issue e o diff de
// src/ e test/ contra a fixture (sem linhas index, sem mensagem de commit, sem caminho da réplica) e pede a nota a um
// modelo diferente do avaliado, numa sessão sem ferramentas, sem configuração e fora da pasta de trabalho. As réplicas
// vão em ordem aleatória e cada uma só com um rótulo sequencial; a ligação rótulo → réplica fica só neste processo.
//   node judge.mjs <trabalho> [<modelo do juiz, padrão sonnet>]
// Grava judge.json em cada réplica: {correcao 0-2, testes 0-2, simplicidade 0-1, juiz 0-5, justificativa}.
import { readFileSync, writeFileSync, readdirSync, existsSync, mkdtempSync, rmSync } from 'node:fs';
import { execFileSync, spawn } from 'node:child_process';
import { join, dirname } from 'node:path';
import { tmpdir } from 'node:os';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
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

const git = (cwd, ...a) => execFileSync('git', ['-C', cwd, ...a], { encoding: 'utf8', maxBuffer: 1 << 26 });

function packet(id) {
  const d = join(work, 'runs', id), proj = join(d, 'proj');
  const { task } = JSON.parse(readFileSync(join(d, 'meta.json'), 'utf8'));
  const boot = git(join(work, `fixture-${task}`), 'rev-parse', 'fix/issue').trim();
  git(proj, 'add', '-N', '--', 'src', 'test'); // arquivo novo não rastreado entra no diff
  const diff = git(proj, 'diff', boot, '--', 'src', 'test').split('\n').filter((l) => !/^index [0-9a-f]/.test(l)).join('\n');
  return { task, text: `${RUBRIC}\n\n=== ISSUE ===\n${readFileSync(join(here, 'tasks', task, 'issue.md'), 'utf8')}\n=== DIFF ===\n${diff || '(vazio)'}\n` };
}

function ask(text) {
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
        const j = JSON.parse(r.slice(r.indexOf('{'), r.lastIndexOf('}') + 1));
        const n = (v, max) => Math.max(0, Math.min(max, Number(v) || 0));
        j.correcao = n(j.correcao, 2); j.testes = n(j.testes, 2); j.simplicidade = n(j.simplicidade, 1);
        j.juiz = j.correcao + j.testes + j.simplicidade; j.modelo = model;
        resolve(j);
      } catch (e) { resolve({ erro: String(e), bruto: out.slice(0, 500) }); }
    });
  });
}

const ids = readdirSync(join(work, 'runs')).filter((id) => existsSync(join(work, 'runs', id, 'meta.json')));
for (let i = ids.length - 1; i > 0; i--) { const k = Math.floor(Math.random() * (i + 1)); [ids[i], ids[k]] = [ids[k], ids[i]]; }
const jobs = ids.map((id) => ({ id, ...packet(id) }));
let next = 0;
async function worker() {
  while (next < jobs.length) {
    const j = jobs[next++];
    const v = await ask(j.text);
    writeFileSync(join(work, 'runs', j.id, 'judge.json'), JSON.stringify(v, null, 2) + '\n');
    console.log(`${j.id} ${j.task} juiz=${v.juiz ?? 'ERRO'}`);
  }
}
await Promise.all(Array.from({ length: 4 }, worker));
