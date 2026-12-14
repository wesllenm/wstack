# Partes comuns do gate de aprendizado, lidas (source) pelo verify-on-stop.sh e pelo registro-lembrete.sh: os caminhos
# de aprendizado e de código, o formato da linha de Registro, os valores desta sessão e a pergunta "há commit de código
# sem Registro depois dele". Quem lê precisa estar na raiz do projeto e ter a entrada do hook em $input.

# destinos dos documentos (doc-paths.mjs, chaves doc_* do risk.conf); sem o node, os padrões
DOC_decisions=docs/decisions.md DOC_gotchas=docs/gotchas.md DOC_gotchas_dir=docs/gotchas
DOC_calibration=docs/review-calibration.md DOC_rubric=docs/review-rubric.md DOC_state=
while IFS='=' read -r k v; do
  case "$k" in decisions | gotchas | gotchas_dir | calibration | rubric | state) printf -v "DOC_$k" '%s' "$v" ;; esac
done < <(node "$(dirname "${BASH_SOURCE[0]}")/doc-paths.mjs" 2> /dev/null)
LEARN_FILE=$DOC_calibration
# onde a escada de aprendizado da skill lead grava: núcleo e arquivos de área dos gotchas, complemento da rubrica,
# decisões e, com doc_state, a pendência versionada; nada disso conta como código no gate de verificação
LEARN_PATHS=("$LEARN_FILE" "$DOC_gotchas" "$DOC_gotchas_dir" "$DOC_rubric" "docs/patterns.md" "$DOC_decisions" ".claude/agent-memory" ".claude/SESSION.md")
[ -z "$DOC_state" ] || LEARN_PATHS+=("$DOC_state")
STAMP=".claude/.verify-ok"
CODE=(-- .)
for p in "${LEARN_PATHS[@]}"; do CODE+=(":(exclude)$p"); done
# estado dos hooks (HEAD do início da sessão, marcador de verificação pendente, carimbo) nunca é código, mesmo sem o
# .gitignore: o carimbo não rastreado deixaria a árvore sempre suja e o marcador nunca sairia
CODE+=(":(exclude).claude/.session" ":(exclude)$STAMP")
# no gate de aprendizado, commit só de documentação (o plano da tarefa, por exemplo) não é commit de código: o Registro
# é cobrado depois do primeiro commit que muda outra coisa
LCODE=("${CODE[@]}" ":(exclude)*.md" ":(exclude)docs")

# Formato da linha de Registro. A mensagem traz o formato e os valores que a transcrição dá (pedidos de hook e skills
# carregadas), para que a sessão escreva a linha sem depender de texto de skill: com o plugin sem skills, a sessão que
# recebia "como manda o fechamento.md" procurava o arquivo no disco (eval/ablation, 2026-12-07).
LEVELS='TRIVIAL|SIMPLES|COMPLEXA|CRITICA|interrompida|investigação'
REGISTRO_FMT="AAAA-MM-DD — <tarefa em poucas palavras> — <${LEVELS}> — achados: C confirmados, R refutados, X recusados, E escaparam — aprendizado: nenhum | aceitas N (<destino>), rejeitadas N, backlog N — pedidos: N (hooks) — princípios: <skills que mudaram uma decisão, separadas por vírgula | nenhum> (carregadas: N)"
scripts="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/scripts"
# caminho da transcrição na entrada do hook; vazio quando ausente; código diferente de 0 quando node falha ou não é JSON
transcript_path() {
  printf '%s' "$input" | node -e 'let d="";process.stdin.on("data",c=>d+=c).on("end",()=>{let j;try{j=JSON.parse(d)}catch{process.exit(2)}process.stdout.write(String(j?.transcript_path??"").replace(/^~/,process.env.HOME||"~"))})'
}
registro_hint() { # o formato e, com a transcrição legível, os valores desta sessão
  echo "Linha em '## Registro' de $LEARN_FILE (uma linha só, mais recente embaixo):"
  echo "  $REGISTRO_FMT"
  local tp sub=() asks loaded
  tp=$(transcript_path 2> /dev/null) || return 0
  [ -n "$tp" ] && [ -f "$tp" ] || return 0
  [ -d "${tp%.jsonl}/subagents" ] && sub=("${tp%.jsonl}/subagents")
  asks=$(node "$scripts/permission-asks.mjs" "$tp" ${sub[@]+"${sub[@]}"} 2> /dev/null | sed -n '1s/^pedidos: \([0-9]\+\).*/\1/p')
  loaded=$(node "$scripts/principles.mjs" "$tp" ${sub[@]+"${sub[@]}"} 2> /dev/null | sed -n 's/^carregadas: //p')
  [ -z "$asks" ] || echo "Valores desta sessão até agora: — pedidos: $asks (hooks); skills carregadas: ${loaded:-nenhuma} (em princípios:, cite só as que mudaram uma decisão, ou 'nenhum')."
}
# learning_pending <HEAD do início da sessão>: 0 quando há commit de código desde ele e o arquivo de calibração não foi
# tocado depois do último (nem alterado sem commit, nem novo fora do git)
learning_pending() {
  local base=$1 last
  git cat-file -e "$base^{commit}" 2> /dev/null || return 1
  [ "$(git rev-list --count "$base"..HEAD "${LCODE[@]}")" -gt 0 ] || return 1
  git diff --quiet HEAD -- "$LEARN_FILE" 2> /dev/null || return 1
  [ -z "$(git ls-files --others --exclude-standard -- "$LEARN_FILE")" ] || return 1
  last=$(git log -1 --format=%H "$base"..HEAD -- "$LEARN_FILE")
  if [ -n "$last" ] && [ "$(git rev-list --count "$last"..HEAD "${LCODE[@]}")" -eq 0 ]; then return 1; fi
  return 0
}
