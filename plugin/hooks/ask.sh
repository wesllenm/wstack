#!/usr/bin/env bash
# ask <motivo em JSON>: o pedido de aprovação dos hooks de PreToolUse (lido com . por eles). Com WSTACK_SEM_HUMANO=1,
# execução sem ninguém para responder fora da nuvem (um servidor que roda o Claude Code sozinho), o pedido vira recusa
# com o motivo (código 2): pedido que ninguém vê trava a sessão, e com as permissões liberadas passaria sem o
# desenvolvedor. Só o pedido muda: o que o CLAUDE_CODE_REMOTE liga na nuvem (checkpoint, serviços, travas por texto
# afrouxadas) continua desligado.
ask() {
  if [ "${WSTACK_SEM_HUMANO:-}" = 1 ]; then
    local m
    m=$(printf '%s' "$1" | node -e 'let s="";process.stdin.on("data",c=>s+=c).on("end",()=>process.stdout.write(JSON.parse(s)))' 2> /dev/null) \
      || { m=${1#\"}; m=${m%\"}; } # sem node, o texto entre as aspas, com os escapes do JSON
    printf '%s (recusado: WSTACK_SEM_HUMANO=1, ninguém para aprovar o pedido; interromper e levar a decisão ao desenvolvedor)\n' "$m" >&2
    exit 2
  fi
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"ask","permissionDecisionReason":%s}}\n' "$1"
  exit 0
}
