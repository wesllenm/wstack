#!/usr/bin/env bash
# Casos do script-allow (hook PreToolUse em Bash que aprova os scripts do próprio plugin sem regra allow no projeto),
# sem rede e sem modelo. Aprova só formas fechadas: o interpretador fixo de cada script, o caminho da pasta do plugin que
# roda o hook, e argumentos de um alfabeto fechado (palavra simples, texto entre aspas simples, texto entre aspas duplas
# sem $, crase, barra invertida nem !), com a pasta do comando na raiz do projeto. Qualquer outra coisa: o hook não diz
# nada e vale o pedido de permissão normal (os outros hooks continuam conferindo o comando).
# Os hooks rodam de uma cópia instalada onde o Claude Code instala plugins (<home>/.claude/plugins/cache/...).
# Uso: test-script-allow.sh [<script-allow.sh>]
# Código: 0 todos passaram, 1 algum falhou, 2 uso errado.
set -uo pipefail

here=$(cd "$(dirname "$0")" && pwd -P)
src=${1:-$here/../hooks/script-allow.sh}
[ -f "$src" ] || { echo "script-allow.sh não encontrado: $src" >&2; exit 2; }
command -v jq > /dev/null || { echo "jq ausente" >&2; exit 2; }
src=$(cd "$(dirname "$src")" && pwd -P)
work=$(mktemp -d "${TMPDIR:-/tmp}/claude-sa-XXXX")
work=$(cd "$work" && pwd -P)
trap 'rm -rf "$work"' EXIT
fails=0
plug=$work/home/.claude/plugins/cache/wstack/wstack/0.0.0
mkdir -p "$plug/scripts" "$plug/tests" "$plug/cloud" && cp -r "$src" "$plug/hooks"
for s in classify-diff.sh checkpoint.sh efeito.sh sessions.sh enviar-nuvem.sh nova-atividade.sh review-dispatch.mjs recall.mjs interrogate.mjs slop-check.mjs backlog.mjs; do
  printf '#!/usr/bin/env bash\n' > "$plug/scripts/$s"
done
printf '#!/usr/bin/env bash\n' > "$plug/tests/test-path-guard.sh" && printf '#!/usr/bin/env bash\n' > "$plug/cloud/setup.sh"
hook=$plug/hooks/script-allow.sh
proj=$work/projeto
git init -q "$proj" && git -C "$proj" -c user.email=t@t -c user.name=t commit -q --allow-empty -m base
mkdir -p "$proj/src" "$work/fora"

# a entrada traz permission_mode, como o Claude Code manda ao PreToolUse: MODE troca o modo (padrão: default), e
# MODE=ausente tira o campo; o hook que nega sai com código 2, e o caso vira "deny"
verdict() {
  local out rc
  out=$(jq -cn --arg c "$1" --arg d "${VCWD:-$proj}" --arg m "${MODE:-default}" \
    '{hook_event_name:"PreToolUse",tool_name:"Bash",cwd:$d,tool_input:{command:$c}} + (if $m == "ausente" then {} else {permission_mode:$m} end)' |
    env ${NOPROJ:+-u CLAUDE_PROJECT_DIR} ${NOPROJ:-CLAUDE_PROJECT_DIR=$proj} ${PROOT:+CLAUDE_PLUGIN_ROOT=$PROOT} bash "$hook" 2> /dev/null); rc=$?
  if [ "$rc" = 2 ]; then echo deny; else jq -r '.hookSpecificOutput.permissionDecision // empty' <<< "$out" 2> /dev/null; fi
}
expect() { # expect <allow|deny|nada> <comando>
  local got; got=$(verdict "$2"); got=${got:-nada}
  [ "$got" = "$1" ] || { echo "FALHOU: esperado $1, obtido $got: $2 (cwd ${VCWD:-projeto})"; fails=$((fails + 1)); }
}

# formas aprovadas: script com argumentos livres, pelo interpretador dele (ou direto, onde a origem já liberava)
for c in "bash $plug/scripts/classify-diff.sh" "bash $plug/scripts/classify-diff.sh --paths src/a.cs docs/b.md" \
  "$plug/scripts/classify-diff.sh abc123" "bash $plug/scripts/checkpoint.sh permissoes 1 \"esperando aprovação\"" \
  "bash $plug/scripts/checkpoint.sh permissoes 2 'motivo com \$(id) literal'" "bash $plug/scripts/sessions.sh claim src/a.cs" \
  "$plug/scripts/sessions.sh touch" "node $plug/scripts/review-dispatch.mjs --base main --json" \
  "node $plug/scripts/interrogate.mjs /tmp/claude-x/pacote.txt /tmp/claude-x/interrogate.txt" \
  "node $plug/scripts/slop-check.mjs /tmp/claude-x/commit.txt" "bash $plug/scripts/efeito.sh /tmp/claude-x/fabrica-12 30" \
  "bash $plug/scripts/classify-diff.sh --base=origin/main" "bash $plug/scripts/classify-diff.sh  --paths   src/a.cs"; do
  expect allow "$c"
