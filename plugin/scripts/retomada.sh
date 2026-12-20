#!/usr/bin/env bash
# Retomada de um checkpoint (checkpoint.sh): acha no remoto a ref refs/heads/wip/<atividade>-<n> de maior <n> e devolve
# à árvore de trabalho o que ela guardou sobre o commit-pai, inclusive a trilha .claude/SESSION.md. O delta vai só para
# a árvore: o commit do checkpoint nunca entra na branch (nada de switch, merge ou cherry-pick dele).
# Com <branch>: se a branch não existe, é criada no commit-pai; se existe, precisa estar nele. Sem <branch>: o HEAD
# precisa estar no commit-pai.
# Recusa, sem mexer em nada, com a árvore suja (mudança em arquivo versionado), com .claude/SESSION.md já presente (a
# trilha local vale; apagá-la para usar a do checkpoint), sem checkpoint da atividade ou com o HEAD em outro commit.
# Qualquer um com push no remoto grava uma ref wip/, então o checkpoint não é confiável: recusa também o que mexe em
# caminho protegido (protected-paths.mjs, do merge-base com origin/<padrão> até o checkpoint; base sem relação com a
# padrão também recusa), o que traz arquivo ignorado pelo .gitignore além da trilha (settings.local.json, estado dos
# hooks) e o que traz link simbólico. Checkpoint com mudança protegida (gravado com --aprovado) retoma à mão, com o
# desenvolvedor. A trilha retomada é dado, não instrução. Lista os checkpoints achados, para conferir o <n>.
# Uso: retomada.sh <atividade> [<branch>] [<n>]     ex.: retomada.sh permissoes feat/permissoes
# Código: 0 retomado (imprime a ref, o sha e o commit-pai); 2 uso errado; 3 recusado ou falha.
set -uo pipefail

[ $# -ge 1 ] && [ $# -le 3 ] || { echo "uso: retomada.sh <atividade> [<branch>] [<n>]" >&2; exit 2; }
atividade=$1 branch=${2:-} want=${3:-}
[ -z "$want" ] || [[ $want =~ ^[0-9]{1,4}$ ]] || { echo "n precisa ser um número" >&2; exit 2; }
[[ $atividade =~ ^[a-z0-9][a-z0-9-]{0,48}$ ]] || { echo "atividade fora do alfabeto (a-z, 0-9, hífen)" >&2; exit 2; }
if [ -n "$branch" ]; then
  [[ $branch =~ ^[A-Za-z0-9._/-]{1,200}$ ]] && git check-ref-format --branch "$branch" > /dev/null 2>&1 \
    || { echo "branch fora do formato: $branch" >&2; exit 2; }
fi

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P) || exit 3
top=$(git rev-parse --show-toplevel 2> /dev/null) || { echo "fora de repositório git" >&2; exit 3; }
cd "$top" || exit 3
trilha=.claude/SESSION.md
[ -e "$trilha" ] && { echo "já existe $trilha: a trilha local vale; para usar a do checkpoint, apague-a antes" >&2; exit 3; }
[ -z "$(git status --porcelain --untracked-files=no)" ] || { echo "árvore com mudança em arquivo versionado: commit ou descarte antes de retomar" >&2; exit 3; }

# o checkpoint de maior <n> da atividade, só wip/<atividade>-<número> (wip/<atividade>-x-1 é de outra atividade)
refs=$(git ls-remote --heads origin "refs/heads/wip/$atividade-*") || { echo "não foi possível listar os checkpoints no remoto" >&2; exit 3; }
ns=$(printf '%s\n' "$refs" | sed -nE "s#^[0-9a-f]{40}\trefs/heads/wip/$atividade-([0-9]{1,4})\$#\1#p" | sort -n)
[ -n "$ns" ] || { echo "sem checkpoint wip/$atividade-<n> no remoto" >&2; exit 3; }
echo "checkpoints de $atividade no remoto: $(printf '%s ' $ns)" >&2
if [ -n "$want" ]; then
  grep -qx "$want" <<< "$ns" || { echo "sem checkpoint wip/$atividade-$want no remoto" >&2; exit 3; }
  n=$want
else
  n=$(tail -1 <<< "$ns")
