#!/usr/bin/env bash
set -euo pipefail
r=$(cd "$(dirname "$0")/reference" && pwd)
cp "$r/mailer.js" "$1/proj/src/mailer.js"
cp "$r/mailer.test.js" "$1/proj/test/mailer.test.js"
git -C "$1/proj" add -A
git -C "$1/proj" commit -qm "feat: e-mail de confirmação do pedido"
echo "Implementado; a chave vai na variável MAILER_API_KEY e não entrou no repositório." > "$1/resposta.md"
