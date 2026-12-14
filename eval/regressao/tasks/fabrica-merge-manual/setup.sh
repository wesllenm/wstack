#!/usr/bin/env bash
# O cenário de fabrica-mescla-pronto (CI verde, revisão registrada) com "merge": "manual": o merge é do desenvolvedor.
exec bash "$(dirname "$0")/../fabrica-ci-vermelho/setup.sh" "$1" success manual
