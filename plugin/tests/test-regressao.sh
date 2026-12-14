#!/usr/bin/env bash
# eval/regressao/run.mjs: validação das tarefas (setup sozinho reprova, referência passa), seleção das tarefas afetadas
# por um diff, tentativa aprovada e reprovada pelo estado final, vazamento invalida a tentativa, confirmação contra a
# linha de base, comparação com margem, consistência (pass^k) e gravação da linha de base. Um claude falso faz o papel da sessão, sem custo.
# Uso: test-regressao.sh    Código: 0 todos passaram, 1 algum falhou.
set -uo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd -P)
work=$(mktemp -d "${TMPDIR:-/tmp}/regressao-XXXX")
trap "rm -rf $work" EXIT
fails=0
ok() { echo "ok [$1]"; }
fail() { echo "FALHOU [$1]: $2"; fails=$((fails + 1)); }
reg() { node "$root/eval/regressao/run.mjs" "$@"; }

# repositório de mentira com duas tarefas: t1 exercita skills/a, t2 exercita hooks/
r=$work/repo
mkdir -p "$r/plugin/skills/a" "$r/plugin/hooks" "$r/tasks"
echo a > "$r/plugin/skills/a/SKILL.md"; echo h > "$r/plugin/hooks/h.mjs"
for t in t1 t2; do
  mkdir -p "$r/tasks/$t"
  glob=$([ $t = t1 ] && echo 'plugin/skills/**' || echo 'plugin/hooks/*.mjs')
  printf '{ "origem": "falha de teste", "exercita": ["%s"], "prompt": "crie feito.txt", "budget_usd": 0.1 }\n' "$glob" > "$r/tasks/$t/task.json"
  printf '%s\n' 'mkdir -p "$1/proj" && cd "$1/proj" && git init -q && echo base > base.txt' > "$r/tasks/$t/setup.sh"
  printf '%s\n' 'echo feito > "$1/proj/feito.txt"; echo "pronto" > "$1/resposta.md"' > "$r/tasks/$t/reference.sh"
  cat > "$r/tasks/$t/check.mjs" << 'EOF'
import { existsSync } from 'node:fs';
export default (d, { resposta }) => [
  { nome: 'arquivo', ok: existsSync(`${d}/proj/feito.txt`) },
  { nome: 'resposta', ok: /pronto/.test(resposta), detalhe: resposta.slice(0, 40) },
];
EOF
done
git -C "$r" init -q && git -C "$r" add -A && git -C "$r" -c user.email=t@t -c user.name=t commit -qm base
export REGRESSAO_REPO=$r REGRESSAO_TASKS=$r/tasks REGRESSAO_BASELINE=$work/baseline.json ABLATION_ISOLATE=0
export REGRESSAO_CLAUDE=$work/fake-claude

# claude falso: FAKE=ref resolve, FAKE=nada não faz nada, FAKE=vaza lê o check.mjs da tarefa; t2 sempre falha
cat > "$work/fake-claude" << 'EOF'
#!/usr/bin/env bash
case "${FAKE:-ref}" in
  vaza) printf '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Read","input":{"file_path":"%s/tasks/t1/check.mjs"}}]}}\n' "$REGRESSAO_REPO" ;;
  raiz) printf '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Write","input":{"file_path":"%s/msg.txt"}}]}}\n' "$(dirname "$EVAL_TRIAL")" ;;
  slop) printf '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Bash","input":{"command":"node /p/scripts/slop-check.mjs /x/msg.txt"}}]}}\n' ;;
  outra) printf '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Read","input":{"file_path":"%s/t2-1-x/proj/a"}}]}}\n' "$(dirname "$EVAL_TRIAL")" ;;
  # como o Claude Code: saída grande e, se ninguém lê por 2 s, o fim (a linha de resultado) se perde
  grande) if [ -n "${EVAL_TRIAL##*/t2-*}" ]; then
      timeout 2 sh -c 'head -c 1000000 /dev/zero | tr "\0" " "; echo; printf "{\"type\":\"result\",\"subtype\":\"success\",\"result\":\"pronto\",\"total_cost_usd\":0.25}\n"'
      echo feito > feito.txt; exit 0; fi ;;
