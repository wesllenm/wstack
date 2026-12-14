#!/usr/bin/env bash
# PostToolUse em Bash e em edição: entrega à sessão (additionalContext) o que o gate de Registro do Stop vai cobrar, na
# hora em que ela pode agir, e não no encerramento. Não bloqueia nada; o gate continua no Stop.
# - Bash: depois de um comando git que cria commit (commit, merge, rebase, cherry-pick, pull, revert, am) e deixa commit
#   de código desta sessão sem linha de Registro, o formato da linha e os valores desta sessão. O rebase conta porque
#   refaz commits: o commit local de antes da sessão vira commit novo, e o gate o cobra.
# - Edição do arquivo de calibração: com commit de código na sessão, confere o pedidos: da última linha gravada com
#   princípios: contra os pedidos de hook da transcrição até agora e, abaixo, diz o valor certo. Entre o lembrete e a
#   gravação da linha a sessão ainda recebe pedidos (o próprio commit da linha pode ser recusado), e cada correção feita
#   depois do Stop levava o corte da contagem para depois de pedidos novos.
# Sem isso, a sessão só via o formato ao ser bloqueada no Stop: o bloqueio virava um turno a mais, que tomava o lugar do
# resumo final (eval/regressao, 2026-12-14; docs/decisions.md).
set -uo pipefail
input=$(cat)
command -v node > /dev/null || exit 0
# nome da ferramenta, comando e caminho editado, um por linha (o comando sem quebra de linha)
mapfile -t f < <(printf '%s' "$input" | node -e 'let d="";process.stdin.on("data",c=>d+=c).on("end",()=>{let j={};try{j=JSON.parse(d)}catch{}const t=j?.tool_input||{};console.log(String(j?.tool_name??""));console.log(String(t.command??"").replace(/[\r\n]+/g," "));console.log(String(t.file_path??t.notebook_path??""))})' 2> /dev/null)
tool=${f[0]:-} cmd=${f[1]:-} path=${f[2]:-}
case "$tool" in
  Bash) grep -qE '(^|[^[:alnum:]_-])git([[:space:]]+-[^[:space:]]+([[:space:]]+[^-[:space:]][^[:space:]]*)?)*[[:space:]]+(commit|merge|rebase|cherry-pick|pull|revert|am)([[:space:]]|$)' <<< "$cmd" || exit 0 ;;
  Edit | Write | MultiEdit) [ -n "$path" ] || exit 0 ;;
  *) exit 0 ;;
esac

cd "${CLAUDE_PROJECT_DIR:-.}" || exit 0
git rev-parse --is-inside-work-tree > /dev/null 2>&1 || exit 0
sid=$(printf '%s' "$input" | sed -n 's/.*"session_id"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')
[[ $sid =~ ^[A-Za-z0-9_-]+$ ]] || exit 0
base_file=".claude/.session/$sid.base"
[ -f "$base_file" ] || exit 0

source "$(dirname "$0")/learn-gate.sh"
[ -f "$LEARN_FILE" ] || exit 0
base=$(cat "$base_file")
say() { printf '%s' "$1" | node -e 'let d="";process.stdin.on("data",c=>d+=c).on("end",()=>process.stdout.write(JSON.stringify({hookSpecificOutput:{hookEventName:"PostToolUse",additionalContext:d}})+"\n"))'; }

if [ "$tool" = Bash ]; then
  learning_pending "$base" || exit 0
  say "Commit de código sem linha de Registro nesta sessão: o hook Stop vai cobrar a linha. Escreva-a agora, depois da revisão e antes do resumo final, e commite junto do resto.
$(registro_hint)"
  exit 0
fi

# edição: só a do arquivo de calibração, numa sessão com commit de código
case "$path" in /*) ;; *) path="$PWD/$path" ;; esac
[ "$(cd "$(dirname "$path")" 2> /dev/null && pwd -P)/$(basename "$path")" = "$(pwd -P)/$LEARN_FILE" ] || exit 0
git cat-file -e "$base^{commit}" 2> /dev/null || exit 0
[ "$(git rev-list --count "$base"..HEAD "${LCODE[@]}")" -gt 0 ] || exit 0
if [ -n "$(git ls-files --others --exclude-standard -- "$LEARN_FILE")" ]; then
  added=$(cat "$LEARN_FILE")
else
  added=$(git diff "$base" -- "$LEARN_FILE" | sed -n 's/^+//p')
fi
line=$(grep 'princípios:' <<< "$added" | tail -1)
[ -n "$line" ] || exit 0
tp=$(transcript_path 2> /dev/null) || exit 0
[ -n "$tp" ] && [ -f "$tp" ] || exit 0
sub=(); [ -d "${tp%.jsonl}/subagents" ] && sub=("${tp%.jsonl}/subagents")
asks=$(node "$scripts/permission-asks.mjs" "$tp" ${sub[@]+"${sub[@]}"} 2> /dev/null | sed -n '1s/^pedidos: \([0-9]\+\).*/\1/p')
[ -n "$asks" ] || exit 0
registered=$(grep -o 'pedidos:[[:space:]]*[0-9]\+' <<< "$line" | grep -o '[0-9]\+' | tail -1)
[ -z "$registered" ] || [ "$registered" -lt "$asks" ] || exit 0
say "A linha de Registro gravada em $LEARN_FILE tem pedidos: ${registered:-ausente}, e a transcrição desta sessão já tem $asks pedido(s) de hook: corrija agora para '— pedidos: $asks (hooks)', na mesma linha de princípios:, antes de commitar. O Stop cobra no mínimo esse número."
