#!/usr/bin/env node
// UserPromptSubmit: registra a concessão que o desenvolvedor digita (/wstack:conceder <escopo> até <nível>). O push-guard
// confere o teto dela (concessao-teto.mjs), e dentro dele o lead registra o plano e executa sem esperar a aprovação.
// A concessão mora em .claude/.session/concessao-<sessão>.json. O write-guard e o path-guard recusam a escrita direta do
// agente ali (ferramenta de escrita, comando que cita a pasta), mas são trava por texto: um patch aplicado, um script do
// próprio agente ou um claude -p --resume chegam lá. Por isso a concessão só pode RESTRINGIR o que um hook deixa passar,
// nunca liberar: forjá-la tira só a parada do lead no plano, que já é orientação. Vale para a sessão em que foi digitada:
// o SessionEnd apaga o arquivo (o mesmo comando, com hook_event_name SessionEnd).
// Formas aceitas (o resto não registra nada):
//   /wstack:conceder tarefa até <TRIVIAL|SIMPLES|COMPLEXA>
//   /wstack:conceder card <id> até <TRIVIAL|SIMPLES|COMPLEXA>
//   /wstack:conceder revogar
// CRITICA nunca entra na concessão de sessão. A concessão da fila não é de sessão: é a chave "concessao" do
// .claude/fabrica.json (concessao-teto.mjs), que aceita CRITICA só com o Revisor externo ligado. Só em projeto com o wstack (risk-conf.mjs, confAbsent).
// Saída: o contexto que o Claude Code entrega ao modelo (o que foi registrado ou recusado). Código: sempre 0; falha ao
// gravar não registra nada, e o contexto diz isso.
import { lstatSync, mkdirSync, readFileSync, realpathSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { confAbsent, projectDir } from './risk-conf.mjs';

export const LEVELS = ['TRIVIAL', 'SIMPLES', 'COMPLEXA', 'CRITICA'];
export const MAX_CEILING = 'COMPLEXA';
const SID = /^[A-Za-z0-9_-]+$/;
const ID = /^[A-Za-z0-9._-]{1,64}$/;
const COMMAND = /^\s*\/(?:wstack:)?conceder(?:\s+([\s\S]*?))?\s*$/;

export const markerPath = (project, sid) => join(project, '.claude', '.session', `concessao-${sid}.json`);

// Interpreta o texto depois do comando. Devolve { revogar: true }, { escopo, id, teto } ou { erro }.
export function parse(args) {
  const words = String(args ?? '').trim().split(/\s+/).filter(Boolean);
  if (words.length === 1 && words[0].toLowerCase() === 'revogar') return { revogar: true };
  const until = words.findIndex((w) => /^at[eé]$/i.test(w));
  if (until < 0 || until !== words.length - 2) return { erro: 'forma esperada: <tarefa | card <id>> até <nível>, ou revogar' };
  const teto = words[until + 1].toUpperCase();
  if (!LEVELS.includes(teto)) return { erro: `nível desconhecido: ${words[until + 1]} (use TRIVIAL, SIMPLES ou COMPLEXA)` };
  if (LEVELS.indexOf(teto) > LEVELS.indexOf(MAX_CEILING)) return { erro: 'CRITICA nunca entra em concessão: o plano dela espera a aprovação' };
  const scope = words.slice(0, until);
  const kind = (scope[0] ?? '').toLowerCase();
  if (kind === 'tarefa' && scope.length === 1) return { escopo: 'tarefa', id: '', teto };
  if (kind === 'card' && scope.length === 2 && ID.test(scope[1])) return { escopo: 'card', id: scope[1], teto };
  if (kind === 'card') return { erro: 'card pede um id: letras, dígitos, ".", "_" ou "-", até 64' };
  if (kind === 'fila') return { erro: 'a concessão da fila não é de sessão: é a chave "concessao" do .claude/fabrica.json, {"teto": "<nível>", "vence": "AAAA-MM-DD"}, que vale depois de chegar à branch padrão no remoto' };
  return { erro: `escopo desconhecido: ${scope.join(' ') || '(vazio)'} (use tarefa ou card <id>)` };
}

// Concessão de sessão válida, ou null. Arquivo ausente, ilegível, link simbólico ou fora do formato (inclusive id que não
// é texto) conta como sem concessão.
export function activeConcession(project, sid) {
  if (!SID.test(sid ?? '')) return null;
  let c;
  try {
    const file = markerPath(project, sid);
    if (!lstatSync(file).isFile()) return null;
    c = JSON.parse(readFileSync(file, 'utf8'));
  } catch {
    return null;
  }
  const ok = c && ['tarefa', 'card'].includes(c.escopo) && LEVELS.indexOf(c.teto) >= 0
    && LEVELS.indexOf(c.teto) <= LEVELS.indexOf(MAX_CEILING) && typeof c.id === 'string'
    && (c.escopo === 'tarefa' ? c.id === '' : ID.test(c.id));
  return ok ? { escopo: c.escopo, id: c.id, teto: c.teto, data: String(c.data ?? '') } : null;
}

const describe = (c) => `${c.escopo === 'card' ? `card ${c.id}` : 'tarefa'} até ${c.teto}`;

export function handle(input, project) {
  if (input?.hook_event_name === 'SessionEnd') {
    const sid = String(input?.session_id ?? '');
    if (SID.test(sid)) rmSync(markerPath(project, sid), { force: true });
    return '';
  }
  const m = COMMAND.exec(String(input?.prompt ?? ''));
  if (!m) return '';
  const sid = String(input?.session_id ?? '');
  if (!SID.test(sid)) return 'Concessão não registrada: a sessão veio sem session_id válido. Sem concessão, vale a aprovação única do plano.';
  const parsed = parse(m[1]);
  const file = markerPath(project, sid);
  if (parsed.erro) {
    const now = activeConcession(project, sid);
    return `Concessão recusada: ${parsed.erro}. Nada mudou: ${now ? `segue a concessão ${describe(now)}` : 'sem concessão, vale a aprovação única do plano'}.`;
  }
  try {
    if (parsed.revogar) {
      rmSync(file, { force: true });
      return 'Concessão revogada nesta sessão: o próximo plano volta a esperar a aprovação única.';
    }
    mkdirSync(join(project, '.claude', '.session'), { recursive: true });
    const c = { ...parsed, data: new Date().toISOString() };
    // arquivo novo e rename: quem lê nunca vê gravação pela metade, e um link plantado no nome é trocado, não seguido
    const tmp = `${file}.${process.pid}.tmp`;
    writeFileSync(tmp, `${JSON.stringify(c)}\n`, { flag: 'wx' });
    renameSync(tmp, file);
    return `Concessão registrada pelo hook para esta sessão: ${describe(c)}. Dentro do teto, o plano é registro: o lead o grava e executa sem esperar a aprovação única. Plano ou mudança acima de ${c.teto} param para o desenvolvedor, e o push acima dele pede aprovação (na nuvem, é recusado).`;
  } catch (e) {
    return `Concessão não registrada: falha ao gravar (${e.code ?? e.message}). Sem concessão, vale a aprovação única do plano.`;
  }
}

const main = () => {
  const project = projectDir();
  if (!project) return;
  if (confAbsent()) return;
  let input;
  try {
    input = JSON.parse(readFileSync(0, 'utf8'));
  } catch {
    return;
  }
  const out = handle(input, project);
  if (out) console.log(JSON.stringify({ hookSpecificOutput: { hookEventName: 'UserPromptSubmit', additionalContext: out } }));
};

if (process.argv[1] && realpathSync(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try { main(); } catch { /* o hook nunca falha o prompt */ }
}
