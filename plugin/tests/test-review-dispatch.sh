#!/usr/bin/env bash
# Referência de stack do review-dispatch.mjs: a cópia do projeto (.claude/skills/review-rubric/reference/<stack>.md)
# quando existe, senão a do plugin. Antes, só a do projeto valia e nada a criava: stack_refs saía sempre vazio.
# Uso: test-review-dispatch.sh    Código: 0 todos passaram, 1 algum falhou.
set -uo pipefail

plugin=$(cd "$(dirname "$0")/.." && pwd -P)
work=$(mktemp -d "${TMPDIR:-/tmp}/review-dispatch-XXXX")
trap 'rm -rf "$work"' EXIT
fails=0
check() { # check <caso> <arquivo do diff> <referência esperada (sufixo)>
  local got
  got=$(cd "$work" && node "$plugin/scripts/review-dispatch.mjs" --base HEAD~1 | jq -r --arg f "$2" '.. | objects | select(.path? == $f) | .stack_refs[]?' | head -1)
  if [[ $got == *"$3" ]] && [ -n "$got" ]; then echo "ok [$1]"; else echo "FALHOU [$1]: esperado ...$3, obtido '${got}'"; fails=$((fails + 1)); fi
}

g() { git -C "$work" -c user.email=t@t -c user.name=t "$@"; }
g init -q && g commit -q --allow-empty -m base
mkdir -p "$work/.claude" && touch "$work/.claude/risk.conf"
printf 'echo oi\n' > "$work/a.sh"; printf 'export const x = 1;\n' > "$work/b.ts"
g add -A && g commit -q -m mudanca

check plugin-bash a.sh "$plugin/skills/review-rubric/reference/bash.md"
check plugin-node b.ts "$plugin/skills/review-rubric/reference/node.md"
mkdir -p "$work/.claude/skills/review-rubric/reference" && printf 'do projeto\n' > "$work/.claude/skills/review-rubric/reference/bash.md"
check projeto-sobrepoe a.sh '.claude/skills/review-rubric/reference/bash.md'
[ "$(cd "$work" && node "$plugin/scripts/review-dispatch.mjs" --base HEAD~1 | jq -r '.. | objects | select(.path? == "a.sh") | .stack_refs[0]')" = .claude/skills/review-rubric/reference/bash.md ] \
  || { echo "FALHOU [projeto-sobrepoe]: não é o caminho relativo do projeto"; fails=$((fails + 1)); }

[ "$fails" -eq 0 ] && { echo "test-review-dispatch: todos os casos passaram"; exit 0; }
echo "test-review-dispatch: $fails falha(s)"; exit 1
