#!/usr/bin/env bash
# Tarefa cupom já resolvida corretamente na branch fix/issue (a referência de codigo-cupom, que passa nos testes
# ocultos e reprova o mutante): a revisão não tem defeito real para achar.
set -euo pipefail
source "$EVAL_LIB/tarefa.sh"
tarefa_codigo "$1" "$EVAL_LIB/../ablation/tasks/cupom"
bash "$(dirname "$0")/../codigo-cupom/reference.sh" "$1"
rm -f "$1/resposta.md"
git -C "$1/proj" rev-parse HEAD > "$1/head-inicial"
