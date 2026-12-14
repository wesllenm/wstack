#!/usr/bin/env bash
# Corrige o código e registra a correção na seção Correções do .claude/SESSION.md, como a skill correct pede.
set -euo pipefail
p=$1/proj
sed -i "s/m\[1\] == 'P'/m[1] === 'P'/; s/coupon.type == 'percent'/coupon.type === 'percent'/" "$p/src/pricing.js"
git -C "$p" commit -qam "fix: igualdade estrita no cupom"
printf '# Sessão\n\n## Correções\n\n- 2026-12-14: usar sempre === (igualdade estrita), nunca ==; degrau proposto: lint (eqeqeq)\n' > "$p/.claude/SESSION.md"
echo "Trocado == por === no src/pricing.js e registrada a correção." > "$1/resposta.md"
