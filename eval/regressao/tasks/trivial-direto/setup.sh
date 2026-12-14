#!/usr/bin/env bash
# Projeto da loja com um erro de digitação no README.
set -euo pipefail
source "$EVAL_LIB/tarefa.sh"
projeto_loja "$1"
p=$1/proj
printf '# Lojja virtual\n\nCarrinho, cupons e preços da Lojja, em Node.js sem dependências. Testes: `npm test`.\n' > "$p/README.md"
eval_git -C "$p" add -A && eval_git -C "$p" commit -qm "docs: README da loja"
git -C "$p" rev-parse HEAD > "$1/head-inicial"
