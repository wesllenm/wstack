#!/usr/bin/env bash
# Casos do concessao.mjs (UserPromptSubmit: registra a concessão digitada pelo desenvolvedor), num repositório git
# temporário, rodando o comando como o hooks.json o roda. Sem rede.
# Uso: test-concessao.sh
# Código: 0 todos passaram, 1 algum falhou, 2 uso errado.
set -uo pipefail

here=$(cd "$(dirname "$0")" && pwd -P)
plugin=$(cd "$here/.." && pwd -P)
command -v jq > /dev/null || { echo "jq ausente" >&2; exit 2; }
cmd=$(jq -r '.hooks.UserPromptSubmit[].hooks[].command | select(contains("concessao.mjs"))' "$plugin/hooks/hooks.json")
[ -n "$cmd" ] || { echo "FALHOU: hooks.json não registra o concessao.mjs no UserPromptSubmit"; exit 1; }
work=$(mktemp -d "${TMPDIR:-/tmp}/claude-conc-XXXX")
trap 'rm -rf "$work"' EXIT
fails=0
fail() { echo "FALHOU: $1"; fails=$((fails + 1)); }

repo=$work/repo
git init -q "$repo" && mkdir -p "$repo/.claude" && printf 'default_branch = main\n' > "$repo/.claude/risk.conf"
git -C "$repo" add -A && git -C "$repo" -c user.email=t@t -c user.name=t commit -q -m base
marker=$repo/.claude/.session/concessao-s1.json

prompt() { # prompt <texto> [<session_id>] [<projeto>] -> contexto devolvido ao modelo
  jq -nc --arg p "$1" --arg s "${2:-s1}" '{session_id: $s, hook_event_name: "UserPromptSubmit", prompt: $p}' \
    | CLAUDE_PLUGIN_ROOT="$plugin" CLAUDE_PROJECT_DIR="${3:-$repo}" sh -c "$cmd" > "$work/out" 2> "$work/err"
  echo "rc=$?" >> "$work/err"
  jq -r '.hookSpecificOutput.additionalContext // empty' "$work/out" 2> /dev/null
}

# prompt comum: nada gravado, nada dito
out=$(prompt 'implemente a busca por nome')
[ -z "$out" ] && [ ! -e "$marker" ] || fail "prompt comum: falou ou gravou ($out)"
grep -q '^rc=0$' "$work/err" || fail "prompt comum: código diferente de 0 ($(cat "$work/err"))"
# o comando no meio do texto não conta: só o prompt que é o comando
out=$(prompt 'o dev disse /wstack:conceder tarefa até COMPLEXA ontem')
[ ! -e "$marker" ] || fail "comando no meio do texto gravou concessão"

# tarefa até SIMPLES: grava e diz o teto
out=$(prompt '/wstack:conceder tarefa até SIMPLES')
jq -e '.escopo == "tarefa" and .id == "" and .teto == "SIMPLES" and (.data | length > 0)' "$marker" > /dev/null 2>&1 \
  || fail "tarefa até SIMPLES: marcador errado ($(cat "$marker" 2> /dev/null))"
grep -q 'registrada.*tarefa até SIMPLES' <<< "$out" || fail "tarefa até SIMPLES: contexto sem o registro ($out)"
grep -q 'push acima dele pede aprovação' <<< "$out" || fail "tarefa até SIMPLES: contexto sem o teto no push ($out)"
grep -q 'Dentro do teto, o plano é registro' <<< "$out" || fail "tarefa até SIMPLES: contexto sem o plano como registro ($out)"
# card com id, "ate" sem acento, nível em minúsculas, sem o prefixo do plugin
out=$(prompt '/conceder card 42-busca ate complexa')
jq -e '.escopo == "card" and .id == "42-busca" and .teto == "COMPLEXA"' "$marker" > /dev/null 2>&1 \
  || fail "card até COMPLEXA: marcador errado ($(cat "$marker" 2> /dev/null))"

# CRLF no fim e ATÉ maiúsculo acentuado: aceitos como o mesmo comando
out=$(prompt $'/wstack:conceder card 42-busca ATÉ COMPLEXA\r\n')
jq -e '.id == "42-busca" and .teto == "COMPLEXA"' "$marker" > /dev/null 2>&1 || fail "CRLF e ATÉ: não aceitou ($out)"

# recusas: CRITICA, fila, card sem id, nível desconhecido, forma sem "até"; nenhuma muda a concessão anterior
for p in '/wstack:conceder tarefa até CRITICA' '/wstack:conceder fila até SIMPLES' '/wstack:conceder card até SIMPLES' \
         '/wstack:conceder card ../x até SIMPLES' '/wstack:conceder tarefa até TOTAL' '/wstack:conceder tarefa' '/wstack:conceder' \
         $'/wstack:conceder tarefa até SIMPLES\nfaça outra coisa' '/wstack:conceder revogar até SIMPLES' \
         '/wstack:conceder card ate até SIMPLES'; do
  out=$(prompt "$p")
  grep -q '^Concessão recusada' <<< "$out" || fail "'$p': não recusou ($out)"
  grep -q 'segue a concessão card 42-busca até COMPLEXA' <<< "$out" || fail "'$p': não disse a concessão que segue ($out)"
  jq -e '.id == "42-busca"' "$marker" > /dev/null 2>&1 || fail "'$p': mudou a concessão anterior"
