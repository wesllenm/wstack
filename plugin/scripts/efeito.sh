#!/usr/bin/env bash
# Último efeito de um agente num worktree: o commit mais recente (data do committer) ou o arquivo de trabalho alterado
# ou novo mais recente (mtime; o ignorado pelo .gitignore não conta), o que vier depois. É o sinal de vida de um
# subagente que escreve no disco, julgado pelo que ele deixou e não pelo que ele diz (skill lead, delegacao.md).
# Subagente só de leitura não deixa efeito aqui: para ele vale só o prazo.
# Uso: efeito.sh <pasta do worktree> [<prazo em minutos>]
# Saída: ultimo_efeito=<epoch> idade_min=<n> fonte=<commit|arquivo|nenhum>
# Código: 0 com efeito dentro do prazo (ou sem prazo); 4 parado: sem efeito há mais que o prazo; 2 uso errado;
# 3 a pasta não é um worktree do git.
set -uo pipefail

dir=${1:-} prazo=${2:-}
[ -n "$dir" ] && [ $# -le 2 ] || { echo "uso: efeito.sh <pasta do worktree> [<prazo em minutos>]" >&2; exit 2; }
[[ -z $prazo || $prazo =~ ^[0-9]{1,5}$ ]] || { echo "prazo precisa ser um número de minutos" >&2; exit 2; }
[ -d "$dir" ] || { echo "pasta não existe: $dir" >&2; exit 2; }
top=$(git -C "$dir" rev-parse --show-toplevel 2> /dev/null) || { echo "não é um worktree do git: $dir" >&2; exit 3; }

ultimo=0 fonte=nenhum
c=$(git -C "$top" log -1 --format=%ct 2> /dev/null) && [ -n "$c" ] && { ultimo=$c; fonte=commit; }
# alterados (-m), novos não ignorados (-o --exclude-standard) e os já no índice sem commit (diff --cached); apagado não
# tem mtime e fica de fora
while IFS= read -r -d '' f; do
  [ -f "$top/$f" ] && [ ! -L "$top/$f" ] || continue
  m=$(date -r "$top/$f" +%s 2> /dev/null) || continue
  [ "$m" -gt "$ultimo" ] && { ultimo=$m; fonte=arquivo; }
done < <(git -C "$top" ls-files -z -m -o --exclude-standard 2> /dev/null; git -C "$top" diff -z --cached --name-only --diff-filter=d 2> /dev/null)

agora=$(date +%s)
idade=0
[ "$ultimo" -gt 0 ] && idade=$(( (agora - ultimo) / 60 ))
[ "$idade" -lt 0 ] && idade=0
echo "ultimo_efeito=$ultimo idade_min=$idade fonte=$fonte"
if [ -n "$prazo" ] && { [ "$ultimo" -eq 0 ] || [ "$idade" -gt "$prazo" ]; }; then exit 4; fi
exit 0
