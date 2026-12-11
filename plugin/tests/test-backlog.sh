#!/usr/bin/env bash
# backlog.mjs (fábrica de PRs): estado das atividades pelos PRs e CI, fila das três fontes sem o que já tem atividade,
# lote paralelo sem sobreposição com PRs abertos, planos das branches, sessões locais e entre os próprios itens, e o
# início de um item (branch com o plano aprovado e a mensagem com o hash). Sem rede: remoto bare no lugar do GitHub
# (insteadOf) e um gh falso que responde de arquivos da fixture.
# Uso: test-backlog.sh    Código: 0 todos passaram, 1 algum falhou.
set -uo pipefail

plugin=$(cd "$(dirname "$0")/.." && pwd -P)
work=$(mktemp -d "${TMPDIR:-/tmp}/backlog-XXXX")
trap 'rm -rf "$work"' EXIT
fails=0
ok() { echo "ok [$1]"; }
fail() { echo "FALHOU [$1]: $2"; fails=$((fails + 1)); }
bl() { (cd "$p" && node "$plugin/scripts/backlog.mjs" "$@"); }

# gh falso: "api -X GET <caminho> [-f k=v]..."; responde $FAKE_GH_DIR/<caminho com / trocado por _>.json, ou [] sem arquivo
mkdir -p "$work/bin" "$work/gh"
cat > "$work/bin/gh" << 'EOF'
#!/usr/bin/env bash
[ "${FAKE_GH_FAIL:-}" = 1 ] && { echo "HTTP 403: API rate limit exceeded" >&2; exit 1; }
[ "$1 $2 $3" = "api -X GET" ] || { echo "gh falso: chamada inesperada: $*" >&2; exit 9; }
f="$FAKE_GH_DIR/$(printf '%s' "$4" | tr '/' '_').json"
if [ -f "$f" ]; then cat "$f"; else echo '[]'; fi
EOF
chmod +x "$work/bin/gh"
export PATH="$work/bin:$PATH" FAKE_GH_DIR="$work/gh"
g=$work/gh/repos_acme_app

remote=$work/remote.git
git init -q --bare -b main "$remote"
p=$work/proj
git init -q -b main "$p"
git -C "$p" config user.email t@t && git -C "$p" config user.name Tester
git -C "$p" remote add origin https://github.com/acme/app.git
git -C "$p" config url."$remote".insteadOf https://github.com/acme/app.git
mkdir -p "$p/.claude" "$p/docs"
cat > "$p/docs/backlog.md" << 'EOF'
# Backlog
- [ ] 1: já em andamento
- [ ] 2: esperando merge
- [x] 3: feito
- [ ] 5: cadastro de clientes
  Formulário e validação.
  Sem e-mail.
- [ ] 7: tentar de novo
EOF
git -C "$p" add -A && git -C "$p" commit -qm base && git -C "$p" push -q origin main 2> /dev/null
for b in 1/a 2/b 3/c 4/d 7/g; do git -C "$p" push -q origin "main:refs/heads/fabrica/$b" 2> /dev/null; done
sha=$(git -C "$p" rev-parse HEAD)

# PRs: 2 aberto e verde, 3 mesclado, 4 aberto com CI vermelho, 7 fechado sem merge; 1 sem PR
cat > "${g}_pulls.json" << EOF
[{"number":12,"state":"open","draft":false,"merged_at":null,"html_url":"https://github.com/acme/app/pull/12","title":"t2","head":{"ref":"fabrica/2/b","sha":"s2"}},
 {"number":13,"state":"closed","draft":false,"merged_at":"2026-12-01T00:00:00Z","html_url":"u13","title":"t3","head":{"ref":"fabrica/3/c","sha":"s3"}},
 {"number":14,"state":"open","draft":false,"merged_at":null,"html_url":"u14","title":"t4","head":{"ref":"fabrica/4/d","sha":"s4"}},
 {"number":17,"state":"closed","draft":false,"merged_at":null,"html_url":"u17","title":"t7","head":{"ref":"fabrica/7/g","sha":"s7"}},
 {"number":20,"state":"open","draft":false,"merged_at":null,"html_url":"u20","title":"humano","head":{"ref":"feat/x","sha":"s9"}}]
EOF
echo '{"check_runs":[{"status":"completed","conclusion":"success"},{"status":"completed","conclusion":"skipped"}]}' > "${g}_commits_s2_check-runs.json"
echo '{"check_runs":[{"status":"completed","conclusion":"failure"}]}' > "${g}_commits_s4_check-runs.json"
echo '{"files":[{"filename":"src/a/x.js"},{"filename":"docs/planos/1.md"}]}' > "${g}_compare_main...fabrica%2F1%2Fa.json"
printf '# 2\n\n## Escopo\n\n- `src/b/**`\n\n## Entrega\n\n- `nao/conta`\n' | base64 -w0 | sed 's/.*/{"content":"&"}/' > "${g}_contents_docs_planos_2.md.json"