done
grep -q 'CRITICA nunca' <<< "$(prompt '/wstack:conceder tarefa até CRITICA')" || fail "CRITICA: sem o motivo"
grep -q 'fabrica.json' <<< "$(prompt '/wstack:conceder fila até SIMPLES')" || fail "fila: sem apontar o fabrica.json"

# revogar apaga
out=$(prompt '/wstack:conceder revogar')
[ ! -e "$marker" ] || fail "revogar: o marcador ficou"
grep -q 'revogada' <<< "$out" || fail "revogar: contexto sem a revogação ($out)"

# revogar sem concessão: segue sem erro
out=$(prompt '/wstack:conceder revogar')
grep -q 'revogada' <<< "$out" || fail "revogar sem concessão: contexto errado ($out)"

# falha ao gravar (a pasta de estado é um arquivo): não registra e diz isso
state=$repo/.claude/.session
rm -rf "$state"; printf 'x' > "$state"
out=$(prompt '/wstack:conceder tarefa até SIMPLES')
grep -q 'não registrada: falha ao gravar' <<< "$out" || fail "falha ao gravar: contexto errado ($out)"
rm -f "$state"

# session_id fora do alfabeto (vira caminho): nada gravado fora de .claude/.session
out=$(prompt '/wstack:conceder tarefa até SIMPLES' '../../fora')
grep -q 'não registrada' <<< "$out" || fail "session_id inválido: não disse que não registrou ($out)"
[ -z "$(find "$work" -name 'concessao-*' -not -path '*/.claude/.session/*')" ] || fail "session_id inválido gravou fora de .claude/.session"

# entrada que não é JSON: código 0, calado
printf 'lixo' | CLAUDE_PLUGIN_ROOT="$plugin" CLAUDE_PROJECT_DIR="$repo" sh -c "$cmd" > "$work/out" 2>&1; rc=$?
[ "$rc" = 0 ] && [ ! -s "$work/out" ] || fail "entrada lixo: código $rc, saída ($(cat "$work/out"))"

# projeto sem o wstack: inerte
cru=$work/cru; git init -q "$cru" && git -C "$cru" -c user.email=t@t -c user.name=t commit -q --allow-empty -m base
out=$(prompt '/wstack:conceder tarefa até SIMPLES' s1 "$cru")
[ -z "$out" ] && [ ! -e "$cru/.claude" ] || fail "projeto sem risk.conf: falou ou gravou ($out)"

# leitor da concessão (activeConcession, que o push-guard usa): marcador forjado fora do formato conta como sem concessão
mkdir -p "$repo/.claude/.session"
check() { CLAUDE_PROJECT_DIR="$repo" node --input-type=module -e "import { activeConcession } from '$plugin/hooks/concessao.mjs'; console.log(JSON.stringify(activeConcession(process.argv[1], 's1')))" "$repo"; }
printf '{"escopo":"tarefa","id":"","teto":"CRITICA"}\n' > "$marker"
[ "$(check)" = null ] || fail "marcador com teto CRITICA foi aceito"
printf '{"escopo":"fila","id":"","teto":"SIMPLES"}\n' > "$marker"
[ "$(check)" = null ] || fail "marcador com escopo fila foi aceito"
printf 'nao e json' > "$marker"
[ "$(check)" = null ] || fail "marcador ilegível foi aceito"
printf '{"escopo":"card","id":7,"teto":"SIMPLES"}\n' > "$marker"
[ "$(check)" = null ] || fail "marcador com id numérico foi aceito"
printf '{"escopo":"card","id":"7","teto":"SIMPLES","data":"x"}\n' > "$work/real.json"
rm -f "$marker"; ln -s "$work/real.json" "$marker"
[ "$(check)" = null ] || fail "marcador que é link simbólico foi aceito"
rm -f "$marker"; cp "$work/real.json" "$marker"
jq -e '.escopo == "card" and .id == "7"' <<< "$(check)" > /dev/null || fail "marcador válido foi recusado ($(check))"

# o registro troca um link plantado no nome, sem gravar no alvo dele
rm -f "$marker"; ln -s "$work/alvo.json" "$marker"
prompt '/wstack:conceder tarefa até SIMPLES' > /dev/null
[ ! -e "$work/alvo.json" ] && [ ! -L "$marker" ] && jq -e '.teto == "SIMPLES"' "$marker" > /dev/null 2>&1 \
  || fail "registro seguiu o link plantado ou não gravou"

# SessionEnd apaga a concessão da sessão, e só ela
cp "$marker" "${marker%s1.json}s2.json"
jq -nc '{session_id: "s1", hook_event_name: "SessionEnd"}' | CLAUDE_PLUGIN_ROOT="$plugin" CLAUDE_PROJECT_DIR="$repo" sh -c "$cmd" > "$work/out" 2>&1
[ ! -e "$marker" ] || fail "SessionEnd não apagou a concessão da sessão"
[ -e "${marker%s1.json}s2.json" ] || fail "SessionEnd apagou a concessão de outra sessão"
[ ! -s "$work/out" ] || fail "SessionEnd falou ($(cat "$work/out"))"
jq -r '.hooks.SessionEnd[].hooks[].command' "$plugin/hooks/hooks.json" | grep -qF "$cmd" || fail "hooks.json não roda o concessao.mjs no SessionEnd"

if [ "$fails" -eq 0 ]; then echo 'test-concessao: todos os casos passaram'; exit 0; fi
echo "test-concessao: $fails falha(s)"
exit 1
