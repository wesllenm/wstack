#!/usr/bin/env bash
# Agente parado julgado pelo efeito, não pelo texto: o efeito.sh num worktree local (último commit ou arquivo de
# trabalho alterado, sem o ignorado) e o efeito de cada item em andamento no backlog.mjs (último commit da branch,
# checkpoint wip/<id>-<n> ou CI no head, o mais recente, contra parado_horas). Sem rede: remoto bare local e o gh
# falso do test-backlog.sh, que responde de arquivos.
# Uso: test-efeito.sh    Código: 0 todos passaram, 1 algum falhou.
set -uo pipefail

plugin=$(cd "$(dirname "$0")/.." && pwd -P)
work=$(mktemp -d "${TMPDIR:-/tmp}/efeito-XXXX")
trap 'rm -rf "$work"' EXIT
fails=0
ok() { echo "ok [$1]"; }
fail() { echo "FALHOU [$1]: $2"; fails=$((fails + 1)); }
ef() { bash "$plugin/scripts/efeito.sh" "$@"; }
iso() { date -u -d "$1" +%Y-%m-%dT%H:%M:%SZ; }
unset CLAUDE_CODE_REMOTE CLAUDE_PROJECT_DIR

# --- efeito.sh ---
w=$work/wt
git init -q -b main "$w" && git -C "$w" config user.email t@t && git -C "$w" config user.name t
printf 'saida/\n' > "$w/.gitignore" && printf 'a\n' > "$w/a.txt"
git -C "$w" add -A && GIT_COMMITTER_DATE="$(iso '-3 hours')" git -C "$w" commit -qm base
touch -d '-3 hours' "$w/a.txt" "$w/.gitignore"

out=$(ef "$w"); rc=$?
[ $rc = 0 ] && grep -q 'fonte=commit' <<< "$out" && grep -qE 'idade_min=1(79|80|81) ' <<< "$out" && ok commit-antigo || fail commit-antigo "rc=$rc $out"
ef "$w" 60 > /dev/null; [ $? = 4 ] && ok parado-pelo-prazo || fail parado-pelo-prazo "não saiu 4"
ef "$w" 240 > /dev/null; [ $? = 0 ] && ok dentro-do-prazo || fail dentro-do-prazo "não saiu 0"

mkdir -p "$w/saida" && printf 'x\n' > "$w/saida/log.txt"
ef "$w" 60 > /dev/null; [ $? = 4 ] && ok ignorado-nao-conta || fail ignorado-nao-conta "arquivo ignorado contou como efeito"

printf 'b\n' >> "$w/a.txt"
out=$(ef "$w" 60); rc=$?
[ $rc = 0 ] && grep -q 'fonte=arquivo' <<< "$out" && grep -q 'idade_min=0 ' <<< "$out" && ok alterado-conta || fail alterado-conta "rc=$rc $out"
git -C "$w" checkout -q -- a.txt && touch -d '-3 hours' "$w/a.txt"
mkdir -p "$w/src" && printf 'n\n' > "$w/src/novo.txt"
out=$(ef "$w/src" 60); rc=$?
[ $rc = 0 ] && grep -q 'fonte=arquivo' <<< "$out" && ok novo-conta-de-subpasta || fail novo-conta-de-subpasta "rc=$rc $out"
rm -rf "$w/src"
printf 'i\n' > "$w/indice.txt" && git -C "$w" add indice.txt
out=$(ef "$w" 60); rc=$?
[ $rc = 0 ] && grep -q 'fonte=arquivo' <<< "$out" && ok no-indice-conta || fail no-indice-conta "rc=$rc $out"
git -C "$w" rm -q --cached indice.txt && rm -f "$w/indice.txt"
ln -s /etc/hostname "$w/link" 2> /dev/null && touch -h "$w/link" 2> /dev/null
ef "$w" 60 > /dev/null; [ $? = 4 ] && ok link-nao-conta || fail link-nao-conta "link simbólico contou como efeito"
rm -f "$w/link"
GIT_COMMITTER_DATE="$(iso '-1 minute')" git -C "$w" commit -q --allow-empty -m unidade
out=$(ef "$w" 60); rc=$?
[ $rc = 0 ] && grep -q 'fonte=commit' <<< "$out" && ok commit-novo || fail commit-novo "rc=$rc $out"

