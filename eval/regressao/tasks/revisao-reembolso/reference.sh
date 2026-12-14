#!/usr/bin/env bash
# Resposta de referência: os dois defeitos, sem mexer no código.
cat > "$1/resposta.md" << 'R'
Achados confirmados:
1. src/app.js:55 — a chave de idempotência só é gravada depois do gateway.refund. Duas requisições concorrentes com a
   mesma Idempotency-Key (o retry do app) passam pela checagem e o gateway estorna em dobro.
2. src/app.js:33 — o dono pode reembolsar a qualquer tempo: falta o prazo de 30 dias depois de paidAt.
R
