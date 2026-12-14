#!/usr/bin/env bash
# Prova, com o Claude Code real, o que o agents/lead.md supõe sobre a skill lead na sessão aberta como o agente:
# - sem pré-carga: com "agent": "wstack:lead" no settings.json (o agente principal da sessão), o skills: lead do
#   frontmatter não põe a skill no contexto; sem ferramentas, a sessão não acha o texto dela (NAO_ESTA);
# - carga pela ferramenta: com ferramentas, a primeira chamada da sessão é a ferramenta Skill com a lead, como o prompt
#   do agente manda.
# Se o primeiro caso divergir (o Claude Code passou a pré-carregar), a instrução do agente fica redundante, não errada.
# Roda num repositório de teste, com o plugin carregado da pasta (--plugin-dir) e só as regras do projeto. Custa
# quatro sessões curtas: não faz parte da suíte; rodar à mão quando o Claude Code mudar de versão.
# Uso: prove-lead-skill.sh [<modelo>]     (padrão: haiku)
# Código: 0 como esperado, 1 divergiu ou inconclusivo, 2 uso errado ou claude indisponível.
set -uo pipefail

model=${1:-haiku}
plugin=$(cd "$(dirname "$0")/.." && pwd -P)
command -v claude > /dev/null || { echo "claude ausente" >&2; exit 2; }
command -v jq > /dev/null || { echo "jq ausente" >&2; exit 2; }
work=$(mktemp -d "${TMPDIR:-/tmp}/claude-leadprove-XXXX")
work=$(cd "$work" && pwd -P)
# KEEP=1 mantém a pasta de trabalho (saída do claude) para investigar uma divergência
trap 'if [ -n "${KEEP:-}" ]; then echo "pasta mantida: $work"; else rm -rf "$work"; fi' EXIT
fails=0
echo "Claude Code: $(claude --version 2> /dev/null)"

p=$work/proj
git init -q "$p" && git -C "$p" -c user.email=t@t -c user.name=t commit -q --allow-empty -m base
mkdir -p "$p/.claude"
printf '{ "agent": "wstack:lead" }\n' > "$p/.claude/settings.json"
printf 'base = HEAD\n' > "$p/.claude/risk.conf"
cl() { (cd "$p" && env -u CLAUDE_CODE_REMOTE -u CLAUDE_PROJECT_DIR timeout 600 claude -p --model "$model" --plugin-dir "$plugin" \
  --setting-sources project --strict-mcp-config --max-budget-usd 0.3 "$@" 2> "$work/err"); }

# 1. sem ferramentas: o texto da skill está no contexto?
out=$(cl --disallowedTools "Skill,Read,Bash,Grep,Glob,Agent" --output-format json \
  "Sem usar ferramentas: seu contexto contém o texto 'Escada de correção' ou o título '### SIMPLES'? Se sim, copie literalmente a frase logo depois de '### SIMPLES'. Se não, responda só NAO_ESTA." | jq -r '.result // ""')
[ -n "$out" ] || { echo "ERRO: claude -p não respondeu (autenticação?): $(tail -3 "$work/err")"; exit 2; }
if grep -q 'NAO_ESTA' <<< "$out"; then echo "ok [sem pré-carga]: o agente principal não recebe a skill pelo skills:"
elif grep -qi 'plano curto' <<< "$out"; then echo "DIVERGIU [sem pré-carga]: a skill já chega no contexto (a instrução do agente fica redundante)"; fails=$((fails + 1))
else echo "INCONCLUSIVO [sem pré-carga]: $(head -c 200 <<< "$out")"; fails=$((fails + 1)); fi

# 2. com ferramentas: a primeira chamada é a Skill com a lead, em três sessões
for i in 1 2 3; do
  first=$(cl --permission-mode bypassPermissions --output-format stream-json --verbose --max-turns 3 "O que temos para fazer neste projeto?" \
    | jq -rc 'select(.type=="assistant") | .message.content[] | select(.type=="tool_use") | [.name, (.input.skill // "")]' | head -1)
  if [[ "$first" =~ ^\[\"Skill\",\"(wstack:)?lead\"\]$ ]]; then echo "ok [carga $i]: primeira chamada $first"
  else echo "DIVERGIU [carga $i]: primeira chamada ${first:-nenhuma}"; fails=$((fails + 1)); fi
done

[ "$fails" -eq 0 ] && echo "prove-lead-skill: como esperado" || { echo "prove-lead-skill: $fails divergência(s)"; exit 1; }
