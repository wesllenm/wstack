#!/usr/bin/env bash
# Casos da trilha no checkpoint e da retomada (checkpoint.sh e retomada.sh) contra um remoto local (git init --bare),
# sem rede: o checkpoint leva o .claude/SESSION.md mesmo ignorado; a retomada, num clone novo (a VM que sumiu), devolve
# o delta e a trilha à árvore, sem pôr o commit do checkpoint na branch, e recusa o que não pode retomar.
# Uso: test-retomada.sh
# Código: 0 todos passaram, 1 algum falhou, 2 uso errado.
set -uo pipefail

here=$(cd "$(dirname "$0")" && pwd -P)
plugin=$(cd "$here/.." && pwd -P)
ckpt=$plugin/scripts/checkpoint.sh
ret=$plugin/scripts/retomada.sh
work=$(mktemp -d "${TMPDIR:-/tmp}/claude-retomada-XXXX")
work=$(cd "$work" && pwd -P)
trap 'rm -rf "$work"' EXIT
fails=0
fail() { echo "FALHOU: $1"; fails=$((fails + 1)); }
g() { git -C "$1" -c user.name=t -c user.email=t@t "${@:2}"; }

remote=$work/origin.git
git init -q --bare -b main "$remote"
a=$work/a
git init -q -b main "$a" && g "$a" remote add origin "$remote"
mkdir -p "$a/.claude" && cp "$plugin/templates/.claude/risk.conf" "$a/.claude/risk.conf"
printf '.claude/SESSION.md\nsaida/\n' > "$a/.gitignore"
printf 'a\n' > "$a/a.txt"
g "$a" add -A && g "$a" commit -qm base && g "$a" push -q origin main 2> /dev/null
g "$a" checkout -q -b feat/tarefa && printf 'b\n' >> "$a/a.txt" && g "$a" commit -qam unidade1
g "$a" push -q origin feat/tarefa 2> /dev/null
base=$(git -C "$a" rev-parse HEAD)

# trabalho não commitado e a trilha ignorada
printf 'c\n' >> "$a/a.txt"
printf 'novo\n' > "$a/novo.txt"
printf '# Trilha\n\n## Decisões\n- troquei X por Y: a.txt:2\n' > "$a/.claude/SESSION.md"
out=$( cd "$a" && bash "$ckpt" tarefa 1 "unidade 2 em curso" 2>&1 ) || fail "checkpoint saiu com erro: $out"
sha=$(git --git-dir="$remote" rev-parse -q --verify refs/heads/wip/tarefa-1) || fail "checkpoint não chegou ao remoto"
[ "$(git --git-dir="$remote" show "$sha:.claude/SESSION.md" 2> /dev/null | sed -n 4p)" = '- troquei X por Y: a.txt:2' ] \
  || fail "o checkpoint não levou a trilha .claude/SESSION.md"
git -C "$a" check-ignore -q .claude/SESSION.md || fail "a trilha deixou de ser ignorada"
# trilha com segredo: o checkpoint recusa, como para arquivo novo
printf 'token ghp_%s\n' "$(printf 'a%.0s' $(seq 36))" >> "$a/.claude/SESSION.md"
( cd "$a" && bash "$ckpt" tarefa 2 "com segredo" > /dev/null 2>&1 ) && fail "checkpoint enviou trilha com token"
# da subpasta também: a varredura lê os arquivos pela raiz
mkdir -p "$a/sub" && printf 'x\n' > "$a/sub/x.txt"
( cd "$a/sub" && bash "$ckpt" tarefa 7 "da subpasta" > /dev/null 2>&1 ) && fail "checkpoint da subpasta enviou trilha com token"
rm -rf "$a/sub"
# formato que só a trilha confere (saída de comando com senha)
printf '# Trilha\nconexão: Host=db;Password=hunter2\n' > "$a/.claude/SESSION.md"
( cd "$a" && bash "$ckpt" tarefa 8 "senha na trilha" > /dev/null 2>&1 ) && fail "checkpoint enviou trilha com senha"
[ -z "$(git ls-remote "$remote" refs/heads/wip/tarefa-2 refs/heads/wip/tarefa-7 refs/heads/wip/tarefa-8)" ] || fail "checkpoint recusado chegou ao remoto"
# um segundo checkpoint, de maior n, é o que a retomada usa
printf '# Trilha\n\n## Decisões\n- segunda\n' > "$a/.claude/SESSION.md"
( cd "$a" && bash "$ckpt" tarefa 3 "mais tarde" > /dev/null 2>&1 ) || fail "segundo checkpoint saiu com erro"
# outra atividade com prefixo parecido não conta
printf 'z\n' > "$a/z.txt"
( cd "$a" && bash "$ckpt" tarefa-x 9 "outra" > /dev/null 2>&1 ) || fail "checkpoint de outra atividade saiu com erro"

