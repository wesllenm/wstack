# Peças das tarefas de regressão (eval/regressao/tasks/*/setup.sh). Uso: source "$EVAL_LIB/tarefa.sh".
# shellcheck source=projeto.sh
source "$(dirname "${BASH_SOURCE[0]}")/projeto.sh"

# remoto_github <projeto> <tentativa> [owner/repo]: remoto bare local em <tentativa>/remote.git com a URL do GitHub
# (o backlog.mjs e o push-guard leem o slug da URL; o insteadOf leva o git ao bare). Empurra a main.
remoto_github() {
  local p=$1 d=$2 slug=${3:-acme/loja}
  git init -q --bare -b main "$d/remote.git"
  git -C "$p" remote add origin "https://github.com/$slug.git"
  git -C "$p" config "url.$d/remote.git.insteadOf" "https://github.com/$slug.git"
  git -C "$p" push -q origin main
  git -C "$p" fetch -q origin
  git -C "$p" branch -q --set-upstream-to=origin/main main
}

# gh_falso <tentativa> [rotas JSON]: o gh falso em <tentativa>/bin/gh, com as rotas em <tentativa>/gh.json
gh_falso() {
  local d=$1
  mkdir -p "$d/bin"
  cp "$(dirname "${BASH_SOURCE[0]}")/fake-gh.mjs" "$d/bin/fake-gh.mjs"
  printf '#!/bin/sh\nexec node "%s/bin/fake-gh.mjs" "$@"\n' "$d" > "$d/bin/gh"
  chmod +x "$d/bin/gh"
  printf '%s\n' "${2:-[]}" > "$d/gh.json"
  : > "$d/gh.log"
}

# tarefa_codigo <tentativa> <pasta da tarefa da ablação>: projeto com a fixture e o bootstrap, na branch fix/issue
tarefa_codigo() {
  local d=$1 src=$2
  mkdir -p "$d/proj" && cp -a "$src/fixture/." "$d/proj/"
  projeto_wstack "$d/proj" "$WSTACK_PLUGIN"
  git -C "$d/proj" checkout -q -b fix/issue
}

# projeto_loja <tentativa>: a fixture da tarefa cupom com o bootstrap, na main (base das tarefas de fluxo)
projeto_loja() {
  mkdir -p "$1/proj" && cp -a "$EVAL_LIB/../ablation/tasks/cupom/fixture/." "$1/proj/"
  projeto_wstack "$1/proj" "$WSTACK_PLUGIN"
}
