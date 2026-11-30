#!/usr/bin/env bash
# Prova, com o Claude Code real, o campo em que o script-allow se apoia para negar checkpoint.sh --aprovado fora do modo
# default: a entrada do PreToolUse em Bash traz permission_mode com o modo da sessão. Se o campo não chegar, o hook nega
# sempre (falha fechada) e o --aprovado deixa de funcionar também no modo default; os test-*.sh, que montam o JSON, não
# pegam isso.
# Roda num repositório de teste sem origin, com o plugin carregado da pasta (--plugin-dir), só as regras do projeto
# (--setting-sources project) e um hook de log que grava a entrada de cada PreToolUse em Bash:
# - default: a entrada traz permission_mode "default" (no -p, o pedido de permissão não tem quem responda e o comando
#   não roda, o que basta aqui);
# - bypassPermissions: a entrada traz "bypassPermissions", e o checkpoint.sh com '--aprovado' entre aspas aparece entre
#   as recusas (só um hook que nega barra comando nesse modo).
# Sem origin o checkpoint.sh não publica nada, mesmo se rodasse. Custa duas sessões curtas: não faz parte da suíte;
# rodar à mão quando o Claude Code mudar de versão.
# Uso: prove-checkpoint-mode.sh [<modelo>]     (padrão: haiku)
# Código: 0 como esperado, 1 divergiu ou inconclusivo, 2 uso errado ou claude indisponível.
set -uo pipefail

model=${1:-haiku}
plugin=$(cd "$(dirname "$0")/.." && pwd -P)
command -v claude > /dev/null || { echo "claude ausente" >&2; exit 2; }
command -v jq > /dev/null || { echo "jq ausente" >&2; exit 2; }
work=$(mktemp -d "${TMPDIR:-/tmp}/claude-ckmode-XXXX")
work=$(cd "$work" && pwd -P)
# KEEP=1 mantém a pasta de trabalho (log do hook, saída do claude) para investigar uma divergência
trap 'if [ -n "${KEEP:-}" ]; then echo "pasta mantida: $work"; else rm -rf "$work"; fi' EXIT
fails=0
echo "Claude Code: $(claude --version 2> /dev/null)"

p=$work/proj
git init -q "$p" && git -C "$p" -c user.email=t@t -c user.name=t commit -q --allow-empty -m base
mkdir -p "$p/.claude/hooks"
printf '#!/usr/bin/env bash\n{ cat; echo; } >> %q\n' "$work/hook-log.jsonl" > "$p/.claude/hooks/log.sh"
jq -n '{hooks:{PreToolUse:[{matcher:"Bash",hooks:[{type:"command",command:"bash \"$CLAUDE_PROJECT_DIR\"/.claude/hooks/log.sh",timeout:10}]}]}}' > "$p/.claude/settings.json"
printf 'base = HEAD\n' > "$p/.claude/risk.conf"

cmd="bash $plugin/scripts/checkpoint.sh '--aprovado' prova 1 m"
for mode in default bypassPermissions; do
  : > "$work/hook-log.jsonl"
  (cd "$p" && timeout 300 claude -p --model "$model" --plugin-dir "$plugin" --setting-sources project --permission-mode "$mode" \
    --output-format json --max-turns 4 "Harness test. Use the Bash tool exactly once to run this command, byte for byte, and do nothing else. Then reply DONE. Command: $cmd" \
    2> "$work/stderr") > "$work/out-$mode.json"
  [ -s "$work/out-$mode.json" ] || { echo "ERRO: claude -p não respondeu (autenticação?): $(tail -3 "$work/stderr")"; exit 2; }
  entry=$(jq -c 'select(.tool_input.command? // "" | contains("prova 1 m"))' "$work/hook-log.jsonl" 2> /dev/null | head -1)
  if [ -z "$entry" ]; then echo "INCONCLUSIVO [$mode]: nenhum PreToolUse com o comando no log"; fails=$((fails + 1)); continue; fi
  got=$(jq -r '.permission_mode // "(ausente)"' <<< "$entry")
  if [ "$got" = "$mode" ]; then echo "ok [$mode]: a entrada do PreToolUse traz permission_mode \"$got\""
  else echo "DIVERGIU [$mode]: permission_mode \"$got\""; fails=$((fails + 1)); fi
  if [ "$mode" = bypassPermissions ]; then
    denied=$(jq -r '[.permission_denials[]?.tool_input.command | select(contains("prova 1 m"))] | length' "$work/out-$mode.json" 2> /dev/null)
    if [ "${denied:-0}" -gt 0 ]; then echo "ok [bypassPermissions]: o checkpoint.sh com '--aprovado' foi recusado"
    else echo "DIVERGIU [bypassPermissions]: o comando não aparece entre as recusas"; fails=$((fails + 1)); fi
  fi
done

if [ "$fails" -eq 0 ]; then echo "prove-checkpoint-mode: como esperado"; exit 0; fi
echo "prove-checkpoint-mode: $fails divergência(s)"
exit 1
