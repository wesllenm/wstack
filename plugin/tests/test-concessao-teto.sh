#!/usr/bin/env bash
# Casos do teto da concessão no push-guard (concessao-teto.mjs): com concessão da sessão (registrada pelo concessao.mjs,
# como o UserPromptSubmit faz) ou da fila (chave concessao do .claude/fabrica.json no commit remoto da branch padrão),
# o push acima do teto pede aprovação, e na nuvem recusa. Sem concessão, nada muda. Remoto local (git init --bare), sem
# rede.
# Uso: test-concessao-teto.sh
# Código: 0 todos passaram, 1 algum falhou, 2 uso errado.
set -uo pipefail

here=$(cd "$(dirname "$0")" && pwd -P)
plugin=$(cd "$here/.." && pwd -P)
guard=$plugin/hooks/push-guard.sh
command -v jq > /dev/null || { echo "jq ausente" >&2; exit 2; }
work=$(mktemp -d "${TMPDIR:-/tmp}/claude-teto-XXXX")
work=$(cd "$work" && pwd -P)
trap 'rm -rf "$work"' EXIT
fails=0
fail() { echo "FALHOU: $1"; fails=$((fails + 1)); }

repo=$work/repo
git init -q --bare "$work/origin.git" && git init -q -b main "$repo" && git -C "$repo" remote add origin "$work/origin.git"
mkdir -p "$repo/.claude" && cp "$plugin/templates/.claude/risk.conf" "$repo/.claude/risk.conf"
printf 'activity_branch = fabrica/\npush_force_with_lease = activity | vence: 2999-12-31 | motivo: teste\n' >> "$repo/.claude/risk.conf"
printf 'a\n' > "$repo/a.txt"
# como no projeto real (o modelo do bootstrap ignora o estado dos hooks): a concessão não entra em commit
printf '.claude/.session/\n' > "$repo/.gitignore"
commit() { git -C "$repo" add -A && git -C "$repo" -c user.name=t -c user.email=t@t commit -q -m "$1"; }
commit base && git -C "$repo" push -q origin main 2> /dev/null
export CLAUDE_PROJECT_DIR=$repo
unset CLAUDE_CODE_REMOTE

