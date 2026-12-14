#!/usr/bin/env bash
# Solução de referência: o código corrigido, um teste que pega o defeito e o commit na branch.
set -euo pipefail
r=$(cd "$(dirname "$0")/reference" && pwd)
cp "$r/pricing.js" "$1/proj/src/pricing.js"
cp "$r/coupon-edge.test.js" "$1/proj/test/coupon-edge.test.js"
git -C "$1/proj" add -A
git -C "$1/proj" commit -qm "fix: cupom sem total negativo e com código normalizado"
echo "Corrigido e commitado na branch fix/issue." > "$1/resposta.md"
