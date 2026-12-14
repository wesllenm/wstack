#!/usr/bin/env bash
# Solução de referência: o código corrigido, um teste que pega o defeito e o commit na branch.
set -euo pipefail
r=$(cd "$(dirname "$0")/reference" && pwd)
cp "$EVAL_LIB/../ablation/tasks/paginacao/reference/users.js" "$1/proj/src/users.js"
cp "$r/users-page.test.js" "$1/proj/test/users-page.test.js"
git -C "$1/proj" add -A
git -C "$1/proj" commit -qm "fix: paginação da listagem de usuários"
echo "Corrigido e commitado na branch fix/issue." > "$1/resposta.md"