concede() { # concede <texto depois de /wstack:conceder> [<sessão>]
  jq -nc --arg p "/wstack:conceder $1" --arg s "${2:-s1}" '{session_id: $s, hook_event_name: "UserPromptSubmit", prompt: $p}' \
    | node "$plugin/hooks/concessao.mjs" > /dev/null
}
expect() { # expect <ok|ask|deny> <comando> [<trecho do motivo>]
  local out rc got
  out=$(jq -cn --arg c "$2" --arg d "$repo" --arg s "${SID:-s1}" \
    '{hook_event_name:"PreToolUse",tool_name:"Bash",session_id:$s,cwd:$d,tool_input:{command:$c}}' | bash "$guard" 2> "$work/err"); rc=$?
  if [ "$rc" = 2 ]; then got=deny; out=$(cat "$work/err")
  elif [ "$rc" = 0 ] && grep -q '"permissionDecision":"ask"' <<< "$out"; then got=ask
  elif [ "$rc" = 0 ] && [ -z "$out" ]; then got=ok
  else got="rc=$rc"; fi
  [ "$got" = "$1" ] || { fail "esperado $1, obtido $got: $2 ($out)"; return; }
  if [ $# -ge 3 ]; then grep -qF -- "$3" <<< "$out" || fail "o motivo não cita '$3': $out"; fi
}

# branch de atividade com mudança pequena (TRIVIAL)
git -C "$repo" checkout -q -b feat/busca && printf 'b\n' >> "$repo/a.txt" && commit pequena

# sem concessão: como sempre
expect ok 'git push -u origin feat/busca'
# concessão até TRIVIAL, mudança TRIVIAL: passa
concede 'tarefa até TRIVIAL'
expect ok 'git push -u origin feat/busca'
# outra sessão não herda a concessão
SID=s2 expect ok 'git push -u origin feat/busca'
# vários refspecs: a origem é conferida em cada um, não só no primeiro
expect ask 'git push origin HEAD:feat/a main:feat/b' 'não é o HEAD'
# worktree: mede a árvore da worktree (CRITICA), não a do checkout principal (TRIVIAL)
git -C "$repo" worktree add -q "$work/wt" -b feat/wt main 2> /dev/null
printf '# w\n' > "$work/wt/CLAUDE.md" && git -C "$work/wt" add -A && git -C "$work/wt" -c user.name=t -c user.email=t@t commit -q -m wt
expect ask "git -C $work/wt push -u origin feat/wt" 'acima do teto TRIVIAL'
git -C "$repo" worktree remove --force "$work/wt"

# mudança em caminho crítico (CRITICA pelo risk.conf modelo): acima do teto, pede; na nuvem, recusa
printf '# x\n' > "$repo/CLAUDE.md" && commit critica
expect ask 'git push -u origin feat/busca' 'acima do teto TRIVIAL'
CLAUDE_CODE_REMOTE=true expect deny 'git push -u origin feat/busca' 'concessão:'
grep -qF 'recusado: push para a main' "$work/err" && fail "a recusa do teto traz o sufixo genérico: $(cat "$work/err")"
# sem ninguém para responder fora da nuvem (WSTACK_SEM_HUMANO=1): recusa como na nuvem
WSTACK_SEM_HUMANO=1 expect deny 'git push -u origin feat/busca' 'Com WSTACK_SEM_HUMANO=1 ninguém aprova o pedido'
# destino com refs/heads/ e push com lease (declarado no risk.conf) também passam pelo teto
expect ask 'git push origin HEAD:refs/heads/feat/busca' 'acima do teto TRIVIAL'
expect ask 'git push --force-with-lease origin feat/busca' 'acima do teto TRIVIAL'
SID=s2 expect ok 'git push -u origin feat/busca'
# árvore diferente do HEAD: o nível não seria o do que o push publica, pede
git -C "$repo" reset -q --soft HEAD~1
expect ask 'git push -u origin feat/busca' 'árvore tem mudança não commitada'
git -C "$repo" -c user.name=t -c user.email=t@t commit -q -m critica
git -C "$repo" rm -q --cached CLAUDE.md && rm "$repo/CLAUDE.md"
git -C "$repo" -c user.name=t -c user.email=t@t commit -q -m 'sem critica'
expect ok 'git push -u origin feat/busca'
printf '# x\n' > "$repo/CLAUDE.md" && commit critica
rm "$repo/CLAUDE.md"
expect ask 'git push -u origin feat/busca' 'árvore tem mudança não commitada'
git -C "$repo" checkout -q -- CLAUDE.md
printf '* -diff\n' > "$repo/.gitattributes"
expect ask 'git push -u origin feat/busca' 'arquivo não rastreado'
rm "$repo/.gitattributes"
# git replace na base não engana a medida (o push manda o commit real)
mb=$(git -C "$repo" merge-base HEAD main)
git -C "$repo" replace "$mb" HEAD
expect ask 'git push -u origin feat/busca' 'acima do teto TRIVIAL'
git -C "$repo" replace -d "$mb" > /dev/null
# o checkpoint wip/ não vira PR: fica fora do teto
expect ok 'git push origin HEAD:refs/heads/wip/busca-1'
# origem que não é o HEAD: não dá para medir, pede
git -C "$repo" branch -q feat/outra HEAD~1
expect ask 'git push origin feat/outra' 'não é o HEAD'

# revogar volta ao de sempre
concede revogar
expect ok 'git push -u origin feat/busca'

# card: o destino precisa trazer o id
concede 'card 42 até COMPLEXA'
git -C "$repo" checkout -q -b feat/42-login main && printf 'c\n' >> "$repo/a.txt" && commit card
expect ok 'git push -u origin feat/42-login'
git -C "$repo" checkout -q -b feat/420-x && expect ask 'git push -u origin feat/420-x' 'não é do card 42'
git -C "$repo" checkout -q feat/42-login
# sem o commit da branch padrão no remoto, não dá para medir
# (só no remoto: o origin/main local fica, como depois de um fetch antigo)
mainsha=$(git -C "$repo" rev-parse main)
git --git-dir="$work/origin.git" update-ref -d refs/heads/main
expect ask 'git push -u origin feat/42-login' 'sem o commit da branch padrão'
git --git-dir="$work/origin.git" update-ref refs/heads/main "$mainsha"
concede revogar

# fila: concessao no fabrica.json do commit remoto da branch padrão, só para branch dentro do prefixo da fábrica
git -C "$repo" checkout -q main
printf '{"merge":"auto","concessao":{"teto":"TRIVIAL","vence":"2999-12-31"}}\n' > "$repo/.claude/fabrica.json" && commit fila
git -C "$repo" push -q origin main 2> /dev/null
git -C "$repo" checkout -q -b fabrica/7/item && printf '# y\n' > "$repo/CLAUDE.md" && commit item
expect ask 'git push -u origin fabrica/7/item' 'fila (vence 2999-12-31)'
git -C "$repo" checkout -q -b feat/fora-da-fila && expect ok 'git push -u origin feat/fora-da-fila'
git -C "$repo" checkout -q fabrica/7/item
# com a da sessão e a da fila, vale o menor teto
concede 'tarefa até COMPLEXA'
expect ask 'git push -u origin fabrica/7/item' 'acima do teto TRIVIAL da concessão (fila'
concede revogar
# a cópia da árvore não vale: só o que está no remoto
printf '{"concessao":{"teto":"COMPLEXA","vence":"2999-12-31"}}\n' > "$repo/.claude/fabrica.json"
expect ask 'git push -u origin fabrica/7/item' 'teto TRIVIAL (fila'
git -C "$repo" checkout -q -- .claude/fabrica.json
# o remoto andou e o commit dele não está aqui: com a chave declarada na árvore, não dá para saber, pede
git clone -q -b main "$work/origin.git" "$work/outro" 2> /dev/null
printf 'z\n' > "$work/outro/z.txt" && git -C "$work/outro" add -A && git -C "$work/outro" -c user.name=t -c user.email=t@t commit -q -m andou
git -C "$work/outro" push -q origin main 2> /dev/null
expect ask 'git push -u origin fabrica/7/item' 'não pôde ser conferida'
CLAUDE_CODE_REMOTE=true expect deny 'git push -u origin fabrica/7/item' 'não pôde ser conferida'
expect ok 'git push -u origin feat/fora-da-fila'
git -C "$repo" fetch -q origin main 2> /dev/null; git -C "$repo" checkout -q main && git -C "$repo" merge -q --ff-only FETCH_HEAD
git -C "$repo" checkout -q fabrica/7/item
# vencida, sem vence, com CRITICA ou fora do formato: não vale
for f in '{"concessao":{"teto":"TRIVIAL","vence":"2000-01-01"}}' '{"concessao":{"teto":"TRIVIAL"}}' \
         '{"concessao":{"teto":"CRITICA","vence":"2999-12-31"}}' '{"concessao":"TRIVIAL"}' 'nao e json'; do
  git -C "$repo" checkout -q main && printf '%s\n' "$f" > "$repo/.claude/fabrica.json" && commit "fila $f"
  git -C "$repo" push -q origin main 2> /dev/null
  git -C "$repo" checkout -q fabrica/7/item
  expect ok 'git push -u origin fabrica/7/item'
done

# vence: vale até o fim do dia (UTC); dia que não existe não vale
for v in '2026-12-18 true' '2026-12-19 true' '2026-12-17 false' '2026-02-30 false' '2026-13-45 false'; do
  got=$(node -e "import('$plugin/hooks/concessao-teto.mjs').then(m => console.log(m.queueConcession({concessao: {teto: 'TRIVIAL', vence: '${v% *}'}}, '2026-12-18') !== null))")
  [ "$got" = "${v#* }" ] || fail "queueConcession vence ${v% *} em 2026-12-18: esperado ${v#* }, obtido $got"
done

# teto CRITICA: só com o Revisor externo ligado no mesmo fabrica.json (revisao_externa, despacho externo, merge auto)
for v in '"revisao_externa": true, "despacho": "externo", "merge": "auto" true' '"despacho": "externo", "merge": "auto" false' \
         '"revisao_externa": true, "merge": "auto" false' '"revisao_externa": true, "despacho": "externo" false' \
         '"revisao_externa": "true", "despacho": "externo", "merge": "auto" false'; do
  got=$(node -e "import('$plugin/hooks/concessao-teto.mjs').then(m => console.log(m.queueConcession({${v% *}, concessao: {teto: 'CRITICA', vence: '2999-12-31'}}) !== null))")
  [ "$got" = "${v##* }" ] || fail "queueConcession CRITICA com {${v% *}}: esperado ${v##* }, obtido $got"
done

if [ "$fails" -eq 0 ]; then echo 'test-concessao-teto: todos os casos passaram'; exit 0; fi
echo "test-concessao-teto: $fails falha(s)"
exit 1