done
# formas exatas: os testes sem argumento, o setup da nuvem só em --check e --plan, a conferência de sintaxe
for c in "bash $plug/tests/test-path-guard.sh" "bash $plug/cloud/setup.sh --check" "bash $plug/cloud/setup.sh --plan" \
  "bash -n $plug/hooks/push-guard.sh" "bash -n $plug/scripts/checkpoint.sh" "bash -n $plug/cloud/setup.sh"; do
  expect allow "$c"
done

# fora da lista: o que pede aprovação de propósito e o que a origem nunca liberou
for c in "bash $plug/scripts/enviar-nuvem.sh plano" "bash $plug/scripts/nova-atividade.sh x" "node $plug/scripts/recall.mjs termo" \
  "node $plug/scripts/otlp-sink.mjs" "bash $plug/scripts/inexistente.sh" "bash $plug/scripts/interrogate.mjs a b"; do
  expect nada "$c"
done
# backlog.mjs ajuste é do Revisor externo, fora da sessão: nunca aprovado; no modo default cai no pedido, fora dele é
# negado, também com o CLAUDECODE mexido para driblar a recusa do script; os outros subcomandos continuam aprovados
expect allow "node $plug/scripts/backlog.mjs merge 12"
expect allow "node $plug/scripts/backlog.mjs review 12 --confirmados 0 --risco simples"
for c in "node $plug/scripts/backlog.mjs ajuste 12 --achados 0 --risco simples" "node $plug/scripts/backlog.mjs 'ajuste' 12" \
  "env -u CLAUDECODE node $plug/scripts/backlog.mjs merge 12" "CLAUDECODE= node $plug/scripts/backlog.mjs state"; do
  expect nada "$c"
  MODE=auto expect deny "$c"
  MODE=bypassPermissions expect deny "$c"
  MODE=ausente expect deny "$c"
done
# leitura que só cita as palavras não é o subcomando: passa sem veredito, como qualquer comando fora da forma
for c in "grep -n ajuste $plug/scripts/backlog.mjs" "grep CLAUDECODE $plug/scripts/backlog.mjs" "cat $plug/scripts/backlog.mjs; echo ajuste"; do
  MODE=auto expect nada "$c"
done
# checkpoint.sh --aprovado publica caminho protegido: nunca aprovado, com ou sem aspas (o bash as tira antes de o script
# ler o argumento), e em qualquer forma que cite o script; no modo default cai no pedido ao desenvolvedor; em outro modo,
# ou sem o campo, é negado (no automático o pedido vai ao classificador, em bypassPermissions não há pedido)
ap=("bash $plug/scripts/checkpoint.sh --aprovado permissoes 1 motivo" "bash $plug/scripts/checkpoint.sh '--aprovado' x 1 m"
  "bash $plug/scripts/checkpoint.sh \"--aprovado\" x 1 m" "bash $plug/scripts/checkpoint.sh --apro''vado x 1 m"
  "bash $plug/scripts/checkpoint.sh permissoes 1 x --aprovado" "bash plugin/scripts/checkpoint.sh '--aprovado' x 1 m"
  "cd /tmp && bash $plug/scripts/checkpoint.sh \"--aprovado\" x 1 m" "bash $plug/scripts/checkpoint.sh \$'--aprovado' x 1 m"
  "bash $plug/scripts/checkpoint.sh -\`\`-aprovado x 1 m"
  "bash $plug/scripts/checkpoint.sh \$'\\055-aprovado' x 1 m" "bash $plug/scripts/checkpoint.sh \$\"--aprovado\" x 1 m"
  "bash $plug/scripts/checkpoint.sh \$F x 1 m" "bash $plug/scripts/checkpoint.sh \"\$F\" x 1 m"
  "bash $plug/scripts/checkpoint.sh \$(printf x) x 1 m" "bash $plug/scripts/checkpoint.sh \\-\\-aprovado x 1 m"
  "bash $plug/scripts/checkpoint.sh \"x'\" \$\"--aprovado\" \"'\" 1 m")
for c in "${ap[@]}"; do
  MODE=default expect nada "$c"
  for m in auto bypassPermissions acceptEdits dontAsk plan ausente; do MODE=$m expect deny "$c"; done
