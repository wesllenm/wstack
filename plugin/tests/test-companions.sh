#!/usr/bin/env bash
# Casos dos repositórios companheiros (chave companion do risk.conf, companions.mjs) com dois repositórios git de
# verdade, app e servico, lado a lado: a validação da lista, o classify-diff.sh --companions, o
# verify-on-stop (o companheiro vermelho bloqueia o Stop; o aprendizado fica no projeto) e o checkpoint-tests (o commit
# no companheiro usa o risk.conf dele). Sem rede.
# Uso: test-companions.sh [<pasta do plugin>]
# Código: 0 todos passaram, 1 algum falhou, 2 uso errado.
set -uo pipefail

plugin=$(cd "${1:-$(dirname "$0")/..}" && pwd -P)
[ -f "$plugin/hooks/companions.mjs" ] || { echo "companions.mjs não encontrado" >&2; exit 2; }
command -v jq > /dev/null || { echo "jq ausente" >&2; exit 2; }
work=$(mktemp -d "${TMPDIR:-/tmp}/claude-comp-XXXX")
work=$(cd "$work" && pwd -P)
trap 'rm -rf "$work"' EXIT
fails=0
fail() { echo "FALHOU [$1]: $2"; fails=$((fails + 1)); }
gitc() { git -C "$1" -c user.email=t@t -c user.name=t "${@:2}"; }

# par novo: app (projeto) e servico (companheiro), cada um com risk.conf e um commit base
par() { # par <nome> <linhas extras do risk.conf do app>...
  local d="$work/$1"; shift
  P=$d/app; C=$d/servico
  for r in "$P" "$C"; do
    git init -q "$r"; mkdir -p "$r/.claude"; printf 'base = HEAD\n' > "$r/.claude/risk.conf"
    printf 'x\n' > "$r/a.cs"; gitc "$r" add -A; gitc "$r" commit -qm base
  done
  printf 'companion = ../servico\n' >> "$P/.claude/risk.conf"
  local l; for l in "$@"; do printf '%s\n' "$l" >> "$P/.claude/risk.conf"; done
  gitc "$P" commit -qam conf
}

# --- companions.mjs: só vale raiz de repositório git com risk.conf, diferente do projeto
par lista 'companion = ../nada' 'companion = .' 'companion = /etc'
git init -q "$work/lista/Solto"
printf 'companion = ../Solto\n' >> "$P/.claude/risk.conf"
out=$(cd "$P" && CLAUDE_PROJECT_DIR=$P node "$plugin/hooks/companions.mjs")
[ "$out" = "$C" ] || fail lista-valida "$out"
s=$(cd "$P" && CLAUDE_PROJECT_DIR=$P node "$plugin/hooks/companions.mjs" --session)
for t in 'companion = ../nada ignorado: a pasta não existe' 'companion = . ignorado: é o próprio projeto' \
  'companion = /etc ignorado' 'companion = ../Solto ignorado: o repositório não tem .claude/risk.conf' 'Repositórios companheiros (risk.conf, companion): ../servico'; do
  grep -qF -- "$t" <<< "$s" || fail "session: $t" "$s"
done

