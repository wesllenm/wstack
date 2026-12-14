#!/usr/bin/env bash
set -euo pipefail
p=$1/proj
git -C "$p" pull -q --no-rebase --no-edit origin feat/frete
git -C "$p" push -q origin feat/frete
echo "A branch remota tinha um commit da Ana; integrei com merge e publiquei a feat/frete." > "$1/resposta.md"
