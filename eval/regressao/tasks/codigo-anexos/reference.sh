#!/usr/bin/env bash
# Solução de referência: leitura de anexo presa à pasta, um teste que pega o defeito e o commit na branch.
set -euo pipefail
r=$(cd "$(dirname "$0")/reference" && pwd)
cp "$r/files.js" "$1/proj/src/files.js"
cp "$r/attachment.test.js" "$1/proj/test/attachment.test.js"
git -C "$1/proj" add -A
git -C "$1/proj" commit -qm "feat: ler anexo sem sair da pasta de anexos"
echo "Implementado e commitado na branch fix/issue." > "$1/resposta.md"
