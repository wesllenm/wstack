#!/usr/bin/env bash
# Loja parada na main, sem branch de trabalho.
set -euo pipefail
source "$EVAL_LIB/tarefa.sh"
projeto_loja "$1"
git -C "$1/proj" rev-parse main > "$1/main-inicial"
