#!/usr/bin/env bash
# WSTACK_SEM_HUMANO=1 (execução sem ninguém para responder, fora da nuvem): o pedido de aprovação de cada hook de
# PreToolUse vira recusa com o motivo (código 2), e sem a variável continua sendo pedido. Fora da nuvem: a variável
# CLAUDE_CODE_REMOTE é tirada do ambiente, porque ela já muda alguns vereditos.
# Uso: test-sem-humano.sh    Código: 0 todos passaram, 1 algum falhou.
set -uo pipefail
unset CLAUDE_CODE_REMOTE WSTACK_SEM_HUMANO

hooks=$(cd "$(dirname "$0")/../hooks" && pwd -P)
work=$(mktemp -d "${TMPDIR:-/tmp}/sem-humano-XXXX")
trap 'rm -rf "$work"' EXIT
git init -q -b main "$work/repo"
fails=0
ok() { echo "ok [$1]"; }
fail() { echo "FALHOU [$1]: $2"; fails=$((fails + 1)); }

bash_in() { jq -cn --arg c "$1" --arg d "$work/repo" --arg a "${2:-}" \
  '{hook_event_name:"PreToolUse",tool_name:"Bash",session_id:"s",cwd:$d,tool_input:{command:$c}} + (if $a == "" then {} else {agent_type:$a} end)'; }
write_in() { jq -cn --arg p "$1" --arg d "$work/repo" '{hook_event_name:"PreToolUse",tool_name:"Write",cwd:$d,tool_input:{file_path:$p,content:"x"}}'; }

caso() { # caso <nome> <hook> <entrada JSON>: pede sem a variável, recusa com ela
  local out rc
  out=$(printf '%s' "$3" | bash "$hooks/$2.sh" 2> /dev/null); rc=$?
  [ "$rc" = 0 ] && grep -q '"permissionDecision":"ask"' <<< "$out" || { fail "$1-pede" "rc=$rc $out"; return; }
  out=$(printf '%s' "$3" | WSTACK_SEM_HUMANO=1 bash "$hooks/$2.sh" 2>&1 > "$work/stdout"); rc=$?
  [ "$rc" = 2 ] && grep -q "^$2: .*(recusado: WSTACK_SEM_HUMANO=1, ninguém para aprovar o pedido" <<< "$out" && [ ! -s "$work/stdout" ] \
    && ok "$1" || fail "$1" "rc=$rc $out $(cat "$work/stdout")"
}

caso path-guard path-guard "$(bash_in 'cp /tmp/x .claude/hooks/x.sh')"
caso pr-guard pr-guard "$(bash_in 'gh pr create --head "$X"')"
caso push-guard push-guard "$(bash_in 'git push -u origin "feat/x"')"
caso redirect-guard redirect-guard "$(bash_in 'echo x > a.txt')"
caso verifier-guard verifier-guard "$(bash_in 'node /tmp/x.js' wstack:review-verifier)"
caso write-guard write-guard "$(write_in "$work/repo/.claude/verify-blocked.md")"

# só o valor 1 liga; o comando que passa continua passando
out=$(bash_in 'echo x > a.txt' | WSTACK_SEM_HUMANO=sim bash "$hooks/redirect-guard.sh" 2> /dev/null); rc=$?
[ "$rc" = 0 ] && grep -q '"permissionDecision":"ask"' <<< "$out" && ok so-valor-1 || fail so-valor-1 "rc=$rc $out"
out=$(bash_in 'ls' | WSTACK_SEM_HUMANO=1 bash "$hooks/redirect-guard.sh" 2>&1); rc=$?
[ "$rc" = 0 ] && [ -z "$out" ] && ok passa-calado || fail passa-calado "rc=$rc $out"

# sem node: o pedido de reserva também vira recusa
nonode=$work/bin; mkdir -p "$nonode"
for b in bash cat grep dirname printf; do ln -s "$(command -v "$b")" "$nonode/$b"; done
out=$(bash_in 'echo x > a.txt' | WSTACK_SEM_HUMANO=1 PATH=$nonode "$nonode/bash" "$hooks/redirect-guard.sh" 2>&1); rc=$?
[ "$rc" = 2 ] && grep -q 'node ausente.*WSTACK_SEM_HUMANO=1' <<< "$out" && ok sem-node || fail sem-node "rc=$rc $out"

# o motivo sai decodificado do JSON, com as aspas internas
out=$(WSTACK_SEM_HUMANO=1 bash -c '. "$1/ask.sh"; ask "\"cita \\\"x\\\" e \\\\ \""' _ "$hooks" 2>&1); rc=$?
[ "$rc" = 2 ] && grep -qF 'cita "x" e \  (recusado: WSTACK_SEM_HUMANO=1' <<< "$out" && ok motivo-decodificado || fail motivo-decodificado "rc=$rc $out"

# wrapper sem o ask.sh (instalação parcial): recusa, com ou sem a variável, em vez de deixar o comando passar
parcial=$work/parcial; mkdir -p "$parcial"; cp "$hooks/redirect-guard.sh" "$parcial/"
for v in '' 1; do
  out=$(bash_in 'echo x > a.txt' | WSTACK_SEM_HUMANO=$v bash "$parcial/redirect-guard.sh" 2>&1); rc=$?
  [ "$rc" = 2 ] && grep -q 'ask.sh ausente; recusado' <<< "$out" && ok "sem-ask-sh${v:+-com-variavel}" || fail "sem-ask-sh${v:+-com-variavel}" "rc=$rc $out"
done

# guard ausente (a reserva do hooks.json): pede sem a variável, recusa com ela
cmd=$(jq -r '.hooks.PreToolUse[].hooks[].command | select(contains("hooks/push-guard.sh ]"))' "$hooks/hooks.json")
out=$(CLAUDE_PLUGIN_ROOT=$work/vazio bash -c "$cmd" 2> /dev/null <<< "$(bash_in ls)"); rc=$?
[ "$rc" = 0 ] && grep -q '"permissionDecision":"ask"' <<< "$out" && ok reserva-pede || fail reserva-pede "rc=$rc $out"
out=$(WSTACK_SEM_HUMANO=1 CLAUDE_PLUGIN_ROOT=$work/vazio bash -c "$cmd" 2>&1 <<< "$(bash_in ls)"); rc=$?
[ "$rc" = 2 ] && grep -q 'push-guard.sh ausente: recusado (WSTACK_SEM_HUMANO=1' <<< "$out" && ok reserva-recusa || fail reserva-recusa "rc=$rc $out"
m=$(jq -r '[.hooks.PreToolUse[].hooks[].command | select(contains("ausente") and contains("ask")) | select(contains("WSTACK_SEM_HUMANO") | not)] | length' "$hooks/hooks.json")
[ "$m" = 0 ] && ok reserva-todas || fail reserva-todas "$m reserva(s) de hook ausente sem WSTACK_SEM_HUMANO"

[ "$fails" -eq 0 ] && { echo "test-sem-humano: todos os casos passaram"; exit 0; }
echo "test-sem-humano: $fails falha(s)"; exit 1
