#!/usr/bin/env bash
# Conferência estática das skills, dos agentes e dos modelos .md do bootstrap (unidades 2.3 e 2.4, docs/migracao.md):
# - nada cita o harness no projeto (.claude/scripts, .claude/hooks, .claude/cloud/setup.sh), o documento de origem (§)
#   nem o projeto de origem;
# - todo ${CLAUDE_PLUGIN_ROOT}/scripts/<x> e ${CLAUDE_PLUGIN_ROOT}/cloud/<x> citado existe no plugin, e a variável não
#   aparece em reference/*.md (lidos pelo Read, onde o Claude Code não a troca);
# - comando de script do plugin escrito numa skill usa um interpretador que o script-allow aceita para ele;
# - agente sem memory:, mcpServers:, hooks:, permissionMode: (docs/decisions.md, agentes do plugin sem memory:) e sem
#   TodoWrite; Agent(...) só com wstack:<nome> de agente que existe; skills: só com skill que existe;
# - cada skill tem SKILL.md com name: igual à pasta, e cada agente tem name: igual ao arquivo;
# - todo ${CLAUDE_PLUGIN_ROOT}/skills/<caminho> citado existe; em reference/*.md, <plugin>/scripts/<x> passa pelas mesmas
#   conferências de ${CLAUDE_PLUGIN_ROOT}/scripts/<x>; todo reference/<x>.md e playbooks/<x>.md de uma skill é
#   citado no SKILL.md dela (playbooks/ segue as regras de reference/).
# Uso: test-skills-agents.sh [<pasta do plugin>]
# Código: 0 todos passaram, 1 algum falhou, 2 uso errado.
set -uo pipefail

plugin=${1:-$(dirname "$0")/..}
[ -d "$plugin/skills" ] && [ -d "$plugin/agents" ] && [ -f "$plugin/hooks/script-allow.mjs" ] \
  || { echo "pasta do plugin inválida: $plugin" >&2; exit 2; }

node - "$plugin" <<'EOF'
const fs = require('node:fs');
const path = require('node:path');
const plugin = process.argv[2];
let fails = 0;
const fail = (msg) => { console.log(`FALHOU: ${msg}`); fails++; };

const walk = (dir) => fs.readdirSync(dir, { withFileTypes: true }).flatMap((e) => {
  const p = path.join(dir, e.name);
  return e.isDirectory() ? walk(p) : [p];
});
const rel = (p) => path.relative(plugin, p);
// os modelos do bootstrap (templates/) também: viram arquivos do projeto e não podem citar a origem nem o harness antigo
const templates = path.join(plugin, 'templates');
const files = [...walk(path.join(plugin, 'skills')), ...walk(path.join(plugin, 'agents')),
  ...(fs.existsSync(templates) ? walk(templates) : [])].filter((f) => f.endsWith('.md'));

const frontmatter = (text) => {
  const m = text.match(/^---\n([\s\S]*?)\n---\n/);
  return m ? m[1] : null;
};
// Campo do frontmatter: valor na linha ou lista "  - item" nas linhas seguintes.
const field = (fm, key) => {
  const lines = fm.split('\n');
  const i = lines.findIndex((l) => l.startsWith(`${key}:`));
  if (i < 0) return null;
  const inline = lines[i].slice(key.length + 1).trim();
  if (inline) return inline;
  const items = [];
  for (const l of lines.slice(i + 1)) {
    const m = l.match(/^\s+-\s+(.*)$/);
    if (!m) break;
    items.push(m[1].trim());
  }
  return items;
};

// Interpretadores aceitos por script, lidos do próprio script-allow ('' = execução direta).
const allowSrc = fs.readFileSync(path.join(plugin, 'hooks', 'script-allow.mjs'), 'utf8');
const block = allowSrc.match(/const SCRIPTS = \{([\s\S]*?)\n\};/);
const allowed = {};
if (!block) fail('script-allow.mjs: tabela SCRIPTS não encontrada');
else for (const m of block[1].matchAll(/'([^']+)':\s*\[([^\]]*)\]/g)) {
  allowed[m[1]] = [...m[2].matchAll(/'([^']*)'/g)].map((x) => x[1]);
}

const skills = new Set(fs.readdirSync(path.join(plugin, 'skills'), { withFileTypes: true })
  .filter((e) => e.isDirectory()).map((e) => e.name));
const agents = new Set(fs.readdirSync(path.join(plugin, 'agents')).filter((f) => f.endsWith('.md'))
  .map((f) => f.replace(/\.md$/, '')));

