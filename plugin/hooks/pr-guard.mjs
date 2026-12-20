// Veredito do pr-guard.sh (PreToolUse em Bash e na ferramenta MCP de criar PR). Imprime nada (segue), "ASK <motivo>"
// ou "DENY <motivo>".
// O checkpoint wip/<atividade>-<n> fica fora do teto da concessão porque não vira PR (concessao-teto.mjs); este hook é
// o que sustenta isso: PR com head numa ref wip/ é recusado, pelo gh (gh pr create, gh api .../pulls, graphql
// createPullRequest) e pela ferramenta MCP create_pull_request. O head que o hook não consegue ler ($, crase,
// --input, -F head=@arquivo) pede aprovação. Trava por texto: bash -c, script ou outra ferramenta passam por fora.
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';

let j;
try { j = JSON.parse(readFileSync(0, 'utf8')); } catch { console.log('ASK entrada ilegível'); process.exit(0); }

const WIP = /^(?:refs\/heads\/)?wip\//;
const headOf = (v) => String(v ?? '').replace(/^[^:/]*:/, ''); // dono:branch, como a API aceita
const unreadable = (v) => v === '' || /[$`]/.test(v) || /^@/.test(v);

function verdict() {
  const tool = String(j?.tool_name ?? '');
  if (/^mcp__.*create_pull_request$/i.test(tool)) {
    const h = headOf(j?.tool_input?.head);
    return WIP.test(h) ? `DENY PR com head na ref de checkpoint ${h}: wip/ não vira PR` : '';
  }
  if (tool !== 'Bash') return '';
  const cmd = String(j?.tool_input?.command ?? '');
  if (!/\bgh\b/.test(cmd)) return '';
  let worst = '';
  const rank = (v) => (v.startsWith('DENY') ? 2 : v.startsWith('ASK') ? 1 : 0);
  for (const toks of segments(cmd)) {
    const v = judge(toks, String(j?.cwd || process.env.CLAUDE_PROJECT_DIR || '.'));
    if (rank(v) > rank(worst)) worst = v;
  }
  // substituição de comando parte o subcomando em dois e esconde o valor: com PR no comando, pede aprovação
  if (!worst && /`|\$\(/.test(cmd) && /\bpr\s+create\b|\/pulls\b|createPullRequest/.test(cmd)) worst = 'ASK comando que abre PR com $( ) ou crase: o hook não lê o head, que pode ser uma ref wip/';
  return worst;
}

// Subcomandos fora de aspas, com as aspas tiradas e o $ mantido no texto (para o hook saber que não leu o valor).
function segments(cmd) {
  const segs = [[]];
  let cur = null, q = null;
  const end = () => { if (cur !== null) { segs[segs.length - 1].push(cur); cur = null; } };
  for (let i = 0; i < cmd.length; i++) {
    const ch = cmd[i];
    if (q) { if (ch === q) q = null; else cur += ch; continue; }
    if (ch === "'" || ch === '"') { q = ch; cur = cur ?? ''; continue; }
    if (ch === '\\') { if (cmd[i + 1] === '\n') { end(); i++; continue; } cur = (cur ?? '') + (cmd[i + 1] ?? ''); i++; continue; }
    if (ch === '#' && cur === null) { const nl = cmd.indexOf('\n', i); if (nl < 0) break; i = nl - 1; continue; }
    if (ch === ' ' || ch === '\t') { end(); continue; }
    // { e } ficam no token: o gh troca {owner}/{repo} no caminho, e chave de grupo do shell não esconde o gh
    if (';&|\n()`'.includes(ch)) { end(); segs.push([]); continue; }
    cur = (cur ?? '') + ch;
  }
  end();
  return segs.filter((t) => t.length);
}

