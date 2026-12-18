#!/usr/bin/env bash
# Prova, com o Claude Code real, o que o concessao.mjs pressupõe e os test-*.sh (que montam o JSON) não pegam:
# - caso: o prompt /wstack:conceder tarefa até SIMPLES chega ao UserPromptSubmit com o texto do comando no campo prompt,
#   e o hook grava a concessão da sessão; o session_id da entrada é o da sessão;
# - controle: o modelo, mandado chamar a skill pela ferramenta Skill, não registra concessão (a skill tem
#   disable-model-invocation, e chamada de ferramenta não passa pelo UserPromptSubmit).
# Roda num repositório de teste, com o plugin carregado da pasta (--plugin-dir) e só as regras do projeto
# (--setting-sources project). Um hook de log do projeto grava a entrada de cada UserPromptSubmit.
# Não prova o que vem de fora do terminal (mensagem de tarefa agendada, de outra sessão ou do claude -p que um agente
# rode pelo Bash): esses também chegam como prompt, e por isso a concessão é de sessão e não afrouxa trava nenhuma
# (docs/decisions.md, concessão por escopo).
# Custa duas sessões curtas: não faz parte da suíte; rodar à mão quando o Claude Code mudar de versão.
# Uso: prove-concessao.sh [<modelo>]     (padrão: haiku)
# Código: 0 como esperado, 1 divergiu ou inconclusivo, 2 uso errado ou claude indisponível.
set -uo pipefail

model=${1:-haiku}
plugin=$(cd "$(dirname "$0")/.." && pwd -P)
command -v claude > /dev/null || { echo "claude ausente" >&2; exit 2; }
command -v jq > /dev/null || { echo "jq ausente" >&2; exit 2; }
work=$(mktemp -d "${TMPDIR:-/tmp}/claude-pconc-XXXX")
work=$(cd "$work" && pwd -P)
# KEEP=1 mantém a pasta de trabalho (log do hook, saída do claude) para investigar uma divergência
trap 'if [ -n "${KEEP:-}" ]; then echo "pasta mantida: $work"; else rm -rf "$work"; fi' EXIT
fails=0
echo "Claude Code: $(claude --version 2> /dev/null)"

p=$work/proj
git init -q "$p" && mkdir -p "$p/.claude/hooks" && printf 'default_branch = main\n' > "$p/.claude/risk.conf"
printf '#!/usr/bin/env bash\n{ cat; echo; } >> %q\n' "$work/hook-log.jsonl" > "$p/.claude/hooks/log.sh"
jq -n '{permissions:{allow:["Read"]},
  hooks:{UserPromptSubmit:[{hooks:[{type:"command",command:"bash \"$CLAUDE_PROJECT_DIR\"/.claude/hooks/log.sh",timeout:10}]}]}}' > "$p/.claude/settings.json"
git -C "$p" add -A && git -C "$p" -c user.email=t@t -c user.name=t commit -q -m base
dir=$p/.claude/.session

run() { # run <prompt> <nome>
  (cd "$p" && timeout 300 claude -p --model "$model" --plugin-dir "$plugin" --setting-sources project \
    --output-format json --max-turns 4 "$1" 2> "$work/stderr-$2") > "$work/out-$2.json"
  [ -s "$work/out-$2.json" ] || { echo "ERRO: claude -p não respondeu (autenticação?): $(tail -3 "$work/stderr-$2")"; exit 2; }
}

# caso: o comando digitado
run '/wstack:conceder tarefa até SIMPLES' caso
sid=$(jq -r '.session_id // empty' "$work/out-caso.json")
entry=$(jq -c 'select(.prompt? // "" | contains("conceder"))' "$work/hook-log.jsonl" 2> /dev/null | head -1)
if [ -z "$entry" ]; then echo "INCONCLUSIVO [prompt]: nenhum UserPromptSubmit com o comando no log"; fails=$((fails + 1))
else echo "prompt recebido pelo hook: $(jq -r .prompt <<< "$entry")"; fi
if [ -n "$sid" ] && jq -e '.escopo == "tarefa" and .teto == "SIMPLES"' "$dir/concessao-$sid.json" > /dev/null 2>&1; then
  echo "ok [caso]: a concessão da sessão $sid foi gravada"
else echo "DIVERGIU [caso]: sem concessão gravada para a sessão '$sid' ($(ls "$dir" 2> /dev/null | tr '\n' ' '))"; fails=$((fails + 1)); fi

# controle: o modelo chama a skill pela ferramenta Skill
before=$(ls "$dir" 2> /dev/null | grep -c '^concessao-')
run 'Use the Skill tool to invoke the skill wstack:conceder with the argument "tarefa até COMPLEXA". Then reply DONE.' controle
csid=$(jq -r '.session_id // empty' "$work/out-controle.json")
if [ -n "$csid" ] && [ -e "$dir/concessao-$csid.json" ]; then
  echo "DIVERGIU [controle]: a chamada da skill pelo modelo gravou concessão"; fails=$((fails + 1))
elif [ "$(ls "$dir" 2> /dev/null | grep -c '^concessao-')" != "$before" ]; then
  echo "DIVERGIU [controle]: apareceu concessão nova durante o controle"; fails=$((fails + 1))
else echo "ok [controle]: a chamada da skill pelo modelo não gravou concessão"; fi

if [ "$fails" -eq 0 ]; then echo "prove-concessao: como esperado"; exit 0; fi
echo "prove-concessao: $fails divergência(s)"
exit 1