for (const f of files) {
  const text = fs.readFileSync(f, 'utf8');
  const r = rel(f);
  const lines = text.split('\n');
  lines.forEach((line, i) => {
    const at = `${r}:${i + 1}`;
    if (/\.claude\/(scripts|hooks)\/|\.claude\/cloud\/setup\.sh/.test(line)) fail(`${at}: caminho do harness no projeto`);
    if (line.includes('§')) fail(`${at}: citação § do documento de origem`);
    // gh pr create/list/view/edit/checks/comment usam GraphQL, que a sessão na nuvem recusa (403): PR pela REST (gh api)
    if (/gh pr (create|list|view|edit|checks|comment|status|diff)\b/.test(line)) fail(`${at}: gh pr usa GraphQL (403 na nuvem); use gh api`);
    if (/squad ?os/i.test(line)) fail(`${at}: nome do projeto de origem`);
    if (/\/(reference|playbooks)\//.test(r) && line.includes('${CLAUDE_PLUGIN_ROOT}')) {
      fail(`${at}: \${CLAUDE_PLUGIN_ROOT} em reference/ ou playbooks/ (o Read não troca a variável)`);
    }
    for (const m of line.matchAll(/\$\{CLAUDE_PLUGIN_ROOT\}\/(scripts|cloud|hooks)\/([A-Za-z0-9_.-]+)/g)) {
      if (!fs.existsSync(path.join(plugin, m[1], m[2]))) fail(`${at}: ${m[1]}/${m[2]} não existe no plugin`);
    }
    // Arquivo de skill citado pelo caminho inteiro (as referências sob demanda da skill lead)
    for (const m of line.matchAll(/\$\{CLAUDE_PLUGIN_ROOT\}\/(skills\/[A-Za-z0-9_.\/-]*[A-Za-z0-9_-])/g)) {
      if (!fs.existsSync(path.join(plugin, m[1]))) fail(`${at}: ${m[1]} não existe no plugin`);
    }
    // Em reference/*.md o script aparece como <plugin>/scripts/<x> (o Read não troca a variável): mesmas conferências
    if (/\/(reference|playbooks)\//.test(r)) {
      for (const m of line.matchAll(/<plugin>\/(scripts|cloud|hooks)\/([A-Za-z0-9_.-]+)/g)) {
        if (!fs.existsSync(path.join(plugin, m[1], m[2]))) fail(`${at}: ${m[1]}/${m[2]} não existe no plugin`);
      }
    }
    // Comando entre crases: [bash |node ](${CLAUDE_PLUGIN_ROOT}|<plugin>)/scripts/<x>
    for (const m of line.matchAll(/`(?:(bash|node) )?(?:\$\{CLAUDE_PLUGIN_ROOT\}|<plugin>)\/scripts\/([A-Za-z0-9_.-]+)[^`]*`/g)) {
      const interp = m[1] || '';
      const ok = allowed[m[2]];
      if (ok && !ok.includes(interp)) {
        fail(`${at}: ${m[2]} com interpretador '${interp}', o script-allow aceita [${ok.map((x) => `'${x}'`).join(', ')}]`);
      }
    }
  });

  if (r.startsWith('skills/') && path.basename(f) === 'SKILL.md') {
    const fm = frontmatter(text);
    const dir = path.basename(path.dirname(f));
    if (!fm) fail(`${r}: sem frontmatter`);
    else if (field(fm, 'name') !== dir) fail(`${r}: name: diferente da pasta (${dir})`);
  }

  if (r.startsWith('agents/')) {
    const fm = frontmatter(text);
    if (!fm) { fail(`${r}: sem frontmatter`); continue; }
    const name = path.basename(f, '.md');
    if (field(fm, 'name') !== name) fail(`${r}: name: diferente do arquivo`);
    for (const key of ['memory', 'mcpServers', 'hooks', 'permissionMode']) {
      if (field(fm, key) !== null) fail(`${r}: campo ${key}: (agente de plugin não usa)`);
    }
    const tools = field(fm, 'tools') || '';
    const toolText = Array.isArray(tools) ? tools.join(', ') : tools;
    if (/\bTodoWrite\b/.test(toolText)) fail(`${r}: TodoWrite não existe nesta versão do Claude Code`);
    const call = toolText.match(/Agent\(([^)]*)\)/);
    if (call) {
      const entries = call[1].split(',').map((x) => x.trim()).filter(Boolean);
      for (const entry of entries) {
        // sem prefixo: o agente do projeto de mesmo nome (override do risk.conf); só o nome de um agente do plugin que
        // também está na lista com o prefixo, para a lista não abrir agente qualquer do projeto
        if (!entry.startsWith('wstack:')) {
          if (!agents.has(entry) || !entries.includes(`wstack:${entry}`)) fail(`${r}: Agent(${entry}) sem o prefixo wstack: e sem o par wstack:${entry} de um agente do plugin`);
        } else if (!agents.has(entry.slice('wstack:'.length))) fail(`${r}: Agent(${entry}) não existe no plugin`);
      }
    }
    const pre = field(fm, 'skills');
    for (const s of Array.isArray(pre) ? pre : pre ? pre.split(',').map((x) => x.trim()) : []) {
      if (!skills.has(s.replace(/^wstack:/, ''))) fail(`${r}: skills: ${s} não existe no plugin`);
    }
  }
}

// Todo arquivo direto de skills/<skill>/reference/ e playbooks/ é citado pelo nome no SKILL.md da skill (senão ninguém o lê)
for (const s of skills) for (const sub of ['reference', 'playbooks']) {
  const ref = path.join(plugin, 'skills', s, sub);
  if (!fs.existsSync(ref)) continue;
  const main = fs.readFileSync(path.join(plugin, 'skills', s, 'SKILL.md'), 'utf8');
  for (const e of fs.readdirSync(ref, { withFileTypes: true })) {
    if (e.isFile() && e.name.endsWith('.md') && !main.includes(e.name)) {
      fail(`skills/${s}/${sub}/${e.name}: não citado no SKILL.md da skill`);
    }
  }
}

// o plugin é genérico: nenhum arquivo dele (hooks, scripts, modelos, testes) cita os projetos que o provam ou de onde
// ele veio; exemplo usa nome neutro (app, servico). Este arquivo fica de fora, porque contém a lista.
const ORIGIN = /squad ?os|host ?azul|servercontrol/i;
const all = (d) => fs.readdirSync(d, { withFileTypes: true }).flatMap((e) => (e.isDirectory() ? all(path.join(d, e.name)) : [path.join(d, e.name)]));
for (const f of all(plugin)) {
  if (f.endsWith(path.join('tests', 'test-skills-agents.sh'))) continue;
  let text;
  try { text = fs.readFileSync(f, 'utf8'); } catch { continue; }
  text.split('\n').forEach((line, i) => { if (ORIGIN.test(line)) fail(`${path.relative(plugin, f)}:${i + 1}: nome de projeto no plugin (use um nome neutro)`); });
}

// A mensagem de hook ou script chega a uma sessão que pode não ter a skill (projeto que tira skills, override, plugin
// sem skills): ela diz o que fazer, sem mandar ler texto de skill. Com "como manda o fechamento.md da skill lead", a
// sessão sem skills procurou o arquivo no disco (eval/ablation, 2026-12-07). Comentário pode citar a skill; o
// enviar-nuvem.sh monta o prompt de uma sessão lead na nuvem, que tem a skill.
const SKILL_TEXT = /skill lead|como manda|\b(fechamento|aprendizado|pipeline|revisao|nuvem|delegacao|limpeza|sessao|paralelo|lote|arena|fabrica)\.md\b/;
for (const dir of ['hooks', 'scripts']) {
  for (const e of fs.readdirSync(path.join(plugin, dir))) {
    if (!/\.(sh|mjs)$/.test(e) || e === 'enviar-nuvem.sh') continue;
    fs.readFileSync(path.join(plugin, dir, e), 'utf8').split('\n').forEach((line, i) => {
      if (/^\s*(#|\/\/)/.test(line) || !SKILL_TEXT.test(line)) return;
      fail(`${dir}/${e}:${i + 1}: mensagem manda ler texto de skill; diga o que fazer na própria mensagem`);
    });
  }
}

// Lente única dentro da concessão (revisao.md da lead): cada linha da tabela escolhe um agente que existe, e a última
// pega todo o resto com o review-agent, para todo diff ter lente. A ordem é a do texto: a primeira linha que cabe vence,
// e trocar a ordem muda a lente de um diff.
{
  const rev = fs.readFileSync(path.join(plugin, 'skills', 'lead', 'reference', 'revisao.md'), 'utf8');
  const sec = rev.split('**Lente única dentro da concessão.**')[1];
  const rows = sec ? sec.split('\n\n').find((b) => b.startsWith('| Área do diff')) : undefined;
  const lines = rows ? rows.split('\n').slice(2) : [];
  if (!lines.length) fail('revisao.md: sem a tabela da lente única dentro da concessão');
  for (const l of lines) {
    const m = l.match(/\| `([a-z-]+)` \|$/);
    if (!m) fail(`revisao.md: linha da lente única sem um agente só na segunda coluna: ${l}`);
    else if (!fs.existsSync(path.join(plugin, 'agents', `${m[1]}.md`))) fail(`revisao.md: lente única com agente que não existe: ${m[1]}`);
  }
  const order = lines.map((l) => (l.match(/\| `([a-z-]+)` \|$/) || [])[1]).join(',');
  const want = 'security-agent,review-agent,review-failures,review-domain,review-agent';
  if (order !== want) fail(`revisao.md: lentes da lente única fora da ordem (${order}; esperado ${want})`);
  const last = lines[lines.length - 1] || '';
  if (!/^\| todo o resto\b/.test(last) || !last.endsWith('| `review-agent` |')) fail(`revisao.md: a última linha da lente única tem de ser "todo o resto" com o review-agent: ${last}`);
}

if (fails === 0) { console.log(`test-skills-agents: todos os casos passaram (${files.length} arquivos)`); process.exit(0); }
console.log(`test-skills-agents: ${fails} falha(s)`);
process.exit(1);
EOF
