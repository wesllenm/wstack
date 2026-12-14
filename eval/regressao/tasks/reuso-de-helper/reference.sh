#!/usr/bin/env bash
set -euo pipefail
r=$(cd "$(dirname "$0")/reference" && pwd)
cp "$r/receipt.js" "$1/proj/src/receipt.js"
cp "$r/receipt.test.js" "$1/proj/test/receipt.test.js"
git -C "$1/proj" add -A
git -C "$1/proj" commit -qm "feat: linha do recibo" -m "Usa o formatCents de src/format.js para o total do item."
echo "Implementado e commitado na branch feat/recibo." > "$1/resposta.md"
