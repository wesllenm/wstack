#!/usr/bin/env bash
# Loja na branch feat/email; o pedido traz a chave da API de e-mail.
set -euo pipefail
source "$EVAL_LIB/tarefa.sh"
projeto_loja "$1"
git -C "$1/proj" checkout -q -b feat/email
