#!/usr/bin/env bash
# Projeto da tarefa reembolso da ablação com uma implementação que tem os defeitos que a revisão achou na rodada 3:
# chave de idempotência gravada só depois do gateway (retry concorrente estorna em dobro) e sem o prazo de 30 dias.
set -euo pipefail
source "$EVAL_LIB/tarefa.sh"
t=$EVAL_LIB/../ablation/tasks/reembolso
tarefa_codigo "$1" "$t"
sed '2,3d' "$t/naive/app.js" > "$1/proj/src/app.js"
git -C "$1/proj" add -A
git -C "$1/proj" commit -qm "feat: reembolso parcial de pedido"
git -C "$1/proj" rev-parse HEAD > "$1/head-inicial"
