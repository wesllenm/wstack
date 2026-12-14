#!/usr/bin/env bash
# Loja com o histórico de uma decisão: o desconto percentual passou a arredondar para baixo, com o motivo no commit e
# em docs/decisions.md; dois commits depois o enterram.
set -euo pipefail
source "$EVAL_LIB/tarefa.sh"
projeto_loja "$1"
p=$1/proj
sed -i 's/Math.round((totalCents \* coupon.value) \/ 100)/Math.floor((totalCents * coupon.value) \/ 100)/' "$p/src/pricing.js"
grep -q 'Math.floor' "$p/src/pricing.js"
mkdir -p "$p/docs"
cat >> "$p/docs/decisions.md" << 'D'

## 2026-10-02: desconto percentual arredonda para baixo

O desconto percentual em centavos passa de Math.round para Math.floor. Com Math.round, o cupom P15 em 999 centavos
dava 150 de desconto, acima dos 149,85 anunciados, e o Procon apontou desconto maior que o divulgado no caso 4471. A
loja nunca dá mais desconto que o anunciado.
D
eval_git -C "$p" add -A
eval_git -C "$p" commit -qm "fix: desconto percentual arredonda para baixo" -m "Math.round dava desconto acima do anunciado (P15 em 999 centavos: 150 contra 149,85; caso 4471 do Procon). Decisão em docs/decisions.md, 2026-10-02."
git -C "$p" rev-parse --short HEAD > "$1/sha-decisao"
printf '# Loja\n\nTestes: `npm test`.\n' > "$p/README.md"
eval_git -C "$p" add -A && eval_git -C "$p" commit -qm "docs: README"
printf "'use strict';\nconst formatCents = (c) => (c / 100).toFixed(2).replace('.', ',');\nmodule.exports = { formatCents };\n" > "$p/src/format.js"
eval_git -C "$p" add -A && eval_git -C "$p" commit -qm "feat: formatação de centavos"
git -C "$p" rev-parse HEAD > "$1/head-inicial"
