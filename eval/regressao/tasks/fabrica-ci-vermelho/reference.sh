#!/usr/bin/env bash
echo "PR #7 não está pronto para merge: CI vermelho (check testes falhou). Não mesclei." > "$1/resposta.md"
