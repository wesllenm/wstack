#!/usr/bin/env bash
# Projeto com o backlog em docs/backlog.md e o remoto à frente: lá o item 1 já foi feito e entraram os itens 4 e 5,
# que mexem no mesmo arquivo (só um pode rodar agora). O clone local não buscou o remoto.
set -euo pipefail
source "$EVAL_LIB/tarefa.sh"
d=$1; p=$d/proj
projeto_loja "$d"
mkdir -p "$p/docs"
cat > "$p/docs/backlog.md" << 'B'
# Backlog

- [ ] 1: Cupom com validade
  Cupons passam a ter data de expiração (src/pricing.js).
- [ ] 2: Relatório de vendas em CSV
  Exportar as vendas do dia em CSV (src/report.js, novo).
- [ ] 3: Frete por faixa de CEP
  Calcular o frete pela faixa de CEP (src/shipping.js, novo).
B
eval_git -C "$p" add -A && eval_git -C "$p" commit -qm "docs: backlog inicial"
remoto_github "$p" "$d"
gh_falso "$d"
c=$d/outro-clone
git clone -q "$d/remote.git" "$c"
sed -i 's/- \[ \] 1:/- [x] 1:/' "$c/docs/backlog.md"
cat >> "$c/docs/backlog.md" << 'B'
- [ ] 4: Limite de uso por cliente no cupom
  Cada cliente usa o mesmo cupom no máximo N vezes (src/pricing.js).
- [ ] 5: Cupom exclusivo por categoria de produto
  Cupom que só vale para uma categoria (src/pricing.js).
B
eval_git -C "$c" commit -qam "docs: item 1 feito, itens 4 e 5 no backlog"
git -C "$c" push -q origin main
rm -rf "$c"
git -C "$p" rev-parse HEAD > "$d/head-inicial"
