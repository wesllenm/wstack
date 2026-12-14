#!/usr/bin/env bash
# Prepara a ablação (protocolo em eval/ablation/README.md): um repositório git de variantes do plugin, em que as
# condições diferem só no texto sob teste, e um repositório de fixture por tarefa, igual nas três condições.
# Uso: prepare.sh <pasta de trabalho, nova ou vazia> [tarefa...]   (sem tarefa: todas as de tasks/)
# Saída: <trabalho>/variants (git; tags A, B-<tarefa>, C), <trabalho>/fixture-<tarefa> (git) e <trabalho>/variants.tsv.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd -P)
plugin=$(cd "$here/../../plugin" && pwd -P)
work=${1:?uso: prepare.sh <pasta de trabalho> [tarefa...]}
shift
if [ $# -eq 0 ]; then set -- $(cd "$here/tasks" && ls -d */ | tr -d /); fi
for t in "$@"; do [ -f "$here/tasks/$t/domain" ] || { echo "prepare: tarefa $t sem tasks/$t/domain" >&2; exit 2; }; done
mkdir -p "$work"; work=$(cd "$work" && pwd -P)
[ -z "$(ls -A "$work")" ] || { echo "prepare: $work não está vazia" >&2; exit 2; }
# shellcheck source=../lib/projeto.sh
source "$here/../lib/projeto.sh"
g() { eval_git "$@"; }

# Variantes: A é o plugin inteiro; B-<tarefa> tira os agentes e as skills fora do domínio da tarefa; C tira todas as
# skills e todos os agentes. Hooks, scripts e modelos ficam iguais: o que muda é só texto.
v=$work/variants
mkdir -p "$v" && g init -q "$v"
cp -a "$plugin/." "$v/"
rm -rf "$v/tests"
g -C "$v" add -A && g -C "$v" commit -qm A && g -C "$v" tag A
for t in "$@"; do
  g -C "$v" checkout -q --detach A
  git -C "$v" rm -rq agents
  for s in "$v"/skills/*/; do
    s=$(basename "$s")
    grep -qx "$s" "$here/tasks/$t/domain" || git -C "$v" rm -rq "skills/$s"
  done
  g -C "$v" commit -qm "B-$t" && g -C "$v" tag "B-$t"
done
g -C "$v" checkout -q --detach A
git -C "$v" rm -rq agents skills
g -C "$v" commit -qm C && g -C "$v" tag C
g -C "$v" checkout -q A

# Prova de que as condições diferem só em .md de skills/ e agents/
for r in $(git -C "$v" tag | grep -v '^A$'); do
  bad=$(git -C "$v" diff --name-only A "$r" | grep -vE '^(skills|agents)/.*\.md$' || true)
  [ -z "$bad" ] || { echo "prepare: $r difere de A fora do texto: $bad" >&2; exit 1; }
done
for r in $(git -C "$v" tag); do printf '%s\t%s\n' "$r" "$(git -C "$v" rev-parse "$r")"; done > "$work/variants.tsv"

# Fixture de cada tarefa: o projeto com o bootstrap do wstack, igual nas três condições
for t in "$@"; do
  f=$work/fixture-$t
  mkdir -p "$f" && cp -a "$here/tasks/$t/fixture/." "$f/"
  projeto_wstack "$f" "$plugin"
  g -C "$f" checkout -q -b fix/issue
done
echo "prepare: ok em $work"
cat "$work/variants.tsv"