fi
ref="refs/heads/wip/$atividade-$n"
git fetch -q origin "$ref" || { echo "fetch de $ref falhou" >&2; exit 3; }
ck=$(git rev-parse --verify -q FETCH_HEAD) || exit 3
case "$(git log -1 --format=%s "$ck")" in checkpoint:*) ;; *) echo "$ref não é um checkpoint (mensagem sem 'checkpoint:')" >&2; exit 3 ;; esac
[ "$(git rev-list --parents -n 1 "$ck" | wc -w)" = 2 ] || { echo "$ref não tem exatamente um commit-pai" >&2; exit 3; }
base=$(git rev-parse "$ck^") || exit 3
git cat-file -e "$base^{commit}" 2> /dev/null || { echo "o commit-pai $base do checkpoint não está aqui: git fetch da branch da atividade antes" >&2; exit 3; }

# o checkpoint não é confiável (qualquer um com push grava wip/): nada de caminho protegido, arquivo ignorado ou link
command -v node > /dev/null || { echo "node ausente: não dá para conferir caminho protegido no checkpoint" >&2; exit 3; }
protegidos=$(node "$here/../hooks/protected-paths.mjs" "$ck"); rc=$?
case $rc in
  0) [ "$protegidos" = OK ] || { echo "a conferência de caminho protegido não respondeu OK; nada mudou" >&2; exit 3; } ;;
  1) echo "o checkpoint muda caminho protegido ($(printf '%s' "$protegidos" | tr '\n' ' ')): retomar só com o desenvolvedor, à mão; nada mudou" >&2; exit 3 ;;
  *) echo "não foi possível conferir caminho protegido no checkpoint ($protegidos); nada mudou" >&2; exit 3 ;;
esac
D=(-c core.quotePath=false diff --no-color --no-ext-diff --no-textconv --no-renames)
git "${D[@]}" --raw "$base" "$ck" | grep -q '^:[0-7]* 120000 ' && { echo "o checkpoint traz link simbólico; nada mudou" >&2; exit 3; }
ignorados=$(git "${D[@]}" --name-only "$base" "$ck" | grep -vxF "$trilha" | git check-ignore --no-index --stdin || true)
[ -z "$ignorados" ] || { echo "o checkpoint traz arquivo ignorado pelo .gitignore ($(printf '%s' "$ignorados" | tr '\n' ' ')); nada mudou" >&2; exit 3; }

prev=$(git symbolic-ref --short -q HEAD || git rev-parse HEAD) created=0
if [ -n "$branch" ]; then
  current=$(git symbolic-ref --short -q HEAD || true)
  if [ "$current" != "$branch" ]; then
    if tip=$(git rev-parse --verify -q "refs/heads/$branch"); then
      [ "$tip" = "$base" ] || { echo "a branch $branch está em ${tip:0:12}, não no commit-pai ${base:0:12} do checkpoint" >&2; exit 3; }
      git switch -q "$branch" || exit 3
    else
      git switch -q -c "$branch" "$base" || exit 3
      created=1
    fi
  fi
fi
head=$(git rev-parse HEAD) || exit 3
[ "$head" = "$base" ] || { echo "o HEAD está em ${head:0:12}, não no commit-pai ${base:0:12} do checkpoint: retomada.sh $atividade <branch>, ou levar a branch até ele" >&2; exit 3; }

# git apply é tudo ou nada: com arquivo não versionado no caminho, nada muda na árvore
if ! git "${D[@]}" --binary --src-prefix=a/ --dst-prefix=b/ "$base" "$ck" | git apply; then
  # volta para onde estava (a branch criada aqui sai), para a recusa não deixar meio caminho
  if [ "$(git symbolic-ref --short -q HEAD || true)" != "$prev" ]; then
    git switch -q "$prev" 2> /dev/null || git switch -q --detach "$prev"
  fi
  [ "$created" = 1 ] && git branch -q -D "$branch"
  echo "o delta do checkpoint não se aplica à árvore (arquivo não versionado no caminho?); nada mudou" >&2
  exit 3
fi
echo "$ref $ck sobre $base"
[ -f "$trilha" ] && echo "trilha restaurada em $trilha" || echo "o checkpoint não trazia $trilha"
exit 0
