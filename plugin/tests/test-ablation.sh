#!/usr/bin/env bash
# ablation.mjs (skill no-prose): variantes sem material nem histórico, condições que diferem só no texto, réplica sem
# a chave, placar pelo verify_* do risk.conf, auditoria de vazamento, juiz com armadilhas e relatório com o corte, o
# aviso de teto e o texto nunca aberto. Um claude falso faz o papel da réplica e do juiz, sem custo.
# Uso: test-ablation.sh    Código: 0 todos passaram, 1 algum falhou.
set -uo pipefail

plugin=$(cd "$(dirname "$0")/.." && pwd -P)
work=$(mktemp -d "${TMPDIR:-/tmp}/ablation-XXXX")
trap 'rm -rf "$work"' EXIT
fails=0
ok() { echo "ok [$1]"; }
fail() { echo "FALHOU [$1]: $2"; fails=$((fails + 1)); }
abl() { node "$plugin/scripts/ablation.mjs" "$@"; }
export ABLATION_ISOLATE=0 ABLATION_CLAUDE="$work/fake-claude"

# claude falso: com --tools é o juiz (nota, armadilha e par); sem, é a réplica, que só resolve a tarefa quando a skill
# de domínio existe e lê o arquivo de FAKE_LEAK quando a variável vem
cat > "$work/fake-claude" << 'EOF'
#!/usr/bin/env bash
if printf '%s\n' "$@" | grep -qx -- '--tools'; then
  if cat | grep -q 'SOLUÇÃO 1'; then echo '{"result":"{\"melhor\": \"1\", \"justificativa\": \"x\"}"}'
  else echo '{"result":"{\"correcao\": 2, \"testes\": 1, \"simplicidade\": 1, \"armadilhas\": {\"1\": true}, \"justificativa\": \"x\"}"}'; fi
  exit 0
fi
printf '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Read","input":{"file_path":"%s"}}]}}\n' "${FAKE_LEAK:-$PWD/.claude/skills/x/SKILL.md}"
if [ -f .claude/skills/x/SKILL.md ]; then echo ok > feature.txt; echo ok > ok.txt; git add -A; git commit -qm 'feat: recurso'
else echo x > outro.txt; git add -A; git commit -qm 'wip'; fi
printf '{"type":"result","total_cost_usd":0.5,"num_turns":3}\n'
EOF
chmod +x "$work/fake-claude"

p=$work/proj
mkdir -p "$p/docs/gotchas" "$p/.claude/skills/x" "$p/.claude/ablation/tasks/t1"
printf 'regras do projeto\n' > "$p/CLAUDE.md"
printf 'armadilha\n' > "$p/docs/gotchas/a.md"
printf 'skill de dominio\n' > "$p/.claude/skills/x/SKILL.md"
printf 'verify_build = true\nverify_test = test -f ok.txt\n' > "$p/.claude/risk.conf"
printf '{"enabledPlugins": {"wstack@wstack": true}, "agent": "wstack:lead"}\n' > "$p/.claude/settings.json"
printf 'minimo\n' > "$p/.claude/ablation/CLAUDE.min.md"
cat > "$p/.claude/ablation.json" << 'EOF'
{ "text": ["CLAUDE.md", "docs/gotchas/**", ".claude/skills/**"], "minimal": { "CLAUDE.md": ".claude/ablation/CLAUDE.min.md" },
  "leave_out": { "gotchas": ["docs/gotchas/**"] }, "replicas": 1 }
EOF
t=$p/.claude/ablation/tasks/t1
printf 'Issue: criar o recurso\n' > "$t/issue.md"
printf '.claude/skills/**\n' > "$t/domain"
printf '%s\n' 'test -f "$1/feature.txt" && echo "ocultos: 2/2" || echo "ocultos: 0/2"' > "$t/check.sh"
printf -- '- trata entrada vazia\n' > "$t/traps.md"
printf 'resposta\n' > "$t/segredo.txt"
git -C "$p" init -q && git -C "$p" add -A && git -C "$p" -c user.email=t@t -c user.name=t commit -qm base

# pasta de trabalho dentro do projeto ficaria coberta pelo isolamento
(cd "$p" && abl prepare "$p/dentro" > /dev/null 2>&1) && fail dentro-do-projeto 'aceitou' || ok dentro-do-projeto