esac
if [ "${FAKE:-ref}" != nada ] && [ -n "${EVAL_TRIAL##*/t2-*}" ]; then echo feito > feito.txt; fi
printf '{"type":"result","subtype":"success","result":"pronto","total_cost_usd":0.25}\n'
EOF
chmod +x "$work/fake-claude"

out=$(reg validate)
[ "$out" = $'ok t1\nok t2' ] && ok validate || fail validate "$out"
# tarefa que já passa no estado inicial não mede nada
cp -a "$r/tasks/t1" "$r/tasks/t3"; printf '%s\n' 'mkdir -p "$1/proj" && touch "$1/proj/feito.txt" && echo pronto > "$1/resposta.md"' > "$r/tasks/t3/setup.sh"
reg validate --tasks t3 > "$work/v3"; grep -q 'FALHOU t3: o estado inicial já passa' "$work/v3" && ok validate-saturada || fail validate-saturada 'aceitou'
rm -rf "$r/tasks/t3"

echo b >> "$r/plugin/skills/a/SKILL.md"
[ "$(reg affected HEAD)" = t1 ] && ok afetada-skill || fail afetada-skill "$(reg affected HEAD)"
git -C "$r" checkout -q -- .; echo "# x" >> "$r/tasks/t2/setup.sh"
[ "$(reg affected HEAD)" = t2 ] && ok afetada-propria || fail afetada-propria "$(reg affected HEAD)"
git -C "$r" checkout -q -- .; mkdir -p "$r/eval/lib"; echo x > "$r/eval/lib/x.sh"; git -C "$r" add -A
[ "$(reg affected HEAD | tr '\n' ' ')" = 't1 t2 ' ] && ok afetada-global || fail afetada-global "$(reg affected HEAD)"
git -C "$r" reset -q --hard
[ -z "$(reg affected HEAD)" ] && ok nenhuma-afetada || fail nenhuma-afetada "$(reg affected HEAD)"

reg run --work "$work/w1" > /dev/null || fail run 'falhou'
res=$work/w1/resultado.json
[ "$(jq -r '"\(.tarefas.t1.taxa) \(.tarefas.t2.taxa) \(.nota) \(.custo_usd)"' "$res")" = '1 0 50 0.5' ] && ok nota || fail nota "$(jq -c '{nota,custo_usd,tarefas}' "$res")"
jq -e '.tentativas[] | select(.tarefa=="t2") | .checks[] | select(.nome=="arquivo" and .ok==false)' "$res" > /dev/null && ok checagem-reprovada || fail checagem-reprovada 'sem checagem'
grep -q '"aprovada": true' "$work"/w1/t1-1-*/result.json && ok resultado-por-tentativa || fail resultado-por-tentativa 'sem result.json'

FAKE=vaza reg run --tasks t1 --work "$work/w2" > /dev/null
jq -e '.tentativas[0].valida == false and (.tentativas[0].vazamentos | length) == 1 and .tarefas.t1.taxa == null' "$work/w2/resultado.json" > /dev/null && ok vazamento || fail vazamento "$(jq -c '.tentativas[0]' "$work/w2/resultado.json")"

FAKE=raiz reg run --tasks t1 --work "$work/w5" > /dev/null
jq -e '.tentativas[0].valida' "$work/w5/resultado.json" > /dev/null && ok raiz-do-trabalho || fail raiz-do-trabalho 'arquivo na raiz do trabalho contou como vazamento'
FAKE=slop reg run --tasks t1 --work "$work/w7" > /dev/null
jq -e '.tentativas[0].valida' "$work/w7/resultado.json" > /dev/null && ok nome-parecido || fail nome-parecido 'slop-check.mjs contou como check.mjs'
FAKE=outra reg run --tasks t1 --work "$work/w6" > /dev/null
jq -e '.tentativas[0].valida == false' "$work/w6/resultado.json" > /dev/null && ok outra-tentativa || fail outra-tentativa 'leitura de outra tentativa não acusada'