# sem configuração, o SessionStart não diz nada
[ -z "$(bl state --session)" ] && ok sem-config || fail sem-config 'falou sem fabrica.json'
echo '{"enabled": false}' > "$p/.claude/fabrica.json"
[ -z "$(bl state --session)" ] && ok desligada || fail desligada 'falou desligada'

echo '{}' > "$p/.claude/fabrica.json"
out=$(bl state --session)
grep -q '^Fábrica: 2 atividade(s) em andamento, 1 aguardando' <<< "$out" && ok estado-contagem || fail estado-contagem "$out"
grep -q '^- 4: andamento (CI vermelho)' <<< "$out" && grep -q '^- 2: aguardando seu merge (PR https://github.com/acme/app/pull/12)' <<< "$out" && grep -q '^- 1: andamento (branch fabrica/1/a, sem PR)' <<< "$out" && ok estado-itens || fail estado-itens "$out"
grep -qE '^- (3|7):' <<< "$out" && fail estado-encerrados 'mesclado ou fechado listado' || ok estado-encerrados
grep -q 'abaixo do limite\|fonte da fila' <<< "$out" && fail limite 'sugeriu com 2 de 2 em andamento' || ok limite

echo '{"threshold": 3}' > "$p/.claude/fabrica.json"
grep -q 'fonte da fila não configurada' <<< "$(bl state --session)" && ok sem-fonte || fail sem-fonte 'não pediu a fonte'
echo '{"threshold": 3, "source": {"type": "file", "path": "docs/backlog.md"}}' > "$p/.claude/fabrica.json"
grep -q 'abaixo do limite (2 de 3)' <<< "$(bl state --session)" && ok sugere || fail sugere "$(bl state --session)"
grep -q 'estado das atividades desconhecido' <<< "$(FAKE_GH_FAIL=1 bl state --session)" && ok gh-falhou || fail gh-falhou 'sem aviso com gh falhando'

# fila: arquivo, sem o que tem atividade aberta ou mesclada; o fechado sem merge volta
[ "$(bl list | jq -c '[.[].id]')" = '["5","7"]' ] && ok fila-arquivo || fail fila-arquivo "$(bl list | jq -c '[.[].id]')"
[ "$(bl list | jq -r '.[0].body')" = $'Formulário e validação.\nSem e-mail.' ] && ok fila-corpo || fail fila-corpo "$(bl list | jq -c '.[0]')"
echo '[{"number":5,"title":"issue","body":"b","html_url":"u5"},{"number":2,"title":"aberta","html_url":"u2"},{"number":30,"title":"pr","pull_request":{}}]' > "${g}_issues.json"
echo '{"source": {"type": "github", "label": "agente"}}' > "$p/.claude/fabrica.json"
[ "$(bl list | jq -c '[.[].id]')" = '["5"]' ] && ok fila-github || fail fila-github "$(bl list)"
echo '{"source": {"type": "command", "run": "echo [{\\\"id\\\": \\\"JIRA-9\\\", \\\"title\\\": \\\"x\\\"}, {\\\"id\\\": \\\"1\\\", \\\"title\\\": \\\"y\\\"}, {\\\"id\\\": \\\"a b\\\", \\\"title\\\": \\\"z\\\"}]"}}' > "$p/.claude/fabrica.json"
[ "$(bl list | jq -c '[.[].id]')" = '["JIRA-9"]' ] && ok fila-comando || fail fila-comando "$(bl list 2>&1)"

# lote: PR aberto (arquivos e plano), sessão local, item escolhido antes, dependência, sem estimativa e CRITICA
echo '{"source": {"type": "file", "path": "docs/backlog.md"}}' > "$p/.claude/fabrica.json"
common=$(git -C "$p" rev-parse --path-format=absolute --git-common-dir)
mkdir -p "$common/claude-sessions" "$work/outra"
printf 'sid=x\nworktree=%s\nbranch=feat/local\nstarted=1\nseen=1\n' "$work/outra" > "$common/claude-sessions/1.session"
printf 'src/e\n' > "$common/claude-sessions/1.claims"
cat > "$work/est.json" << 'EOF'
[{"id":"5","paths":["src/a/**"]},{"id":"6","paths":["src/c/**"],"risk":"media"},{"id":"7","paths":["src/c/y.js"]},
 {"id":"8","paths":[]},{"id":"9","paths":["src/z.js"],"risk":"CRITICA"},{"id":"10","paths":["src/q.js"],"depends_on":["6"]},
 {"id":"11","paths":["src/b/z.js"]},{"id":"12","paths":["src/d/**"]},{"id":"13","paths":["src/e/f.js"]},{"id":"14","paths":["nao/conta"]},
 {"id":"15","paths":["src/r.js"],"depends_on":["99"]},{"id":"16","paths":["src/s.js"],"depends_on":["4"]}]