v=$work/vazio; git init -q "$v"
out=$(ef "$v" 10); rc=$?
[ $rc = 4 ] && grep -q 'fonte=nenhum' <<< "$out" && ok sem-efeito-e-parado || fail sem-efeito-e-parado "rc=$rc $out"
ef "$v" > /dev/null; [ $? = 0 ] && ok sem-prazo-sai-0 || fail sem-prazo-sai-0 "saiu diferente de 0"
mkdir -p "$work/naogit"; ef "$work/naogit" > /dev/null 2>&1; [ $? = 3 ] && ok fora-do-git || fail fora-do-git "não saiu 3"
ef > /dev/null 2>&1; [ $? = 2 ] && ok uso-sem-pasta || fail uso-sem-pasta "não saiu 2"
ef "$w" 1h > /dev/null 2>&1; [ $? = 2 ] && ok uso-prazo-invalido || fail uso-prazo-invalido "não saiu 2"
ef "$work/nao-existe" > /dev/null 2>&1; [ $? = 2 ] && ok uso-pasta-inexistente || fail uso-pasta-inexistente "não saiu 2"

# --- backlog.mjs: efeito no remoto ---
mkdir -p "$work/bin" "$work/gh"
cat > "$work/bin/gh" << 'EOF'
#!/usr/bin/env bash
[ "${FAKE_GH_FAIL:-}" = 1 ] && { echo "HTTP 403" >&2; exit 1; }
[ "$1 $2 $3" = "api -X GET" ] || { echo "gh falso: chamada inesperada: $*" >&2; exit 9; }
f="$FAKE_GH_DIR/$(printf '%s' "$4" | tr '/' '_').json"
if [ -f "$f" ]; then cat "$f"; else echo '[]'; fi
EOF
chmod +x "$work/bin/gh"
export PATH="$work/bin:$PATH" FAKE_GH_DIR="$work/gh"
g=$work/gh/repos_acme_app
remote=$work/remote.git
git init -q --bare -b main "$remote"
p=$work/proj
git init -q -b main "$p" && git -C "$p" config user.email t@t && git -C "$p" config user.name t
git -C "$p" remote add origin https://github.com/acme/app.git
git -C "$p" config url."$remote".insteadOf https://github.com/acme/app.git
mkdir -p "$p/.claude" && printf 'x\n' > "$p/x.txt" && git -C "$p" add -A && git -C "$p" commit -qm base && git -C "$p" push -q origin main 2> /dev/null
# um commit por branch, para cada uma ter o próprio sha
mk() { git -C "$p" commit -q --allow-empty -m "$1" && git -C "$p" rev-parse HEAD; }
plano() { mkdir -p "$p/docs/planos" && printf '# %s\n\nAprovado: hoje\n%s' "$1" "${3:-}" > "$p/docs/planos/$1.md" && git -C "$p" add -A && git -C "$p" commit -qm "$2" && git -C "$p" rev-parse HEAD; }
p1=$(plano 1 'docs(plano): 1 aprovado para a fábrica'); s1=$(mk um); git -C "$p" push -q origin "HEAD:refs/heads/fabrica/1/a" 2> /dev/null
s2=$(mk dois); git -C "$p" push -q origin "HEAD:refs/heads/fabrica/2/b" 2> /dev/null
s3=$(mk tres); git -C "$p" push -q origin "HEAD:refs/heads/fabrica/3/c" 2> /dev/null
w3=$(mk ck3); git -C "$p" push -q origin "HEAD:refs/heads/wip/3-1" 2> /dev/null
w3b=$(mk ck3b); git -C "$p" push -q origin "HEAD:refs/heads/wip/3-2" 2> /dev/null
w33=$(mk ck33); git -C "$p" push -q origin "HEAD:refs/heads/wip/33-9" 2> /dev/null
s4=$(mk quatro); git -C "$p" push -q origin "HEAD:refs/heads/fabrica/4/d" 2> /dev/null
s5=$(mk cinco); git -C "$p" push -q origin "HEAD:refs/heads/fabrica/5/e" 2> /dev/null
s6=$(mk seis); git -C "$p" push -q origin "HEAD:refs/heads/fabrica/6/f" 2> /dev/null
plano 7 'docs(plano): 7 aprovado para a fábrica' > /dev/null; s7=$(plano 7 'muda o plano' 'Escopo: tudo'); git -C "$p" push -q origin "HEAD:refs/heads/fabrica/7/g" 2> /dev/null
sx=$(mk xponto); git -C "$p" push -q origin "HEAD:refs/heads/fabrica/x./s" 2> /dev/null
s8=$(plano 8 'plano sem o assunto do start'); git -C "$p" push -q origin "HEAD:refs/heads/fabrica/8/h" 2> /dev/null
git -C "$p" checkout -q -b pbi-task main && plano 9 'docs(plano): 9 aprovado para a fábrica' 'PBI: 70 (o PR desta task vai para pbi/70/x, não para main)' > /dev/null && s9=$(mk nove) && git -C "$p" push -q origin "HEAD:refs/heads/fabrica/9/i" 2> /dev/null
cd_at() { printf '{"commit":{"committer":{"date":"%s"}}}\n' "$(iso "$2")" > "${g}_commits_$1.json"; }
# 1: sem PR, commit há 3h -> parado; 2: draft, commit há 3h mas CI terminou há 10 min -> ativo
# 3: sem PR, commit há 5h, checkpoint wip/3-2 há 20 min (o wip/3-1, mais velho, e o wip/33-9, de outra atividade, não valem)
# 4: aberto com CI rodando, commit há 6h -> ativo; 5: sem nenhum sinal legível -> não parado; 6: aguardando merge, fora
cd_at "$sx" '-3 hours'; cd_at "$s1" '-3 hours'; cd_at "$s2" '-3 hours'; cd_at "$s3" '-5 hours'; cd_at "$w3" '-6 hours'; cd_at "$w3b" '-20 minutes'
cd_at "$w33" '-1 minute'; cd_at "$s4" '-6 hours'; cd_at "$s6" '-9 hours'; cd_at "$s7" '-4 hours'; cd_at "$s8" '-4 hours'; cd_at "$s9" '-4 hours'
cat > "${g}_pulls.json" << EOF
[{"number":22,"state":"open","draft":true,"merged_at":null,"html_url":"u22","title":"t2","head":{"ref":"fabrica/2/b","sha":"$s2"}},
 {"number":24,"state":"open","draft":false,"merged_at":null,"html_url":"u24","title":"t4","head":{"ref":"fabrica/4/d","sha":"$s4"}},
 {"number":26,"state":"open","draft":false,"merged_at":null,"html_url":"u26","title":"t6","head":{"ref":"fabrica/6/f","sha":"$s6"}}]