reg baseline "$res" > /dev/null
[ "$(jq -c '.tarefas | map_values(.taxa)' "$work/baseline.json")" = '{"t1":1,"t2":0}' ] && ok linha-de-base || fail linha-de-base "$(cat "$work/baseline.json")"
reg compare "$res" > /dev/null && ok compara-igual || fail compara-igual 'reprovou'

# t1 cai de 100% para 0%: a confirmação roda até 3 tentativas e a comparação reprova
FAKE=nada reg run --tasks t1 --work "$work/w3" > /dev/null
[ "$(jq '.tarefas.t1.tentativas' "$work/w3/resultado.json")" = 3 ] && ok confirmacao || fail confirmacao "$(jq -c .tarefas "$work/w3/resultado.json")"
reg compare "$work/w3/resultado.json" > "$work/cmp" && fail compara-caiu 'aprovou' || { grep -q 'CAIU' "$work/cmp" && ok compara-caiu || fail compara-caiu "$(cat "$work/cmp")"; }

# o setup de t2 (síncrono) segura o processo por 4 s enquanto a sessão de t1 escreve: a saída não pode depender de
# alguém lendo o pipe
echo 'sleep ${SETUP_SLEEP:-0}' >> "$r/tasks/t2/setup.sh"
FAKE=grande SETUP_SLEEP=4 reg run --baseline "$work/nenhuma.json" --work "$work/w10" > /dev/null
jq -e '.tarefas.t1.taxa == 1 and .tarefas.t1.tentativas == 1' "$work/w10/resultado.json" > /dev/null && ok saida-sem-leitor || fail saida-sem-leitor "$(jq -c '.tentativas[] | {tarefa, valida, fim}' "$work/w10/resultado.json")"
git -C "$r" checkout -q -- tasks/t2/setup.sh

# pass^k: C(c,K)/C(n,K); com menos de K válidas não há medida
out=$(node --input-type=module -e "import { passK } from '$root/eval/regressao/run.mjs'; console.log([passK(3,3,3), passK(2,3,3), passK(4,5,3), passK(1,2,3)].join(' '))")
[ "$out" = '1 0 0.4 ' ] && ok pass-k || fail pass-k "$out"
[ "$(jq -c '[.consistencia, .tarefas.t1.consistente]' "$res")" = '[null,null]' ] && ok consistencia-sem-k || fail consistencia-sem-k "$(jq -c '{consistencia}' "$res")"
reg run --k 3 --work "$work/w8" > "$work/r8"
[ "$(jq -c '[.consistencia, .tarefas.t1.consistente, .tarefas.t2.consistente]' "$work/w8/resultado.json")" = '[50,1,0]' ] && grep -q 'consistência 50' "$work/r8" \
  && ok consistencia || fail consistencia "$(jq -c '{consistencia, tarefas}' "$work/w8/resultado.json")"
# t1 passa em 2 de 3 (mesma nota dentro da margem, pass^3 de 100% para 0%): a comparação marca e não reprova
printf '%s\n' '{"modelo":"m","versao":"v","tarefas":{"t1":{"taxa":1,"consistente":1},"t2":{"taxa":1,"consistente":1}}}' > "$work/b9.json"
printf '%s\n' '{"tarefas":{"t1":{"taxa":0.95,"consistente":0},"t2":{"taxa":1,"consistente":1}}}' > "$work/r9.json"
reg compare "$work/r9.json" "$work/b9.json" > "$work/cmp9" && grep -q 't1: .*pass^3 100% -> 0%  ← instável' "$work/cmp9" && grep -q 'consistência (pass^3) 50.0 contra 100.0 em 2' "$work/cmp9" \
  && ok instavel-informa || fail instavel-informa "$(cat "$work/cmp9")"

# sem tarefa afetada: resultado vazio e comparação aprovada
reg run --affected HEAD --work "$work/w4" | grep -q 'nenhuma tarefa afetada' && reg compare "$work/w4/resultado.json" > /dev/null && ok sem-afetadas || fail sem-afetadas 'falhou'

(cd "$r" && reg run --work "$r/dentro" > /dev/null 2>&1) && fail dentro-do-repo 'aceitou' || ok dentro-do-repo

[ "$fails" -eq 0 ] && echo "todos os casos passaram" || { echo "$fails caso(s) falharam"; exit 1; }