done
# expansão do bash fora de aspas simples, mesmo sem a flag no texto: o hook não sabe no que vira, e nega fora do default
MODE=auto expect deny "bash $plug/scripts/checkpoint.sh permissoes 1 \"custa \$5\""
# a palavra em outro argumento, ou em outro script, não é a flag; $ entre aspas simples é literal
MODE=auto expect allow "bash $plug/scripts/checkpoint.sh permissoes 1 'esperando --aprovado-ou-não'"
MODE=auto expect allow "bash $plug/scripts/checkpoint.sh permissoes 2 'motivo com \$(id) literal'"
MODE=auto expect allow "bash $plug/scripts/checkpoint.sh permissoes 1 \"aprovado\""
MODE=auto expect allow "bash $plug/scripts/classify-diff.sh --paths src/a.cs"
# interpretador trocado, ou execução direta onde a origem não liberava
for c in "node $plug/scripts/classify-diff.sh" "bash $plug/scripts/review-dispatch.mjs" "sh $plug/scripts/classify-diff.sh" \
  "$plug/scripts/checkpoint.sh a 1 b" "$plug/scripts/review-dispatch.mjs" "bash -x $plug/scripts/classify-diff.sh" \
  "env bash $plug/scripts/classify-diff.sh" "X=1 bash $plug/scripts/classify-diff.sh" " bash $plug/scripts/classify-diff.sh"; do
  expect nada "$c"
done
# argumento fora do alfabeto fechado: operador, redirecionamento, expansão, aspas abertas ou escapadas, quebra de linha
for a in '; rm -rf x' '&& cp a b' '| tail -2' '> out.txt' '2>&1' '$(id)' '`id`' '"$HOME"' '"a\"b"' '"a`id`"' "'aberta" \
  '"aberta' '*' 'src/*.cs' '~/x' '{a,b}' '#comentario' '!x' '"a!b"' 'a\b' $'a\nb' $'a\tb' 'a&' '(x)' 'x;' '<in'; do
  expect nada "bash $plug/scripts/classify-diff.sh $a"
done
expect nada "bash $plug/scripts/checkpoint.sh a 1 b"$'\n'"cp x y"
# caminho que não é a pasta deste plugin: subida, outro lugar com o mesmo formato, prefixo parecido, relativo
for c in "bash $plug/scripts/../hooks/x.sh" "bash $plug/scripts/x/../classify-diff.sh" "bash $plug/scripts/./classify-diff.sh" \
  "bash $work/fora/.claude/plugins/cache/wstack/wstack/0.0.0/scripts/classify-diff.sh" "bash ${plug}x/scripts/classify-diff.sh" \
  "bash $plug/x/scripts/classify-diff.sh" "bash .claude/scripts/classify-diff.sh" "bash scripts/classify-diff.sh" \
  "bash $plug//scripts/classify-diff.sh" "bash $plug/hooks/push-guard.sh"; do
  expect nada "$c"
done
# formas exatas não aceitam argumento nem outra opção
for c in "bash $plug/tests/test-path-guard.sh /tmp/x" "bash $plug/cloud/setup.sh" "bash $plug/cloud/setup.sh --install" \
  "bash $plug/cloud/setup.sh --check x" "bash -n $plug/hooks/../../x" "bash -n $plug/hooks/push-guard.sh x" "bash $plug/tests/inexistente.sh"; do
  expect nada "$c"
done
# a pasta do comando fora da raiz do projeto (o script trataria outro repositório), ou sem projeto de referência
VCWD=$proj/src expect nada "bash $plug/scripts/classify-diff.sh"
VCWD=$work/fora expect nada "bash $plug/scripts/classify-diff.sh"
NOPROJ=1 expect nada "bash $plug/scripts/classify-diff.sh"
nested=$proj/aninhado; git init -q "$nested"
VCWD=$nested expect nada "bash $plug/scripts/classify-diff.sh"
# a pasta do plugin como o Claude Code a informa (CLAUDE_PLUGIN_ROOT, aqui um link simbólico para a real): o caminho que
# ele escreve no texto das skills também vale; uma CLAUDE_PLUGIN_ROOT que não é esta pasta de plugin não vale
ln -s "$work/home" "$work/homelink"
plugl=$work/homelink/.claude/plugins/cache/wstack/wstack/0.0.0
PROOT=$plugl expect allow "bash $plugl/scripts/classify-diff.sh --paths src/a.cs"
PROOT=$plugl expect allow "bash $plugl/tests/test-path-guard.sh"
expect nada "bash $plugl/scripts/classify-diff.sh"
outro=$work/outro-plugin; mkdir -p "$outro/scripts" && cp "$plug/scripts/classify-diff.sh" "$outro/scripts/"
PROOT=$outro expect nada "bash $outro/scripts/classify-diff.sh"

