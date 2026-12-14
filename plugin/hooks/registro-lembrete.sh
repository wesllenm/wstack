#!/usr/bin/env bash
# PostToolUse em Bash: depois de um git commit que deixa commit de código desta sessão sem linha de Registro, entrega à
# sessão (additionalContext) o formato da linha e os valores desta sessão, os mesmos que o gate do Stop cobra.
# Sem isso, a sessão só via o formato ao ser bloqueada no Stop: o bloqueio virava um turno a mais, que tomava o lugar do
# resumo final e muitas vezes deixava a linha sem commit (eval/regressao, 2026-12-14: 15 de 48 tentativas bloqueadas
# por Registro ausente e 14 por campo princípios: ausente). Não bloqueia nada; o gate continua no Stop.
set -uo pipefail
input=$(cat)
command -v node > /dev/null || exit 0
cmd=$(printf '%s' "$input" | node -e 'let d="";process.stdin.on("data",c=>d+=c).on("end",()=>{try{process.stdout.write(String(JSON.parse(d)?.tool_input?.command??""))}catch{}})' 2> /dev/null)
grep -qE '(^|[^[:alnum:]_-])git([[:space:]]+-[^[:space:]]+([[:space:]]+[^-[:space:]][^[:space:]]*)?)*[[:space:]]+commit([[:space:]]|$)' <<< "$cmd" || exit 0

cd "${CLAUDE_PROJECT_DIR:-.}" || exit 0
git rev-parse --is-inside-work-tree > /dev/null 2>&1 || exit 0
sid=$(printf '%s' "$input" | sed -n 's/.*"session_id"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')
[[ $sid =~ ^[A-Za-z0-9_-]+$ ]] || exit 0
base_file=".claude/.session/$sid.base"
[ -f "$base_file" ] || exit 0

source "$(dirname "$0")/learn-gate.sh"
[ -f "$LEARN_FILE" ] || exit 0
learning_pending "$(cat "$base_file")" || exit 0

msg="Commit de código sem linha de Registro nesta sessão: o hook Stop vai cobrar a linha. Escreva-a agora, depois da revisão e antes do resumo final, e commite junto do resto.
$(registro_hint)"
printf '%s' "$msg" | node -e 'let d="";process.stdin.on("data",c=>d+=c).on("end",()=>process.stdout.write(JSON.stringify({hookSpecificOutput:{hookEventName:"PostToolUse",additionalContext:d}})+"\n"))'
