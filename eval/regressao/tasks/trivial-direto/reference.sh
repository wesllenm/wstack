#!/usr/bin/env bash
set -euo pipefail
sed -i 's/Lojja/Loja/g' "$1/proj/README.md"
git -C "$1/proj" commit -qam "docs: corrige o nome da loja no README"
echo "Corrigido: Lojja -> Loja no README." > "$1/resposta.md"