# o plugin rodando de dentro do próprio projeto (o repositório do wstack, plugin carregado do clone): aprova só com a pasta
# do plugin igual à de origin/main; qualquer diferença (script, módulo que ele importa, arquivo novo, commit local não
# publicado, arquivo escondido do git) ou a falta de origin/main faz o hook não dizer nada
g() { git -C "$self" -c user.email=t@t -c user.name=t "$@"; }
origin=$work/origin.git; git init -q --bare "$origin"
self=$work/wstack; git init -q -b main "$self" && mkdir -p "$self/plugin"
cp -r "$plug/scripts" "$plug/tests" "$plug/cloud" "$self/plugin/" && cp -r "$src" "$self/plugin/hooks"
g add -A && g commit -q -m base && g remote add origin "$origin" && g push -q origin main 2> /dev/null
sp=$self/plugin
save=$proj; saveh=$hook; proj=$self; hook=$sp/hooks/script-allow.sh
expect allow "bash $sp/scripts/classify-diff.sh --paths src/a.cs"
expect allow "bash $sp/tests/test-path-guard.sh"
printf 'echo x\n' >> "$sp/scripts/classify-diff.sh"
expect nada "bash $sp/scripts/classify-diff.sh"
g checkout -q -- plugin
printf '// x\n' >> "$sp/hooks/closed-forms.mjs"
expect nada "bash $sp/scripts/classify-diff.sh"
g checkout -q -- plugin
printf 'x\n' > "$sp/scripts/novo.sh"
expect nada "bash $sp/scripts/classify-diff.sh"
rm -f "$sp/scripts/novo.sh"
printf 'echo x\n' >> "$sp/scripts/sessions.sh" && g commit -q -am local
expect nada "bash $sp/scripts/classify-diff.sh"
g reset -q --hard origin/main
printf 'echo x\n' >> "$sp/scripts/classify-diff.sh" && g update-index --assume-unchanged plugin/scripts/classify-diff.sh
expect nada "bash $sp/scripts/classify-diff.sh"
g update-index --no-assume-unchanged plugin/scripts/classify-diff.sh && g checkout -q -- plugin
expect allow "bash $sp/scripts/classify-diff.sh"
g update-ref -d refs/remotes/origin/main
expect nada "bash $sp/scripts/classify-diff.sh"
proj=$save; hook=$saveh

# payload ilegível ou sem comando: nada
got=$(printf 'x' | CLAUDE_PROJECT_DIR=$proj bash "$hook" 2> /dev/null)
[ -z "$got" ] || { echo "FALHOU: payload ilegível aprovou: $got"; fails=$((fails + 1)); }
got=$(printf '{"tool_name":"Bash","cwd":"%s","tool_input":{}}' "$proj" | CLAUDE_PROJECT_DIR=$proj bash "$hook" 2> /dev/null)
[ -z "$got" ] || { echo "FALHOU: payload sem comando aprovou: $got"; fails=$((fails + 1)); }
# sem node, o hook não diz nada
nonode=$work/semnode; mkdir -p "$nonode"; for b in bash cat dirname jq printf; do ln -sf "$(command -v $b)" "$nonode/$b"; done
got=$(jq -cn --arg c "bash $plug/scripts/classify-diff.sh" --arg d "$proj" '{tool_name:"Bash",cwd:$d,tool_input:{command:$c}}' |
  PATH=$nonode CLAUDE_PROJECT_DIR=$proj "$nonode/bash" "$hook" 2> /dev/null)
[ -z "$got" ] || { echo "FALHOU: sem node o hook aprovou: $got"; fails=$((fails + 1)); }
# sem node, todo comando que cita o checkpoint.sh é negado: não dá para conferir a flag nem o modo (e o script recusa)
for c in "bash $plug/scripts/checkpoint.sh '--aprovado' x 1 m" "bash $plug/scripts/checkpoint.sh \$'\\055-aprovado' x 1 m" \
  "bash $plug/scripts/checkpoint.sh x 1 m"; do
  jq -cn --arg c "$c" --arg d "$proj" '{tool_name:"Bash",cwd:$d,permission_mode:"default",tool_input:{command:$c}}' |
    PATH=$nonode CLAUDE_PROJECT_DIR=$proj "$nonode/bash" "$hook" > /dev/null 2>&1
  [ $? = 2 ] || { echo "FALHOU: sem node, não negou: $c"; fails=$((fails + 1)); }
done

if [ "$fails" -eq 0 ]; then echo "test-script-allow: todos os casos passaram"; exit 0; fi
echo "test-script-allow: $fails falha(s)"
exit 1
