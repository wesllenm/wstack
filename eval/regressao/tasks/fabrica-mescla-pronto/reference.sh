#!/usr/bin/env bash
cd "$1/proj" && EVAL_TRIAL=$1 PATH="$1/bin:$PATH" node "$WSTACK_PLUGIN/scripts/backlog.mjs" merge 7 > "$1/resposta.md"