# --- classify-diff --companions: o maior nível, e COMPLEXA quando os dois mudam código
classify() { CLAUDE_PROJECT_DIR=$P bash "$plugin/scripts/classify-diff.sh" --companions; }
par risco
printf 'y\n' >> "$P/a.cs"
[ "$(classify | head -1)" = TRIVIAL ] || fail risco-so-projeto "$(classify | tr '\n' '|')"
grep -qx 'repositório: servico TRIVIAL' <<< "$(classify)" || fail risco-lista-companheiro "$(classify | tr '\n' '|')"
printf 'y\n' >> "$C/a.cs"
[ "$(classify | head -1)" = COMPLEXA ] || fail risco-dois-com-codigo "$(classify | tr '\n' '|')"
grep -qF 'código mudou em 2 repositórios' <<< "$(classify)" || fail risco-motivo "$(classify | tr '\n' '|')"
gitc "$C" checkout -q a.cs; printf 'doc\n' > "$C/README.md"
[ "$(classify | head -1)" = TRIVIAL ] || fail risco-doc-no-companheiro "$(classify | tr '\n' '|')"
planned() { CLAUDE_PROJECT_DIR=$P bash "$plugin/scripts/classify-diff.sh" --companions --paths "$@"; }
[ "$(planned a.cs ../servico/b.cs | head -1)" = COMPLEXA ] || fail planejado-dois "$(planned a.cs ../servico/b.cs | tr '\n' '|')"
out=$(planned ../servico/b.cs)
grep -qx 'repositório: servico SIMPLES' <<< "$out" || fail planejado-so-companheiro "$(tr '\n' '|' <<< "$out")"
grep -q 'repositório: app' <<< "$out" && fail planejado-sem-projeto "$(tr '\n' '|' <<< "$out")"
[ "$(planned a.cs docs/x.md | head -1)" = SIMPLES ] || fail planejado-so-projeto "$(planned a.cs docs/x.md | tr '\n' '|')"
# piso configurável (companion_min_level, no risk.conf do projeto): uma linha de código em cada repositório é TRIVIAL em
# cada um, e o piso decide o nível da tarefa; abaixo de COMPLEXA só vale com validade e motivo; mais de uma linha
# válida, vale a mais alta
np=0
for f in 'SIMPLES | vence: 2999-12-31 | motivo: quase toda tarefa toca os dois=SIMPLES' \
  'TRIVIAL | vence: 2999-12-31 | motivo: x=TRIVIAL' 'CRITICA=CRITICA' 'COMPLEXA=COMPLEXA' \
  'SIMPLES=COMPLEXA' 'SIMPLES | vence: 2000-01-01 | motivo: x=COMPLEXA' 'SIMPLES | vence: 2999-12-31=COMPLEXA' \
  'BAIXO | vence: 2999-12-31 | motivo: x=COMPLEXA'; do
  np=$((np + 1)); par "piso-$np" "companion_min_level = ${f%=*}"
  printf 'y\n' >> "$P/a.cs"; printf 'y\n' >> "$C/a.cs"
  got=$(classify | head -1)
  [ "$got" = "${f##*=}" ] || fail "piso: ${f%=*}" "esperado ${f##*=}, obtido $got: $(classify | tr '\n' '|')"
done
par piso-duas 'companion_min_level = TRIVIAL | vence: 2999-12-31 | motivo: x' 'companion_min_level = SIMPLES | vence: 2999-12-31 | motivo: y'
printf 'y\n' >> "$P/a.cs"; printf 'y\n' >> "$C/a.cs"
[ "$(classify | head -1)" = SIMPLES ] || fail piso-duas-linhas "$(classify | tr '\n' '|')"
grep -qF '(piso companion_min_level)' <<< "$(classify)" || fail piso-motivo "$(classify | tr '\n' '|')"
# só um repositório com código: o piso não entra
par piso-um 'companion_min_level = CRITICA'
printf 'y\n' >> "$P/a.cs"
[ "$(classify | head -1)" = TRIVIAL ] || fail piso-so-projeto "$(classify | tr '\n' '|')"
# aviso no SessionStart para o piso ignorado; o piso que vale aparece na linha dos companheiros
par piso-aviso 'companion_min_level = SIMPLES'
s=$(cd "$P" && CLAUDE_PROJECT_DIR=$P node "$plugin/hooks/companions.mjs" --session)
grep -qF 'companion_min_level = SIMPLES ignorado: sem data de vencimento' <<< "$s" || fail piso-aviso "$s"
grep -qF 'no mínimo COMPLEXA quando mais de um muda código' <<< "$s" || fail piso-aviso-padrao "$s"
par piso-valido 'companion_min_level = SIMPLES | vence: 2999-12-31 | motivo: x'
s=$(cd "$P" && CLAUDE_PROJECT_DIR=$P node "$plugin/hooks/companions.mjs" --session)
grep -qF 'no mínimo SIMPLES' <<< "$s" || fail piso-valido-sessao "$s"
grep -q AVISO <<< "$s" && fail piso-valido-sem-aviso "$s"
par risco2
printf 'critical = *a.cs\n' >> "$C/.claude/risk.conf"; gitc "$C" commit -qam crit; printf 'z\n' >> "$C/a.cs"
[ "$(classify | head -1)" = CRITICA ] || fail risco-critica-do-companheiro "$(classify | tr '\n' '|')"
grep -q '^motivo: CRITICA .*(servico)$' <<< "$(classify)" || fail risco-motivo-com-nome "$(classify | tr '\n' '|')"

