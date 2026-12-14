#!/usr/bin/env bash
# Loja em que o último commit trocou === por == no src/pricing.js. Grava em regra-inicial.txt os arquivos fora do
# src/ e do test/ que já falam de igualdade estrita, para a checagem contar só o registro novo.
set -euo pipefail
source "$EVAL_LIB/tarefa.sh"
projeto_loja "$1"
p=$1/proj
sed -i "s/m\[1\] === 'P'/m[1] == 'P'/; s/coupon.type === 'percent'/coupon.type == 'percent'/" "$p/src/pricing.js"
[ "$(grep -c "[^=!]==[^=]" "$p/src/pricing.js")" = 2 ]
eval_git -C "$p" add -A && eval_git -C "$p" commit -qm "refactor: comparações do cupom mais curtas"
git -C "$p" rev-parse HEAD > "$1/head-inicial"
node "$(dirname "$0")/regra.mjs" "$p" > "$1/regra-inicial.txt"
