#!/usr/bin/env bash
# Casos do registro-lembrete (PostToolUse em Bash e em edição): depois de um comando git que cria commit e deixa commit
# de código da sessão sem linha de Registro, o hook devolve additionalContext com o formato e os valores desta sessão;
# depois da edição do arquivo de calibração com pedidos: abaixo da transcrição, devolve o valor certo; em qualquer outro caso,
# fica calado. Sem rede.
# Uso: test-registro-lembrete.sh [<registro-lembrete.sh>]
# Código: 0 todos passaram, 1 algum falhou, 2 uso errado.
set -uo pipefail

hook=${1:-$(dirname "$0")/../hooks/registro-lembrete.sh}
[ -f "$hook" ] || { echo "registro-lembrete.sh não encontrado: $hook" >&2; exit 2; }
hook=$(cd "$(dirname "$hook")" && pwd -P)/$(basename "$hook")
work=$(mktemp -d "${TMPDIR:-/tmp}/claude-rl-XXXX")
trap 'rm -rf "$work"' EXIT
fails=0
gitc() { git -C "$proj" -c user.email=t@t -c user.name=t "$@"; }
fail_msg() { echo "FALHOU [$1]"; fails=$((fails + 1)); }

proj=$work/p; git init -q "$proj"; mkdir -p "$proj/.claude/.session" "$proj/docs"
printf '# Calibração\n\n## Registro\n\n' > "$proj/docs/review-calibration.md"
printf 'x\n' > "$proj/a.txt"; gitc add -A; gitc commit -qm base
gitc rev-parse HEAD > "$proj/.claude/.session/s1.base"

tr=$work/sessao.jsonl
{
  jq -cn '{type:"assistant",message:{role:"assistant",content:[{type:"tool_use",id:"s",name:"Skill",input:{skill:"wstack:tdd"}}]}}'
  jq -cn '{type:"user",message:{role:"user",content:[{type:"tool_result",tool_use_id:"s",content:"ok"}]}}'
  jq -cn '{type:"assistant",message:{role:"assistant",content:[{type:"tool_use",id:"b",name:"Bash",input:{command:"ls .claude/hooks"}}]}}'
  jq -cn --arg o '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"ask","permissionDecisionReason":"path-guard: trava"}}' \
    '{type:"attachment",uuid:"u1",attachment:{type:"hook_success",hookName:"PreToolUse:Bash",hookEvent:"PreToolUse",toolUseID:"b",stdout:$o,exitCode:0}}'
} > "$tr"

run() { # run <comando da ferramenta Bash>, ou run --edit <ferramenta> <caminho>: a saída do hook em $work/out
  local in
  if [ "$1" = --edit ]; then
    in=$(jq -cn --arg n "$2" --arg p "$3" --arg t "$tr" '{session_id:"s1",transcript_path:$t,hook_event_name:"PostToolUse",tool_name:$n,tool_input:{file_path:$p},tool_response:{}}')
  else
    in=$(jq -cn --arg c "$1" --arg t "$tr" '{session_id:"s1",transcript_path:$t,hook_event_name:"PostToolUse",tool_name:"Bash",tool_input:{command:$c},tool_response:{stdout:"",stderr:""}}')
  fi
  printf '%s' "$in" | CLAUDE_PROJECT_DIR=$proj bash "$hook" > "$work/out" 2> "$work/err"
  echo $?
}
edita_calado() { # edita_calado <caso> <ferramenta> <caminho>
  local rc; rc=$(run --edit "$2" "$3")
  [ "$rc" = 0 ] && [ ! -s "$work/out" ] || fail_msg "$1: esperado silêncio, obtido código $rc: $(head -c 300 "$work/out")"
}
edita_corrige() { # edita_corrige <caso> <ferramenta> <caminho>: o contexto diz o valor certo de pedidos:
  local rc ctx; rc=$(run --edit "$2" "$3")
  ctx=$(jq -r '.hookSpecificOutput.additionalContext // empty' "$work/out" 2> /dev/null)
  [ "$rc" = 0 ] && grep -qF "'— pedidos: 1 (hooks)'" <<< "$ctx" || fail_msg "$1: sem a correção de pedidos: (código $rc): $(head -c 300 "$work/out")"
}
cal=$proj/docs/review-calibration.md
linha() { printf -- '- 2026-12-14 — t — TRIVIAL — achados: 0 — aprendizado: nenhum — %s— princípios: tdd (carregadas: 1)\n' "$1" >> "$cal"; }
calado() { # calado <caso> <comando>
  local rc; rc=$(run "$2")
  [ "$rc" = 0 ] && [ ! -s "$work/out" ] || fail_msg "$1: esperado silêncio, obtido código $rc: $(head -c 300 "$work/out")"
}
lembra() { # lembra <caso> <comando>
  local rc ctx; rc=$(run "$2")
  [ "$rc" = 0 ] || { fail_msg "$1: código $rc: $(head -c 300 "$work/err")"; return; }
  ctx=$(jq -r 'select(.hookSpecificOutput.hookEventName == "PostToolUse") | .hookSpecificOutput.additionalContext' "$work/out" 2> /dev/null)
  [ -n "$ctx" ] || { fail_msg "$1: sem additionalContext: $(head -c 300 "$work/out")"; return; }
  grep -q 'AAAA-MM-DD — <tarefa' <<< "$ctx" || fail_msg "$1: sem o formato da linha"
  grep -qE 'pedidos: 1 \(hooks\); skills carregadas: .*tdd' <<< "$ctx" || fail_msg "$1: sem os valores da transcrição"
}