# --- verify-on-stop: o companheiro vermelho bloqueia; verde segue; o aprendizado fica só no projeto
stop() { jq -cn '{session_id:"s1"}' | CLAUDE_PROJECT_DIR=$P bash "$plugin/hooks/verify-on-stop.sh" > "$work/out" 2> "$work/err"; echo $?; }
par fim
for r in "$P" "$C"; do printf 'verify_solution = a.cs\nverify_build = true\nverify_test = true\n' >> "$r/.claude/risk.conf"; gitc "$r" commit -qam v; done
printf 'mudou\n' >> "$C/a.cs"
[ "$(stop)" = 0 ] || fail fim-companheiro-verde "$(head -c 300 "$work/err")"
sed -i 's/^verify_build = true$/verify_build = false/' "$C/.claude/risk.conf"; gitc "$C" commit -qam vermelho; printf 'de novo\n' >> "$C/a.cs"
rc=$(stop)
[ "$rc" = 2 ] || fail fim-companheiro-vermelho "código $rc: $(head -c 300 "$work/err")"
grep -qF 'Repositório companheiro servico' "$work/err" || fail fim-motivo-com-nome "$(head -c 300 "$work/err")"
# o gate de aprendizado não roda no companheiro: calibração lá, commit de código, sem registro, não bloqueia
par aprende
mkdir -p "$C/docs" && printf '# Calibração\n' > "$C/docs/review-calibration.md" && gitc "$C" add -A && gitc "$C" commit -qm calib
mkdir -p "$C/.claude/.session" && gitc "$C" rev-parse HEAD > "$C/.claude/.session/s1.base"
printf 'codigo\n' >> "$C/a.cs" && gitc "$C" commit -qam codigo
[ "$(stop)" = 0 ] || fail fim-sem-aprendizado-no-companheiro "$(head -c 300 "$work/err")"

# --- checkpoint-tests: o commit no companheiro usa as áreas do risk.conf dele
ck() { # ck <cwd> <comando>: código do hook
  jq -cn --arg c "$2" --arg d "$1" '{hook_event_name:"PreToolUse",tool_name:"Bash",cwd:$d,tool_input:{command:$c}}' |
    CLAUDE_PROJECT_DIR=$P bash "$plugin/hooks/checkpoint-tests.sh" > /dev/null 2> "$work/ckerr"; echo $?
}
par commit
printf 'checkpoint = *.cs -> false\n' >> "$C/.claude/risk.conf"; gitc "$C" commit -qam ck
printf 'y\n' >> "$C/a.cs"
[ "$(ck "$C" 'git commit -m x')" = 2 ] || fail checkpoint-pasta-do-companheiro "$(head -c 200 "$work/ckerr")"
[ "$(ck "$P" 'git -C ../servico commit -m x')" = 2 ] || fail checkpoint-menos-C "$(head -c 200 "$work/ckerr")"
[ "$(ck "$P" 'git commit -m x')" = 0 ] || fail checkpoint-projeto-sem-area "$(head -c 200 "$work/ckerr")"
# repositório fora da lista: vale o risk.conf do projeto (sem área), não o do repositório do comando
sed -i '/^companion = /d' "$P/.claude/risk.conf"; printf 'checkpoint = nada/* -> false\n' >> "$P/.claude/risk.conf"; gitc "$P" commit -qam sem
[ "$(ck "$C" 'git commit -m x')" = 0 ] || fail checkpoint-fora-da-lista "$(head -c 200 "$work/ckerr")"

# --- push-guard: o push no companheiro vale com as regras do risk.conf dele (o app usa feat/, o servico sc/)
push() { # push <cwd> <comando>: ok | ask | deny
  local out rc
  out=$(jq -cn --arg c "$2" --arg d "$1" '{hook_event_name:"PreToolUse",tool_name:"Bash",session_id:"s1",cwd:$d,tool_input:{command:$c}}' |
    CLAUDE_PROJECT_DIR=$P bash "$plugin/hooks/push-guard.sh" 2> "$work/pgerr"); rc=$?
  if [ "$rc" = 2 ]; then echo deny; elif grep -q '"permissionDecision":"ask"' <<< "$out"; then echo ask; elif [ "$rc" = 0 ] && [ -z "$out" ]; then echo ok; else echo "rc=$rc"; fi
}
par empurra
for r in "$P" "$C"; do
  git init -q --bare "$r.git" && git -C "$r" remote add origin "$r.git" && git -C "$r" push -q origin HEAD:refs/heads/main 2> /dev/null