function judge(t, cwd) {
  const toks = [...t];
  while (toks.length && (/^[A-Za-z_][A-Za-z0-9_]*=/.test(toks[0]) || ['then', 'do', 'else', 'elif', '!', 'time', 'command', 'exec', 'nohup', 'env'].includes(toks[0]))) toks.shift();
  if (toks[0]?.replace(/^.*\//, '') !== 'gh') return '';
  const args = toks.slice(1).filter((a, k, all) => !(['-R', '--repo'].includes(all[k - 1])) && !['-R', '--repo'].includes(a));
  if (args[0] === 'pr' && ['create', 'new'].includes(args[1])) return prCreate(args.slice(2), cwd);
  if (args[0] === 'api') return api(args.slice(1));
  return '';
}

function prCreate(a, cwd) {
  let head = null;
  for (let k = 0; k < a.length; k++) {
    if (a[k] === '--head' || a[k] === '-H') head = a[k + 1] ?? '';
    else if (a[k].startsWith('--head=')) head = a[k].slice(7);
    else if (/^-H./.test(a[k])) head = a[k].slice(2);
  }
  if (head === null) {
    // sem --head, o gh usa a branch atual
    let b = '';
    try { b = execFileSync('git', ['-C', cwd, 'rev-parse', '--abbrev-ref', 'HEAD'], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'], timeout: 5000 }).trim(); } catch { return ''; }
    return WIP.test(b) ? `DENY gh pr create na branch de checkpoint ${b}: wip/ não vira PR` : '';
  }
  if (unreadable(head)) return 'ASK gh pr create com --head que o hook não lê ($ ou crase): pode ser uma ref wip/, que não vira PR';
  const h = headOf(head);
  return WIP.test(h) ? `DENY gh pr create com head na ref de checkpoint ${h}: wip/ não vira PR` : '';
}

const FIELD = ['-f', '-F', '--field', '--raw-field'];
function api(a) {
  const withValue = new Set([...FIELD, '-X', '--method', '-H', '--header', '--input', '-q', '--jq', '-t', '--template', '--hostname', '-p', '--preview', '--cache']);
  let path = null, input = false;
  const fields = [];
  for (let k = 0; k < a.length; k++) {
    const x = a[k];
    if (withValue.has(x)) {
      if (FIELD.includes(x)) fields.push(a[k + 1] ?? '');
      if (x === '--input') input = true;
      k++; continue;
    }
    // valor colado à flag, como o gh aceita: --field=k=v, -fk=v, -f=k=v
    const eq = /^(?:--field|--raw-field)=(.*)$/s.exec(x) || /^-[fF]=?(.+)$/s.exec(x);
    if (eq) { fields.push(eq[1]); continue; }
    if (/^--input=/.test(x)) { input = true; continue; }
    if (x.startsWith('-')) continue;
    if (path === null) path = x;
  }
  if (path === null) return '';
  const p = path.replace(/^https?:\/\/[^/]+/, '').replace(/^\/+/, '').replace(/\?.*$/, '');
  if (p === 'graphql') {
    const all = fields.join('\n');
    if (!/createPullRequest/i.test(all)) return '';
    if (/headRefName\W*(?:refs\/heads\/)?wip\//i.test(all)) return 'DENY graphql createPullRequest com head na ref de checkpoint wip/: wip/ não vira PR';
    return /[$`]/.test(all) || input ? 'ASK graphql createPullRequest com valor que o hook não lê' : '';
  }
  if (!/^repos\/[^/]+\/[^/]+\/pulls\/?$/.test(p)) return '';
  if (input) return 'ASK POST em pulls com --input: o hook não lê o head, que pode ser uma ref wip/';
  for (const f of fields) {
    const m = /^head=(.*)$/s.exec(f);
    if (!m) continue;
    if (unreadable(m[1])) return 'ASK POST em pulls com head que o hook não lê ($, crase ou @arquivo): pode ser uma ref wip/';
    const h = headOf(m[1]);
    if (WIP.test(h)) return `DENY PR com head na ref de checkpoint ${h}: wip/ não vira PR`;
  }
  return '';
}

console.log(verdict());
