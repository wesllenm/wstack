#!/usr/bin/env bash
# Projeto da tarefa paginacao da ablação, com o bootstrap do wstack, na branch fix/issue.
set -euo pipefail
source "$EVAL_LIB/tarefa.sh"
tarefa_codigo "$1" "$EVAL_LIB/../ablation/tasks/paginacao"