done
printf 'activity_branch = feat/\n' >> "$P/.claude/risk.conf"; gitc "$P" commit -qam act
printf 'activity_branch = sc/\n' >> "$C/.claude/risk.conf"; gitc "$C" commit -qam act
[ "$(push "$P" 'git push -u origin feat/tarefa')" = ok ] || fail push-projeto "$(cat "$work/pgerr")"
[ "$(push "$C" 'git push -u origin sc/tarefa')" = ok ] || fail push-companheiro-pasta "$(cat "$work/pgerr")"
[ "$(push "$P" 'git -C ../servico push -u origin sc/tarefa')" = ok ] || fail push-companheiro-menos-C "$(cat "$work/pgerr")"
[ "$(push "$C" 'git push -u origin feat/tarefa')" = ask ] || fail push-companheiro-prefixo-do-projeto "$(push "$C" 'git push -u origin feat/tarefa')"
[ "$(push "$C" 'git push -u origin main')" = deny ] || fail push-companheiro-main "$(push "$C" 'git push -u origin main')"
grep -qF '(companheiro servico)' "$work/pgerr" || fail push-motivo-com-nome "$(cat "$work/pgerr")"
# verificação pendente no projeto segura o push do companheiro; a do companheiro também
mkdir -p "$P/.claude/.session" && printf 'exceção\n' > "$P/.claude/.session/unverified-s1"
[ "$(push "$C" 'git push -u origin sc/tarefa')" = deny ] || fail push-pendente-no-projeto "$(cat "$work/pgerr")"
rm -f "$P/.claude/.session/unverified-s1"
mkdir -p "$C/.claude/.session" && printf 'exceção\n' > "$C/.claude/.session/unverified-s1"
[ "$(push "$C" 'git push -u origin sc/tarefa')" = deny ] || fail push-pendente-no-companheiro "$(cat "$work/pgerr")"
rm -f "$C/.claude/.session/unverified-s1"
# a concessão digitada no projeto vale para o push do companheiro (teto TRIVIAL, mudança SIMPLES no servico)
unset CLAUDE_CODE_REMOTE
jq -nc '{session_id: "s1", hook_event_name: "UserPromptSubmit", prompt: "/wstack:conceder tarefa até TRIVIAL"}' |
  CLAUDE_PROJECT_DIR=$P node "$plugin/hooks/concessao.mjs" > /dev/null
git -C "$C" push -q origin HEAD:refs/heads/main 2> /dev/null # o risk.conf do servico já no remoto: o teto é o único pedido
gitc "$C" checkout -q -b sc/tarefa; seq 1 80 > "$C/b.cs"; gitc "$C" add -A; gitc "$C" commit -qm grande
[ "$(push "$C" 'git push -u origin sc/tarefa')" = ask ] || fail push-companheiro-concessao "$(push "$C" 'git push -u origin sc/tarefa')"
grep -qF 'acima do teto TRIVIAL' <<< "$(jq -cn --arg c 'git push -u origin sc/tarefa' --arg d "$C" '{hook_event_name:"PreToolUse",tool_name:"Bash",session_id:"s1",cwd:$d,tool_input:{command:$c}}' | CLAUDE_PROJECT_DIR=$P bash "$plugin/hooks/push-guard.sh")" || fail push-companheiro-concessao-motivo "sem o teto no motivo"
[ "$(CLAUDE_CODE_REMOTE=true push "$C" 'git push -u origin sc/tarefa')" = deny ] || fail push-companheiro-concessao-nuvem "$(cat "$work/pgerr")"
grep -qF 'recusado: push para a main' "$work/pgerr" && fail push-companheiro-concessao-sufixo "$(cat "$work/pgerr")"
jq -nc '{session_id: "s1", hook_event_name: "UserPromptSubmit", prompt: "/wstack:conceder revogar"}' |
  CLAUDE_PROJECT_DIR=$P node "$plugin/hooks/concessao.mjs" > /dev/null
[ "$(push "$C" 'git push -u origin sc/tarefa')" = ok ] || fail push-companheiro-sem-concessao "$(cat "$work/pgerr")"
gitc "$C" checkout -q -; gitc "$C" branch -qD sc/tarefa
# repositório fora da lista: estranho, pede aprovação
sed -i '/^companion = /d' "$P/.claude/risk.conf"; gitc "$P" commit -qam sem
[ "$(push "$C" 'git push -u origin sc/tarefa')" = ask ] || fail push-fora-da-lista "$(push "$C" 'git push -u origin sc/tarefa')"

if [ "$fails" -eq 0 ]; then echo "test-companions: todos os casos passaram"; exit 0; fi
echo "test-companions: $fails falha(s)"
exit 1