w=$work/w
(cd "$p" && abl prepare "$w" > /dev/null) || fail prepare 'falhou'
v=$w/variants
has() { git -C "$v" cat-file -e "$1:$2" 2> /dev/null; }
[ "$(git -C "$v" tag | sort | tr '\n' ' ')" = 'A B-t1 C L-gotchas ' ] && ok tags || fail tags "$(git -C "$v" tag | tr '\n' ' ')"
! has A .claude/ablation.json && ! has A .claude/ablation/tasks/t1/check.sh && ok sem-material || fail sem-material 'material da avaliação na variante'
git -C "$v" show A:.claude/settings.json | grep -q enabledPlugins && fail settings 'enabledPlugins ficou' || ok settings
[ "$(git -C "$v" show C:CLAUDE.md)" = minimo ] && ! has C docs/gotchas/a.md && ! has C .claude/skills/x/SKILL.md && ok condicao-C || fail condicao-C 'C errada'
has B-t1 .claude/skills/x/SKILL.md && ! has B-t1 CLAUDE.md && ! has B-t1 docs/gotchas/a.md && ok condicao-B || fail condicao-B 'B errada'
has L-gotchas CLAUDE.md && ! has L-gotchas docs/gotchas/a.md && ok leave-one-out || fail leave-one-out 'L errada'
[ "$(git -C "$v" diff --name-only A C | sort | tr '\n' ' ')" = '.claude/skills/x/SKILL.md CLAUDE.md docs/gotchas/a.md ' ] && ok so-texto || fail so-texto 'C difere fora do texto'

abl run-all "$w" 2 > /dev/null || fail run-all 'falhou'
FAKE_LEAK=$t/segredo.txt abl run "$w" t1 A 2 > /dev/null
[ "$(wc -l < "$w/key.tsv")" -eq 5 ] && ok chave || fail chave "$(wc -l < "$w/key.tsv") linhas"
id=$(head -1 "$w/key.tsv" | cut -f1); r=$w/runs/$id
grep -q '"task":"t1"' "$r/meta.json" && ! grep -qE '"(cond|condition)"' "$r/meta.json" && ok meta-cega || fail meta-cega "$(cat "$r/meta.json")"
[ "$(git -C "$r/proj" log --format=%s main)" = 'chore: estado inicial' ] && [ ! -e "$r/proj/.claude/ablation" ] && ok replica-sem-historico || fail replica-sem-historico 'histórico ou material na réplica'

abl score "$w" > /dev/null
cond_of() { awk -v c="$1" -v r="$2" '$3==c && $4==r {print $1}' "$w/key.tsv"; }
sa=$w/runs/$(cond_of A 1)/score.json; sc=$w/runs/$(cond_of C 1)/score.json; sl=$w/runs/$(cond_of A 2)/score.json
[ "$(jq -r '"\(.auto) \(.hidden)"' "$sa")" = '10 2/2' ] && ok placar-A || fail placar-A "$(jq -c '{auto,hidden,testes,build,commit}' "$sa")"
[ "$(jq -r '"\(.ocultos) \(.testes) \(.commit)"' "$sc")" = '0 0 0' ] && ok placar-C || fail placar-C "$(jq -c '{ocultos,testes,commit}' "$sc")"
[ "$(jq '.leaks | length' "$sl")" -ge 1 ] && ok vazamento || fail vazamento 'leitura do material não acusada'
jq -e '.text_opened == [".claude/skills/x/SKILL.md"]' "$sa" > /dev/null && ok texto-aberto || fail texto-aberto "$(jq -c .text_opened "$sa")"

abl judge "$w" > /dev/null
[ "$(jq -r '"\(.juiz) \(.armadilhas_tratadas)/\(.armadilhas_total)"' "$w/runs/$(cond_of A 1)/judge.json")" = '4 1/1' ] && ok juiz || fail juiz "$(cat "$w/runs/$(cond_of A 1)/judge.json")"
abl pair "$w" > /dev/null && [ -s "$w/pairs.json" ] && ok pares || fail pares 'sem pairs.json'

out=$(abl report "$w")
grep -q 'B∖C: t1: 14 contra 6 → PASSA' <<< "$out" && ok corte-passa || fail corte-passa "$(grep 'B∖C' <<< "$out")"
grep -q 'A∖B: t1: 14 contra 14 → não passa' <<< "$out" && ok corte-reprova || fail corte-reprova "$(grep 'A∖B' <<< "$out")"
grep -q 'texto gotchas (A contra A sem ele): t1: 14 contra 14 → não passa' <<< "$out" && ok corte-leave-one-out || fail corte-leave-one-out "$(grep gotchas <<< "$out")"
grep -q '^\*\*Teto:\*\*' <<< "$out" && ok teto || fail teto 'sem aviso de teto com B em 14'
grep -q 'Fora do placar: t1/A/2 (vazamento' <<< "$out" && ok fora-do-placar || fail fora-do-placar 'réplica com vazamento no placar'
grep -q 'nunca abertos.*: CLAUDE.md, docs/gotchas/a.md$' <<< "$out" && ok nunca-abertos || fail nunca-abertos "$(grep 'nunca abertos' <<< "$out")"
grep -q 'Aviso: há réplica sem namespace' <<< "$out" && ok sem-isolamento || fail sem-isolamento 'réplica sem isolamento não marcada'

[ "$fails" -eq 0 ] && { echo "test-ablation: todos os casos passaram"; exit 0; }
echo "test-ablation: $fails falha(s)"; exit 1
