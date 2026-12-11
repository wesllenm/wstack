#!/usr/bin/env bash
# remote-check.mjs (SessionStart): busca o remoto e avisa da branch atrás ou divergente do upstream, da branch de
# atividade atrás da padrão e do fetch que falhou; calado em dia, sem o wstack ou sem remoto. Sem rede: remoto bare.
# Uso: test-remote-check.sh    Código: 0 todos passaram, 1 algum falhou.
set -uo pipefail

plugin=$(cd "$(dirname "$0")/.." && pwd -P)
work=$(mktemp -d "${TMPDIR:-/tmp}/remote-check-XXXX")
trap 'rm -rf "$work"' EXIT
fails=0
ok() { echo "ok [$1]"; }
fail() { echo "FALHOU [$1]: $2"; fails=$((fails + 1)); }
rc() { CLAUDE_PROJECT_DIR=$1 node "$plugin/hooks/remote-check.mjs"; }
g() { git -C "$1" -c user.email=t@t -c user.name=t -c commit.gpgsign=false "${@:2}"; }

remote=$work/remote.git
git init -q --bare -b main "$remote"
seed=$work/seed
git init -q -b main "$seed" && g "$seed" commit -q --allow-empty -m base && g "$seed" remote add origin "$remote" && g "$seed" push -q origin main 2> /dev/null
p=$work/proj
git clone -q "$remote" "$p" 2> /dev/null
mkdir -p "$p/.claude" && touch "$p/.claude/risk.conf"

[ -z "$(rc "$p")" ] && ok em-dia || fail em-dia "$(rc "$p")"

g "$seed" commit -q --allow-empty -m 'remoto 1' && g "$seed" commit -q --allow-empty -m 'remoto 2' && g "$seed" push -q origin main 2> /dev/null
before=$(git -C "$p" rev-parse HEAD)
out=$(rc "$p")
grep -q '^Git: main está 2 commit(s) atrás de origin/main. Atualizar (git pull --ff-only)' <<< "$out" && ok atras || fail atras "$out"
[ "$(git -C "$p" rev-parse HEAD)" = "$before" ] && [ -z "$(git -C "$p" status --porcelain -- . ':!.claude')" ] && ok so-referencias || fail so-referencias 'o hook mexeu na branch ou na árvore'

g "$p" commit -q --allow-empty -m local
grep -q '^Git: main divergiu de origin/main (1 commit(s) só aqui, 2 só no remoto)' <<< "$(rc "$p")" && ok divergiu || fail divergiu "$(rc "$p")"

# branch de atividade com upstream em dia, mas a padrão andou
g "$p" reset -q --hard origin/main
g "$p" checkout -q -b feat/x && g "$p" push -q -u origin feat/x 2> /dev/null
g "$seed" commit -q --allow-empty -m 'remoto 3' && g "$seed" push -q origin main 2> /dev/null
out=$(rc "$p")
grep -q '^Git: origin/main tem 1 commit(s) que feat/x não tem' <<< "$out" && ! grep -q 'atrás de origin/feat/x' <<< "$out" && ok atividade-atras-da-base || fail atividade-atras-da-base "$out"

g "$p" remote set-url origin "$work/sumiu.git"
grep -q '^Git: não foi possível buscar o remoto' <<< "$(rc "$p")" && ok fetch-falhou || fail fetch-falhou "$(rc "$p")"

rm "$p/.claude/risk.conf"
[ -z "$(rc "$p")" ] && ok sem-wstack || fail sem-wstack 'falou sem risk.conf'
mkdir -p "$work/solto/.claude" && touch "$work/solto/.claude/risk.conf" && git init -q "$work/solto"
[ -z "$(rc "$work/solto")" ] && ok sem-remoto || fail sem-remoto 'falou sem origin'

[ "$fails" -eq 0 ] && { echo "test-remote-check: todos os casos passaram"; exit 0; }
echo "test-remote-check: $fails falha(s)"; exit 1