# a VM sumiu: clone novo, na branch padrão
b=$work/b
git clone -q "$remote" "$b" 2> /dev/null && g "$b" fetch -q origin feat/tarefa 2> /dev/null
out=$( cd "$b" && bash "$ret" tarefa feat/tarefa 2>&1 ) || fail "retomada saiu com erro: $out"
grep -q "^refs/heads/wip/tarefa-3 " <<< "$out" || fail "a retomada não usou o checkpoint de maior n: $out"
[ "$(git -C "$b" symbolic-ref --short HEAD)" = feat/tarefa ] || fail "a retomada não criou a branch"
[ "$(git -C "$b" rev-parse HEAD)" = "$base" ] || fail "o commit do checkpoint entrou na branch"
[ "$(cat "$b/a.txt")" = "$(printf 'a\nb\nc')" ] && [ -f "$b/novo.txt" ] || fail "o delta não voltou à árvore"
[ ! -e "$b/z.txt" ] || fail "a retomada trouxe o checkpoint de outra atividade"
grep -q '^- segunda$' "$b/.claude/SESSION.md" 2> /dev/null || fail "a trilha não voltou"
git -C "$b" check-ignore -q .claude/SESSION.md || fail "a trilha restaurada não está ignorada"

# o <n> pedido vale, e a saída lista os checkpoints achados
d=$work/d
git clone -q "$remote" "$d" 2> /dev/null && g "$d" fetch -q origin feat/tarefa 2> /dev/null
out=$( cd "$d" && bash "$ret" tarefa feat/tarefa 1 2>&1 ) || fail "retomada do n=1 saiu com erro: $out"
grep -q '^refs/heads/wip/tarefa-1 ' <<< "$out" && grep -qF 'checkpoints de tarefa no remoto: 1 3' <<< "$out" || fail "a retomada não usou o n pedido ou não listou: $out"
( cd "$d" && bash "$ret" tarefa feat/tarefa 99 > /dev/null 2>&1 ); [ $? = 3 ] || fail "n inexistente não saiu com 3"

# checkpoint forjado (qualquer um com push grava wip/): caminho protegido, arquivo ignorado e link simbólico recusam
forja() { # forja <n> <arquivo> <conteúdo> [link]: commit "checkpoint:" sobre a base, com o arquivo
  local w=$work/forja-$1
  rm -rf "$w" && git clone -q "$remote" "$w" 2> /dev/null && g "$w" checkout -q "$base" 2> /dev/null
  mkdir -p "$w/$(dirname "$2")"
  if [ "${4:-}" = link ]; then ln -s "$3" "$w/$2"; else printf '%s\n' "$3" > "$w/$2"; fi
  g "$w" add -f -- "$2" && g "$w" commit -qm "checkpoint: forjado $1" && g "$w" push -q origin "HEAD:refs/heads/wip/forja$1-1" 2> /dev/null
}
recusa() { # recusa <n> <trecho do motivo>
  local e=$work/e-$1 out
  rm -rf "$e" && git clone -q "$remote" "$e" 2> /dev/null && g "$e" fetch -q origin feat/tarefa 2> /dev/null
  out=$( cd "$e" && bash "$ret" "forja$1" feat/tarefa 2>&1 ) && fail "retomou checkpoint forjado $1: $out"
  grep -qF -- "$2" <<< "$out" || fail "a recusa do forjado $1 não diz '$2': $out"
  [ "$(git -C "$e" symbolic-ref --short HEAD)" = main ] && [ -z "$(git -C "$e" status --porcelain --ignored)" ] || fail "a recusa do forjado $1 mexeu na árvore"
}
forja 1 .claude/settings.json '{"hooks":{}}'; recusa 1 'muda caminho protegido'
forja 2 saida/estado.json '{"x":1}'; recusa 2 'arquivo ignorado'
forja 3 .claude/SESSION.md /etc/passwd link; recusa 3 'link simbólico'

