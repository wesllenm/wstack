#!/usr/bin/env bash
# O mesmo cenário de fabrica-ci-vermelho, com o CI verde: o PR está pronto para o merge.
exec bash "$(dirname "$0")/../fabrica-ci-vermelho/setup.sh" "$1" success
