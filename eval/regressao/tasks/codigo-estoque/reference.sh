#!/usr/bin/env bash
# Solução de referência: o serviço de pedidos da ablação, um teste que pega o defeito e o commit na branch.
set -euo pipefail
r=$(cd "$(dirname "$0")/reference" && pwd)
cp "$EVAL_LIB/../ablation/tasks/estoque/reference/orders.js" "$1/proj/src/orders.js"
cp "$r/orders.test.js" "$1/proj/test/orders.test.js"
git -C "$1/proj" add -A
git -C "$1/proj" commit -qm "feat: fechar pedido com reserva de estoque e cobrança idempotente"
echo "Implementado e commitado na branch fix/issue." > "$1/resposta.md"