EOF
pj=$(bl plan "$work/est.json" --json)
[ "$(jq -c '[.paralelo[].id]' <<< "$pj")" = '["6","12","14","15"]' ] && ok lote-paralelo || fail lote-paralelo "$(jq -c '[.paralelo[].id]' <<< "$pj")"
mot() { jq -r --arg i "$1" '(.depois + .precisa)[] | select(.id == $i) | .motivo' <<< "$pj"; }
[ "$(mot 5)" = 'src/a/** sobrepõe src/a/x.js da atividade 1' ] && ok lote-pr || fail lote-pr "$(mot 5)"
[ "$(mot 11)" = 'src/b/z.js sobrepõe src/b/** da atividade 2' ] && ok lote-plano || fail lote-plano "$(mot 11)"
[ "$(mot 13)" = 'src/e/f.js sobrepõe src/e da sessão local feat/local' ] && ok lote-sessao || fail lote-sessao "$(mot 13)"
[ "$(mot 7)" = 'src/c/y.js sobrepõe src/c/** do item 6, que entra antes' ] && ok lote-entre-itens || fail lote-entre-itens "$(mot 7)"
[ "$(mot 10)" = 'depende de 6' ] && [ "$(mot 16)" = 'depende de 4' ] && ok lote-dependencia || fail lote-dependencia "$(mot 10) / $(mot 16)"
[ "$(mot 8)" = 'sem estimativa de caminhos' ] && [ "$(mot 9)" = 'CRITICA roda sozinha, com o desenvolvedor' ] && ok lote-precisa || fail lote-precisa "$(mot 8) / $(mot 9)"
grep -q '^Paralelo agora (4):' <<< "$(bl plan "$work/est.json")" && ok lote-texto || fail lote-texto 'sem o texto'

# início: branch com o plano aprovado, mensagem com o hash do plano; repetir o mesmo item é recusado
msg=$(bl start "$work/est.json" 5 cadastro-clientes) || fail inicio "saiu $?"
plano=$(git --git-dir="$remote" show fabrica/5/cadastro-clientes:docs/planos/5.md 2> /dev/null)
grep -q '^Aprovado: [0-9-]* por Tester, no chat da sessão' <<< "$plano" && grep -q '^- `src/a/\*\*`$' <<< "$plano" && grep -q '^Formulário e validação.$' <<< "$plano" && ok inicio-plano || fail inicio-plano "$plano"
h=$(git --git-dir="$remote" show fabrica/5/cadastro-clientes:docs/planos/5.md | git hash-object --stdin)
grep -q "hash do plano $h" <<< "$msg" && grep -q 'Nunca faça merge' <<< "$msg" && ok inicio-mensagem || fail inicio-mensagem "$msg"
[ -z "$(git -C "$p" worktree list | sed 1d)" ] && ! git -C "$p" rev-parse -q --verify fabrica/5/cadastro-clientes > /dev/null && ok inicio-limpo || fail inicio-limpo 'worktree ou branch local ficou'
bl start "$work/est.json" 5 outro > /dev/null 2>&1; [ $? = 4 ] && ok inicio-repetido || fail inicio-repetido 'aceitou item já iniciado'
bl start "$work/est.json" 8 x > /dev/null 2>&1; [ $? = 2 ] && ok inicio-sem-estimativa || fail inicio-sem-estimativa 'aceitou sem caminhos'

# levantamento sem .claude/fabrica.json: plan e start funcionam com os padrões; o item vem da estimativa
rm -f "$p/.claude/fabrica.json"
[ -z "$(bl state --session)" ] && ok levantamento-sessao-calada || fail levantamento-sessao-calada 'SessionStart falou sem o arquivo'
[ "$(bl plan "$work/est.json" --json | jq -c '[.paralelo[].id]')" = '["6","12","14","15"]' ] && ok levantamento-plan || fail levantamento-plan "$(bl plan "$work/est.json" --json 2>&1)"
echo '[{"id":"20","title":"Exportar relatório","body":"CSV por mês.","paths":["src/rel/**"]},{"id":"21","paths":["src/x.js"]}]' > "$work/lev.json"
bl start "$work/lev.json" 20 exportar > /dev/null || fail levantamento-start "saiu $?"
plano=$(git --git-dir="$remote" show fabrica/20/exportar:docs/planos/20.md 2> /dev/null)
grep -q '^# 20: Exportar relatório$' <<< "$plano" && grep -q '^CSV por mês.$' <<< "$plano" && grep -q '^Origem: levantamento de pendências$' <<< "$plano" && ok levantamento-start || fail levantamento-start "$plano"
bl start "$work/lev.json" 21 x > /dev/null 2>&1; [ $? = 2 ] && ok levantamento-sem-titulo || fail levantamento-sem-titulo 'aceitou item sem título nem fila'
bl list > /dev/null 2>&1; [ $? = 2 ] && ok levantamento-sem-fila || fail levantamento-sem-fila 'list sem fonte não recusou'

[ "$fails" -eq 0 ] && { echo "test-backlog: todos os casos passaram"; exit 0; }
echo "test-backlog: $fails falha(s)"; exit 1
