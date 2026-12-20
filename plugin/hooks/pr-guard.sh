#!/usr/bin/env bash
# Recusa PR com head numa ref de checkpoint wip/ (PreToolUse em Bash e na ferramenta MCP create_pull_request): o
# checkpoint fica fora do teto da concessão porque não vira PR, e este hook sustenta isso. A lógica está em
# pr-guard.mjs; sem node, todo comando com gh e pulls ou pr create pede aprovação.
set -uo pipefail

input=$(cat)
ask() { printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"ask","permissionDecisionReason":%s}}\n' "$1"; exit 0; }
if ! command -v node > /dev/null; then
  printf '%s' "$input" | grep -qE 'create_pull_request|pr create|pulls|createPullRequest' && ask '"pr-guard: node ausente; abrir PR só com aprovação"'
  exit 0
fi
verdict=$(printf '%s' "$input" | node "$(dirname "$0")/pr-guard.mjs") || ask '"pr-guard: falhou ao ler o comando; abrir PR só com aprovação"'
case "$verdict" in
  '') exit 0 ;;
  ASK*) ask "$(printf '%s' "pr-guard: ${verdict#ASK }" | node -e 'let s="";process.stdin.on("data",c=>s+=c).on("end",()=>process.stdout.write(JSON.stringify(s)))')" ;;
  DENY*) echo "pr-guard: ${verdict#DENY } (recusado: o checkpoint é para retomar, e a entrega é a branch da atividade)" >&2; exit 2 ;;
  *) ask '"pr-guard: veredito ilegível; abrir PR só com aprovação"' ;;
esac