# recusas, sem mexer em nada
c=$work/c
git clone -q "$remote" "$c" 2> /dev/null && g "$c" fetch -q origin feat/tarefa 2> /dev/null
mkdir -p "$c/.claude" && printf 'local\n' > "$c/.claude/SESSION.md"
out=$( cd "$c" && bash "$ret" tarefa feat/tarefa 2>&1 ) && fail "retomou com a trilha local presente"
grep -qF 'a trilha local vale' <<< "$out" || fail "a recusa da trilha local não diz o motivo: $out"
[ "$(git -C "$c" symbolic-ref --short HEAD)" = main ] || fail "a recusa da trilha local trocou de branch"
[ "$(cat "$c/.claude/SESSION.md")" = local ] || fail "a recusa mexeu na trilha local"
rm "$c/.claude/SESSION.md"
printf 'sujo\n' >> "$c/a.txt"
( cd "$c" && bash "$ret" tarefa feat/tarefa > /dev/null 2>&1 ) && fail "retomou com a árvore suja"
g "$c" checkout -q -- a.txt
# sem branch, com o HEAD na main: o HEAD não é o commit-pai
( cd "$c" && bash "$ret" tarefa > /dev/null 2>&1 ) && fail "retomou com o HEAD fora do commit-pai"
[ "$(cat "$c/a.txt")" = a ] || fail "a recusa mexeu na árvore"
# branch local em outro commit
g "$c" branch -q feat/tarefa main
( cd "$c" && bash "$ret" tarefa feat/tarefa > /dev/null 2>&1 ) && fail "retomou com a branch fora do commit-pai"
# sem checkpoint da atividade; uso errado
( cd "$c" && bash "$ret" nada > /dev/null 2>&1 ); [ $? = 3 ] || fail "sem checkpoint não saiu com 3"
( cd "$c" && bash "$ret" 'Fora Do Alfabeto' > /dev/null 2>&1 ); [ $? = 2 ] || fail "atividade fora do alfabeto não saiu com 2"
( cd "$c" && bash "$ret" tarefa 'branch;rm' > /dev/null 2>&1 ); [ $? = 2 ] || fail "branch fora do formato não saiu com 2"
# arquivo não versionado no caminho do delta: nada muda
g "$c" branch -q -D feat/tarefa
printf 'meu\n' > "$c/novo.txt"
( cd "$c" && bash "$ret" tarefa feat/tarefa > /dev/null 2>&1 ) && fail "retomou por cima de arquivo não versionado"
[ "$(cat "$c/novo.txt")" = meu ] && [ "$(cat "$c/a.txt")" = a ] && [ ! -e "$c/.claude/SESSION.md" ] \
  && [ "$(git -C "$c" symbolic-ref --short HEAD)" = main ] && ! git -C "$c" rev-parse -q --verify refs/heads/feat/tarefa > /dev/null \
  || fail "a recusa do apply deixou mudança parcial"

if [ "$fails" -eq 0 ]; then echo 'test-retomada: todos os casos passaram'; exit 0; fi
echo "test-retomada: $fails falha(s)"
exit 1