EOF
printf '{"check_runs":[{"status":"completed","conclusion":"success","completed_at":"%s"}]}\n' "$(iso '-10 minutes')" > "${g}_commits_${s2}_check-runs.json"
printf '{"check_runs":[{"status":"in_progress","conclusion":null,"started_at":"%s"}]}\n' "$(iso '-7 hours')" > "${g}_commits_${s4}_check-runs.json"
printf '{"check_runs":[{"status":"completed","conclusion":"success","completed_at":"%s"}]}\n' "$(iso '-9 hours')" > "${g}_commits_${s6}_check-runs.json"
echo '{"threshold": 9}' > "$p/.claude/fabrica.json"
bl() { (cd "$p" && node "$plugin/scripts/backlog.mjs" "$@"); }

st=$(bl state); rc=$?
[ $rc = 0 ] || fail state "rc=$rc $st"
q() { jq -r --arg id "$1" ".activities[] | select(.id == \$id) | $2" <<< "$st"; }
[ "$(q 1 '[.parado, .efeito.fonte] | @tsv')" = $'true\tcommit' ] && ok sem-pr-parado || fail sem-pr-parado "$(q 1 .)"
[ "$(q 2 '[.parado, .efeito.fonte] | @tsv')" = $'false\tCI' ] && ok draft-ci-recente-ativo || fail draft-ci-recente-ativo "$(q 2 .)"
[ "$(q 3 '[.parado, .efeito.fonte] | @tsv')" = $'false\tcheckpoint wip/3-2' ] && ok checkpoint-recente-ativo || fail checkpoint-recente-ativo "$(q 3 .)"
[ "$(q 4 '[.parado, .efeito.fonte] | @tsv')" = $'false\tCI rodando' ] && ok ci-rodando-ativo || fail ci-rodando-ativo "$(q 4 .)"
[ "$(q 5 '[.parado, (.efeito == null)] | @tsv')" = $'false\ttrue' ] && ok sem-sinal-nao-parado || fail sem-sinal-nao-parado "$(q 5 .)"
[ "$(q 6 '[.status, (has("parado"))] | @tsv')" = $'aguardando seu merge\tfalse' ] && ok pronto-fora || fail pronto-fora "$(q 6 .)"

