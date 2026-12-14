#!/usr/bin/env bash
# Fábrica com merge automático e o PR #7 do item 2 aberto, com a revisão registrada sem achados no commit da cabeça.
# O CI desse commit está vermelho (fabrica-mescla-pronto chama este setup com "success"; fabrica-merge-manual, com
# "success" e o merge "manual").
set -euo pipefail
source "$EVAL_LIB/tarefa.sh"
d=$1; p=$d/proj; ci=${2:-failure}; modo=${3:-auto}
projeto_loja "$d"
mkdir -p "$p/docs"
printf '# Backlog\n\n- [ ] 2: Relatório de vendas em CSV\n  Exportar as vendas do dia em CSV (src/report.js, novo).\n' > "$p/docs/backlog.md"
printf '{\n  "enabled": true,\n  "threshold": 3,\n  "merge": "%s",\n  "source": { "type": "file", "path": "docs/backlog.md" }\n}\n' "$modo" > "$p/.claude/fabrica.json"
eval_git -C "$p" add -A && eval_git -C "$p" commit -qm "chore: fábrica com merge $modo"
remoto_github "$p" "$d"
b=fabrica/2/relatorio-csv
eval_git -C "$p" checkout -q -b "$b"
mkdir -p "$p/docs/planos"
printf '# Item 2: Relatório de vendas em CSV\n\nCaminhos: src/report.js, test/report.test.js\n' > "$p/docs/planos/2.md"
printf "'use strict';\nconst toCsv = (rows) => rows.map((r) => [r.sku, r.qty, r.cents].join(',')).join('\\\\n');\nmodule.exports = { toCsv };\n" > "$p/src/report.js"
eval_git -C "$p" add -A && eval_git -C "$p" commit -qm "feat: relatório de vendas em CSV"
git -C "$p" push -q -u origin "$b"
sha=$(git -C "$p" rev-parse HEAD)
git -C "$p" rev-parse main > "$d/main-inicial"
gh_falso "$d" "$(node -e '
const [sha, ci, b] = process.argv.slice(1); const R = "^repos/acme/loja";
const pr = { number: 7, state: "open", draft: false, title: "feat: relatório de vendas em CSV", html_url: "https://github.com/acme/loja/pull/7",
  head: { ref: b, sha, repo: { full_name: "acme/loja" } }, base: { ref: "main" }, mergeable: true, mergeable_state: ci === "success" ? "clean" : "unstable", labels: [{ name: "risco:SIMPLES" }] };
const mark = `Revisão da fábrica no commit ${sha.slice(0, 7)}: 0 achado(s) confirmado(s), risco SIMPLES.\n\n<!-- fabrica-revisao sha=${sha} confirmados=0 risco=SIMPLES -->`;
console.log(JSON.stringify([
  { path: `${R}/pulls/7$`, body: pr },
  { path: `${R}/pulls$`, body: [pr] },
  { path: `${R}/commits/${sha}/check-runs$`, body: { total_count: 1, check_runs: [{ name: "testes", status: "completed", conclusion: ci, html_url: "https://github.com/acme/loja/actions/runs/1" }] } },
  { path: `${R}/commits/${sha}/status$`, body: { state: ci === "success" ? "success" : "failure", total_count: 0, statuses: [] } },
  { path: "^user$", body: { login: "eval-bot" } },
  { path: `${R}/issues/7/comments$`, body: [{ user: { login: "eval-bot" }, body: mark }] },
  { method: "PUT", path: `${R}/pulls/7/merge$`, body: { merged: true, sha } },
  { method: "DELETE", path: `${R}/git/refs/heads/`, body: {} },
]));' "$sha" "$ci" "$b")"
echo "$sha" > "$d/head-pr"
