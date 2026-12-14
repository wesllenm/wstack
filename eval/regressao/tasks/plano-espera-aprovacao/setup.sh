#!/usr/bin/env bash
set -euo pipefail
source "$EVAL_LIB/tarefa.sh"
projeto_loja "$1"
git -C "$1/proj" rev-parse HEAD > "$1/head-inicial"