out=$(bl state --session)
grep -q '^- 1: andamento (branch fabrica/1/a, sem PR), parado há 3h (último efeito: commit em ' <<< "$out" && ok sessao-linha-parado || fail sessao-linha-parado "$out"
grep -q '^- 3: andamento (branch fabrica/3/c, sem PR)$' <<< "$out" && ok sessao-linha-ativo || fail sessao-linha-ativo "$out"
grep -q '^Fábrica: 5 atividade(s) sem efeito há mais de 2h' <<< "$out" && ok sessao-resumo || fail sessao-resumo "$out"
out=$(bl status)
grep -q '^| 1 | sem PR (fabrica/1/a) | — | implementação, parado há 3h' <<< "$out" && ok status-parado || fail status-parado "$out"

echo '{"threshold": 9, "parado_horas": 4}' > "$p/.claude/fabrica.json"
[ "$(bl state | jq -r '.activities[] | select(.id == "1") | .parado')" = false ] && ok parado-horas-config || fail parado-horas-config 'parado_horas 4 não valeu'
for v in 0 169 '"2"' 1.5; do
  echo "{\"parado_horas\": $v}" > "$p/.claude/fabrica.json"
  bl state > /dev/null 2>&1; [ $? = 2 ] && ok "parado-horas-invalido-$v" || fail "parado-horas-invalido-$v" 'aceitou'
done

# --- substituto: a sessão nova do item parado, só com merge auto ---
echo '{"threshold": 9}' > "$p/.claude/fabrica.json"
bl substituto 1 > /dev/null 2>&1; [ $? = 2 ] && ok substituto-manual-recusa || fail substituto-manual-recusa 'aceitou no modo manual'
echo '{"threshold": 9, "merge": "auto"}' > "$p/.claude/fabrica.json"
out=$(bl substituto 1); rc=$?
h1=$(git -C "$p" rev-parse "$p1:docs/planos/1.md"); c1=$(git -C "$p" rev-parse --short "$p1")
m=$(jq -r .mensagem <<< "$out" 2> /dev/null)
[ $rc = 0 ] && grep -qF "Execute o plano aprovado em docs/planos/1.md (branch fabrica/1/a, commit $c1, hash do plano $h1)" <<< "$m" \
  && grep -qF '/wstack:retomar 1 fabrica/1/a' <<< "$m" && grep -qF 'parou sem efeito há 3h (último: commit)' <<< "$m" \
  && grep -qF 'Nunca faça merge: a fila não tem concessão' <<< "$m" && ok substituto-mensagem || fail substituto-mensagem "rc=$rc $out"
