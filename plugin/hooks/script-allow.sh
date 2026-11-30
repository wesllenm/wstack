#!/usr/bin/env bash
# Aprova os scripts do próprio plugin sem regra allow no projeto, só em forma fechada (PreToolUse em Bash). A lógica está
# em script-allow.mjs; fora da forma, o hook não diz nada e vale o pedido de permissão normal. Exceção: checkpoint.sh
# --aprovado (ou com expansão do bash que pode virar a flag) nunca é aprovado, e fora do modo default é negado (exit 2).
# Sem node, o comando que cita o checkpoint.sh é negado (não dá para conferir), e o resto não recebe veredito.
set -uo pipefail

input=$(cat)
if ! command -v node > /dev/null; then
  # sem node não dá para conferir o modo nem se o comando vira --aprovado; o checkpoint.sh também recusa sem node
  flat=${input//[\'\"\\\`]/}
  if [[ $flat == *checkpoint.sh* ]]; then
    echo "script-allow: node ausente; checkpoint.sh negado (não dá para conferir --aprovado nem o modo de permissão)" >&2
    exit 2
  fi
  exit 0
fi
verdict=$(printf '%s' "$input" | node "$(dirname "$0")/script-allow.mjs" 2> /dev/null)
case "$verdict" in
  ALLOW) printf '%s\n' '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"allow","permissionDecisionReason":"script-allow: script do plugin na forma fechada"}}' ;;
  DENY*) echo "script-allow: ${verdict#DENY }" >&2; exit 2 ;;
esac
exit 0
