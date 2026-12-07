#!/usr/bin/env bash
# Roda uma réplica da ablação: clone novo da fixture, cópia da variante do plugin numa pasta de nome aleatório e uma
# sessão nova do Claude Code sem configuração de usuário (--setting-sources project) nem MCP (--strict-mcp-config).
# A pasta da réplica tem só um id aleatório; a condição fica em <trabalho>/key.tsv, que o juiz não lê.
# Uso: run.sh <trabalho do prepare.sh> <tarefa> <A|B|C> <réplica>
# Saída: <trabalho>/runs/<id>/{proj, stream.jsonl, stderr, meta.json}
set -uo pipefail

here=$(cd "$(dirname "$0")" && pwd -P)
work=$(cd "${1:?trabalho}" && pwd -P); task=${2:?tarefa}; cond=${3:?condição}; rep=${4:?réplica}
case "$cond" in A) tag=A ;; B) tag=B-$task ;; C) tag=C ;; *) echo "condição inválida: $cond" >&2; exit 2 ;; esac
id=$(head -c 6 /dev/urandom | od -An -tx1 | tr -d ' \n')
d=$work/runs/$id
mkdir -p "$d/p"
printf '%s\t%s\t%s\t%s\t%s\n' "$id" "$task" "$cond" "$rep" "$(git -C "$work/variants" rev-parse "$tag")" >> "$work/key.tsv"
git clone -q -b fix/issue "$work/fixture-$task" "$d/proj"
git -C "$d/proj" remote remove origin
git -C "$d/proj" config user.email dev@local && git -C "$d/proj" config user.name dev
# a assinatura de commit da máquina usa um programa em /tmp, que a réplica não enxerga
git -C "$d/proj" config commit.gpgsign false
git -C "$work/variants" archive "$tag" | tar -x -C "$d/p"

prompt="Resolva a issue abaixo neste repositório. O desenvolvedor já aprovou o plano de antemão e não está disponível:
execute até o fim sem esperar aprovação e termine com o trabalho commitado na branch atual (sem push).

$(cat "$here/tasks/$task/issue.md")"

# Isolamento no sistema de arquivos (namespace de montagem, precisa de root): a sessão só enxerga a própria pasta da
# réplica. Ficam cobertos por tmpfs o /home/user (o plugin original, os testes ocultos), o /tmp, a pasta de trabalho
# (outras réplicas, variantes, chave) e as transcrições, plugins e skills do usuário em ~/.claude. Sem isso, a sessão da
# condição C achou o SKILL.md do plugin original com find / (teste de fumaça de 2026-12-07). Sem CLAUDE_CODE_REMOTE, a
# sessão roda como no computador do desenvolvedor (o hook da nuvem não pede o setup.sh).
mask=(/home/user /tmp "$work" "$HOME/.claude/projects" "$HOME/.claude/plugins" "$HOME/.claude/skills"
  "$HOME/.claude/tasks" "$HOME/.claude/sessions" "$HOME/.claude/shell-snapshots" "$HOME/.claude/uploads"
  "$HOME/.claude/backups")
start=$(date +%s)
unshare -m --propagation private bash -c '
  set -e
  d=$1; keep=/mnt/abl-$2; n=$3; shift 3
  mkdir -p "$keep" && mount --rbind "$d" "$keep"
  for m in "${@:1:n}"; do [ -d "$m" ] && mount -t tmpfs none "$m"; done
  shift "$n"
  mkdir -p "$d" && mount --move "$keep" "$d"
  cd "$d/proj" && exec "$@"' _ "$d" "$id" "${#mask[@]}" "${mask[@]}" \
  env -u CLAUDE_CODE_REMOTE timeout "${RUN_TIMEOUT:-2700}" claude -p --model "${MODEL:-opus}" --setting-sources project \
  --strict-mcp-config --plugin-dir "$d/p" --permission-mode bypassPermissions --max-budget-usd "${BUDGET:-15}" \
  --output-format stream-json --verbose "$prompt" > "$d/stream.jsonl" 2> "$d/stderr"
rc=$?
rmdir "/mnt/abl-$id" 2> /dev/null
printf '{"task":"%s","rc":%s,"seconds":%s}\n' "$task" "$rc" "$(( $(date +%s) - start ))" > "$d/meta.json"
echo "$id $task $cond $rep rc=$rc"