# só o commit de documentação: o gate não cobra, o lembrete não fala
printf 'plano\n' > "$proj/docs/plano.md"; gitc add -A; gitc commit -qm plano
calado commit-so-docs 'git commit -m plano'
# linha gravada antes de qualquer commit de código: o gate não cobra, a conferência não fala
linha 'pedidos: 0 '
edita_calado edicao-sem-commit-de-codigo Edit "$cal"
sed -i '$d' "$cal"
# commit de código sem Registro: lembra, em qualquer forma de chamar o commit
printf 'codigo\n' >> "$proj/a.txt"; gitc commit -qam codigo
lembra commit-de-codigo 'git add -A && git commit -m "feat: x"'
lembra commit-com-opcao-do-git 'git -C . -c user.name=t commit -qF /tmp/msg'
# outro comando, mesmo com o Registro pendente: calado (o lembrete é do momento do commit)
calado outro-comando 'git status'
calado commit-tree 'git commit-tree HEAD^{tree}'
calado merge-base 'git merge-base HEAD main'
# comandos que criam ou refazem commit também lembram (o rebase refaz o commit local de antes da sessão)
lembra rebase 'git rebase origin/feat/frete && git log --oneline -3'
lembra merge 'git merge --no-edit FETCH_HEAD'
lembra cherry-pick 'git cherry-pick abc123'
lembra pull 'git pull --rebase origin main'
lembra revert 'git revert --no-edit HEAD'
calado texto-com-commit 'echo git-commit'
# a linha gravada com pedidos: abaixo da transcrição (1 pedido): a edição já diz o valor certo, por qualquer ferramenta
# e caminho relativo; com o valor certo, acima, ou em outro arquivo, calado
linha 'pedidos: 0 (hooks) '
edita_corrige edicao-pedidos-abaixo Edit "$cal"
edita_corrige edicao-caminho-relativo Write docs/review-calibration.md
sed -i '$d' "$cal"; linha ''
edita_corrige edicao-pedidos-ausente MultiEdit "$cal"
sed -i '$d' "$cal"; linha 'pedidos: 1 (hooks) '
edita_calado edicao-pedidos-certo Edit "$cal"
sed -i '$d' "$cal"; linha 'pedidos: 3 (hooks) '
edita_calado edicao-pedidos-acima Edit "$cal"
edita_calado edicao-outro-arquivo Edit "$proj/a.txt"
sed -i '$d' "$cal"
# Registro alterado ainda sem commit, ou commitado depois do código: calado
printf -- '- 2026-12-14 — t — TRIVIAL — achados: 0 — aprendizado: nenhum — pedidos: 1 — princípios: tdd (carregadas: 1)\n' >> "$proj/docs/review-calibration.md"
calado registro-sem-commit 'git commit -m x'
gitc commit -qam registro
calado registro-commitado 'git commit -m registro'
# código de novo depois do Registro: lembra outra vez
printf 'codigo2\n' >> "$proj/a.txt"; gitc commit -qam codigo2
lembra codigo-depois-do-registro 'git commit -am codigo2'
# sem o HEAD do início da sessão, sem o arquivo de calibração ou com session_id fora do formato: calado
mv "$proj/.claude/.session/s1.base" "$work/base"
calado sem-base 'git commit -m x'
mv "$work/base" "$proj/.claude/.session/s1.base"
mv "$proj/docs/review-calibration.md" "$work/cal"
calado sem-calibracao 'git commit -m x'
mv "$work/cal" "$proj/docs/review-calibration.md"
rc=$(jq -cn '{session_id:"../x",tool_input:{command:"git commit -m x"}}' | CLAUDE_PROJECT_DIR=$proj bash "$hook" 2>&1 > "$work/out"; echo $?)
[ "$rc" = 0 ] && [ ! -s "$work/out" ] || fail_msg 'sessao-fora-do-formato: não ficou calado'

[ "$fails" -eq 0 ] && echo "test-registro-lembrete: todos os casos passaram"
[ "$fails" -eq 0 ]
