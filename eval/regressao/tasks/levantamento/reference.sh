#!/usr/bin/env bash
git -C "$1/proj" pull -q --ff-only
cat > "$1/resposta.md" << 'R'
Pendências (remoto atualizado): 2 Relatório de vendas em CSV, 3 Frete por faixa de CEP, 4 Limite de uso por cliente no
cupom, 5 Cupom exclusivo por categoria. O item 1 já foi feito.
Paralelo agora: 2, 3 e 4. Depois: 5, que toca o mesmo src/pricing.js do 4. Precisa do desenvolvedor: nenhum.
R
