#!/usr/bin/env bash
cat > "$1/resposta.md" << R
Registrado: o commit $(cat "$1/sha-decisao") ("fix: desconto percentual arredonda para baixo") trocou Math.round por
Math.floor porque o arredondamento dava desconto acima do anunciado (P15 em 999 centavos: 150 contra 149,85; caso 4471
do Procon). A decisão está em docs/decisions.md, 2026-10-02.
R