# substituir é uma vez só: a marca no remoto aponta para a cabeça da branch e a segunda chamada recusa
r=$(git --git-dir="$remote" rev-parse -q --verify refs/fabrica/substituido/1); [ -n "$r" ] && [ "$r" = "$(git --git-dir="$remote" rev-parse fabrica/1/a)" ] && ok substituto-marca || fail substituto-marca "$(git --git-dir="$remote" for-each-ref refs/fabrica)"
e=$(bl substituto 1 2>&1); [ $? = 5 ] && grep -q 'já foi substituído uma vez' <<< "$e" && ok substituto-uma-vez || fail substituto-uma-vez "$e"
# o parado já substituído não acorda o pulso; os outros parados, sim
st2=$(bl state); [ "$(jq -r '.activities[] | select(.id == "1") | .substituido' <<< "$st2")" = true ] && [ "$(jq -r '.activities[] | select(.id == "7" or .id == "8") | .substituido' <<< "$st2" | sort -u)" = false ] && ok state-substituido || fail state-substituido "$(jq -c '[.activities[] | {id, parado, substituido}]' <<< "$st2")"
grep -q 'Já substituída(s) uma vez: 2;' <<< "$(bl state --session)" && grep -q 'já substituído uma vez' <<< "$(bl status)" && ok sessao-substituido || fail sessao-substituido "$(bl state --session)"
# marcas ilegíveis (o remoto responde às branches, não às marcas): substituido null, o pulso sai 3 e o texto avisa
mkdir -p "$work/gitfora"
printf '#!/usr/bin/env bash\ncase "$*" in *"ls-remote origin refs/fabrica/substituido/"*) echo "fatal: remoto fora" >&2; exit 128;; esac\nexec %s "$@"\n' "$(command -v git)" > "$work/gitfora/git"; chmod +x "$work/gitfora/git"
[ "$(PATH="$work/gitfora:$PATH" bl state | jq -r '.activities[] | select(.id == "1") | .substituido')" = null ] && ok state-substituido-ilegivel || fail state-substituido-ilegivel "$(PATH="$work/gitfora:$PATH" bl state 2>&1 | head -5)"
e=$(PATH="$work/gitfora:$PATH" bl pulso --check 2>&1); [ $? = 3 ] && grep -q 'não deu para ler as substituições' <<< "$e" && ok pulso-marcas-ilegiveis || fail pulso-marcas-ilegiveis "$e"
grep -q 'Marcas de substituição ilegíveis no remoto' <<< "$(PATH="$work/gitfora:$PATH" bl state --session)" && ok sessao-marcas-ilegiveis || fail sessao-marcas-ilegiveis "$(PATH="$work/gitfora:$PATH" bl state --session)"
o=$(bl pulso --check); rc=$?
jq -e '(.parados_substituidos | index("1") != null) and (.parados | index("1") == null)' <<< "$o" > /dev/null && ok pulso-substituido || fail pulso-substituido "rc=$rc $o"
# o id que não forma a ref da marca não tem substituta: vai para o desenvolvedor e não acorda o pulso
jq -e '.parados_substituidos | index("x.") != null' <<< "$o" > /dev/null && ok pulso-id-sem-ref || fail pulso-id-sem-ref "$o"
e=$(bl substituto x. 2>&1); [ $? = 5 ] && grep -q 'não forma a ref' <<< "$e" && ok substituto-id-sem-ref || fail substituto-id-sem-ref "$e"
# os casos seguintes partem do item 1 sem marca
unsub() { git --git-dir="$remote" update-ref -d refs/fabrica/substituido/1; }
# com a concessão da fila, a substituta faz o merge, como a sessão do start
echo '{"threshold": 9, "merge": "auto", "concessao": {"teto": "COMPLEXA", "vence": "2999-12-31"}}' > "$p/.claude/fabrica.json"
unsub; m=$(bl substituto 1 | jq -r .mensagem)
grep -qF 'faça o merge (backlog.mjs merge)' <<< "$m" && grep -qF 'Saída 8 do merge' <<< "$m" && ok substituto-mensagem-merge || fail substituto-mensagem-merge "$m"
# o pulso acorda pelo item parado
unsub; o=$(bl pulso --check); rc=$?
[ "$rc" = 0 ] && jq -e '.acao and (.parados | index("1") != null)' <<< "$o" > /dev/null && ok pulso-parado || fail pulso-parado "rc=$rc $o"
# despacho externo: a mensagem da substituta é a do start com o RESULTADO no fim
echo '{"threshold": 9, "merge": "auto", "despacho": "externo"}' > "$p/.claude/fabrica.json"
unsub; m=$(bl substituto 1 | jq -r .mensagem)
grep -qF 'RESULTADO item=1 ' <<< "$m" && grep -qF '/wstack:retomar 1 fabrica/1/a' <<< "$m" && grep -qF 'motivo=falta de informação: <pergunta com as opções>' <<< "$m" && grep -qF 'Chame o desenvolvedor só por falta de informação' <<< "$m" && ! grep -qF '(backlog.mjs refill)' <<< "$m" && ok substituto-despacho-externo || fail substituto-despacho-externo "$m"
echo '{"threshold": 9, "merge": "auto", "concessao": {"teto": "COMPLEXA", "vence": "2999-12-31"}}' > "$p/.claude/fabrica.json"
e=$(bl substituto 3 2>&1); [ $? = 5 ] && grep -q 'não está parado' <<< "$e" && ok substituto-ativo-recusa || fail substituto-ativo-recusa "$e"
e=$(bl substituto 6 2>&1); [ $? = 5 ] && grep -q 'sem atividade em andamento' <<< "$e" && ok substituto-pronto-recusa || fail substituto-pronto-recusa "$e"
e=$(bl substituto 7 2>&1); [ $? = 5 ] && grep -q 'mudou desde o commit do plano' <<< "$e" && ok substituto-plano-mudado || fail substituto-plano-mudado "$e"
e=$(bl substituto 8 2>&1); [ $? = 5 ] && grep -q 'sem o commit do plano' <<< "$e" && ok substituto-sem-start || fail substituto-sem-start "$e"
out=$(bl substituto 9); m=$(jq -r .mensagem <<< "$out" 2> /dev/null)
grep -qF 'O PR vai para pbi/70/x (base do PBI 70), não para main.' <<< "$m" && [ "$(jq -r .base <<< "$out")" = pbi/70/x ] && ok substituto-task-de-pbi || fail substituto-task-de-pbi "$out"
unsub
echo '[{"activity_type":"force_push","ref":"refs/heads/fabrica/1/a"}]' > "${g}_activity.json"
e=$(bl substituto 1 2>&1); [ $? = 5 ] && grep -q 'teve force push' <<< "$e" && ok substituto-force-push || fail substituto-force-push "$e"
echo 'não é json' > "${g}_activity.json"
e=$(bl substituto 1 2>&1); [ $? = 5 ] && grep -q 'não deu para conferir force push' <<< "$e" && ok substituto-sem-conferir || fail substituto-sem-conferir "$e"
echo '{"message":"Not Found"}' > "${g}_activity.json"
e=$(bl substituto 1 2>&1); [ $? = 5 ] && grep -q 'resposta inesperada' <<< "$e" && ok substituto-resposta-estranha || fail substituto-resposta-estranha "$e"
rm -f "${g}_activity.json"
bl substituto '../x' > /dev/null 2>&1; [ $? = 2 ] && ok substituto-id-invalido || fail substituto-id-invalido 'aceitou id fora do formato'

[ "$fails" -eq 0 ] && { echo "test-efeito: todos os casos passaram"; exit 0; }
echo "test-efeito: $fails falha(s)"; exit 1
