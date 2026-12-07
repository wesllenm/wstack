#!/usr/bin/env bash
# Gates determinísticos do Stop: aprendizado registrado e build, formato e testes passando.
# Os comandos vêm do .claude/risk.conf do projeto (o hook é do plugin, igual em todo projeto), uma linha cada, vale a
# última:
#   verify_solution = <arquivo que existe quando há o que compilar: solution, package.json, Cargo.toml...>
#   verify_build    = <comando de build>
#   verify_lint     = <comando de verificação de formatação; vazio ou ausente, não roda>
#   verify_test     = <comando de testes rápidos e relevantes>
# Sem verify_solution, verify_build e verify_test, o gate de verificação não roda (como num projeto ainda sem código).
# O gate de aprendizado só vale no projeto que tem o arquivo de calibração (o bootstrap o cria): o plugin pode estar
# instalado para todos os repositórios da máquina, e um repositório que não adotou o workflow não fica preso no Stop.
set -uo pipefail
input=$(cat)

cd "${CLAUDE_PROJECT_DIR:-.}" || exit 0
git rev-parse --is-inside-work-tree > /dev/null 2>&1 || exit 0

# Repositórios companheiros (chave companion do risk.conf, companions.mjs): antes do projeto, este mesmo hook roda em
# cada um, com o risk.conf dele, só com o gate de verificação (WSTACK_COMPANION=1: o aprendizado mora no projeto).
# Companheiro vermelho bloqueia o encerramento, com o nome dele no motivo. A mensagem de sistema de um companheiro que
# encerrou bem (exceção consumida, verificação pendente) vai para o stderr, porque o hook só pode emitir uma.
if [ -z "${WSTACK_COMPANION:-}" ] && command -v node > /dev/null; then
  while IFS= read -r comp; do
    [ -n "$comp" ] || continue
    cout=$(printf '%s' "$input" | CLAUDE_PROJECT_DIR=$comp WSTACK_COMPANION=1 bash "$0" 2> "${TMPDIR:-/tmp}/wstack-comp-err.$$"); crc=$?
    cerr=$(cat "${TMPDIR:-/tmp}/wstack-comp-err.$$" 2> /dev/null); rm -f "${TMPDIR:-/tmp}/wstack-comp-err.$$"
    if [ "$crc" = 2 ]; then
      { echo "Repositório companheiro $(basename "$comp") ($comp):"; printf '%s\n' "$cerr"; } >&2
      exit 2
    fi
    [ -z "$cout" ] || echo "verify-on-stop, companheiro $(basename "$comp"): $cout" >&2
  done < <(CLAUDE_PROJECT_DIR=$PWD node "$(dirname "$0")/companions.mjs" 2> /dev/null)
fi

conf() { sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" .claude/risk.conf 2> /dev/null | tr -d '\r' | tail -1; }
SOLUTION=$(conf verify_solution)
BUILD_CMD=$(conf verify_build)
LINT_CMD=$(conf verify_lint)
TEST_CMD=$(conf verify_test)

# destinos dos documentos (doc-paths.mjs, chaves doc_* do risk.conf); sem o node, os padrões
DOC_decisions=docs/decisions.md DOC_gotchas=docs/gotchas.md DOC_gotchas_dir=docs/gotchas
DOC_calibration=docs/review-calibration.md DOC_rubric=docs/review-rubric.md DOC_state=
while IFS='=' read -r k v; do
  case "$k" in decisions | gotchas | gotchas_dir | calibration | rubric | state) printf -v "DOC_$k" '%s' "$v" ;; esac
done < <(node "$(dirname "$0")/doc-paths.mjs" 2> /dev/null)
LEARN_FILE=$DOC_calibration
# onde a escada de aprendizado da skill lead grava: núcleo e arquivos de área dos gotchas, complemento da rubrica,
# decisões e, com doc_state, a pendência versionada; nada disso conta como código no gate de verificação
LEARN_PATHS=("$LEARN_FILE" "$DOC_gotchas" "$DOC_gotchas_dir" "$DOC_rubric" "docs/patterns.md" "$DOC_decisions" ".claude/agent-memory" ".claude/SESSION.md")
[ -z "$DOC_state" ] || LEARN_PATHS+=("$DOC_state")
# no companheiro, o gate de aprendizado não roda: o Registro da tarefa é o do projeto
[ -z "${WSTACK_COMPANION:-}" ] || LEARN_FILE=".claude/.sem-aprendizado-no-companheiro"

BLOCKED=".claude/verify-blocked.md"
# Marcador de verificação pendente (um por sessão, .claude/.session/unverified-<sessão>): o Stop grava ao liberar um
# encerramento pela exceção, e o push-guard recusa o push enquanto existir qualquer um. Só sai quando o build e os
# testes rodaram de verdade e passaram (verified=1), sobre a árvore limpa (o verificado é o HEAD, que é o que o push
# leva, e não um conserto ainda sem commit), cobrindo o HEAD gravado nele (ancestral do HEAD atual). Árvore limpa sem
# verificação, carimbo antigo ou falta de comandos de verificação não contam como verde.
exception_used=0
verified=0
clear_unverified() {
  [ "$verified" -eq 1 ] && [ "$exception_used" -eq 0 ] && [ -f "$UNVERIFIED" ] || return 0
  [ -z "$(git status --porcelain "${CODE[@]}")" ] || return 0
  # sem a linha head: (repositório sem commit na hora da exceção), vale o verde sobre a árvore limpa, já conferido acima
  local mh; mh=$(sed -n 's/^head: //p' "$UNVERIFIED" | head -1)
  if [ -z "$mh" ] || git merge-base --is-ancestor "$mh" HEAD 2> /dev/null; then rm -f "$UNVERIFIED"; return 0; fi
  # verde, mas o HEAD da exceção saiu do histórico (amend, rebase, reset): o marcador fica preso e só o desenvolvedor o
  # tira; dizer como, em vez de deixar o push recusado sem explicação
  printf '{"systemMessage": "⚠ Build e testes passaram, mas o commit da exceção (%s) não está no histórico do HEAD (amend, rebase ou reset): a verificação pendente de %s não sai sozinha e o push de branch segue recusado. Para liberar, o desenvolvedor roda fora do agente, na raiz do projeto: rm -f %s"}\n' "$(printf '%s' "$mh" | tr -cd '0-9a-f' | cut -c1-12)" "$UNVERIFIED" "$UNVERIFIED"
}
trap 'rc=$?; [ "$rc" -eq 0 ] && clear_unverified' EXIT
STAMP=".claude/.verify-ok"
CODE=(-- .)
for p in "${LEARN_PATHS[@]}"; do CODE+=(":(exclude)$p"); done
# estado dos hooks (HEAD do início da sessão, marcador de verificação pendente, carimbo) nunca é código, mesmo sem o
# .gitignore: o carimbo não rastreado deixaria a árvore sempre suja e o marcador nunca sairia
CODE+=(":(exclude).claude/.session" ":(exclude)$STAMP")
# no gate de aprendizado, commit só de documentação (o plano da tarefa, por exemplo) não é commit de código: o Registro
# é cobrado depois do primeiro commit que muda outra coisa
LCODE=("${CODE[@]}" ":(exclude)*.md" ":(exclude)docs")

sid=$(printf '%s' "$input" | sed -n 's/.*"session_id"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')
# o id vira caminho de arquivo (.claude/.session/<id>.base): fora do alfabeto fechado, conta como ausente
raw_sid=$sid
[[ $sid =~ ^[A-Za-z0-9_-]+$ ]] || sid=""
UNVERIFIED=".claude/.session/unverified-${sid:-sem-sessao}"

# Telemetria do workflow: só se .claude/telemetry existir; nunca falha o hook nem grava conteúdo.
emit() {
  [ -d .claude/telemetry ] && [ -n "$sid" ] || return 0
  mkdir -p .claude/telemetry/sessions 2> /dev/null
  printf '{"schema_version":1,"timestamp":"%s","session_id":"%s","event":"%s"}\n' \
    "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$sid" "$1" >> ".claude/telemetry/sessions/$sid.jsonl" 2> /dev/null || true
}

# Saída pela exceção registrada em $BLOCKED: encerra o turno com o motivo visível ao desenvolvedor (systemMessage).
# O motivo vai cortado em 300 bytes sem partir caractere UTF-8 (o JSON precisa ser válido) e sem caractere de controle,
# aspas nem barra invertida. Sem node: a exceção existe justamente para o ambiente quebrado.
# A exceção vale só para a sessão que a gravou: o arquivo precisa da linha "sessão: <session_id>" (sem session_id na
# entrada, "head: <SHA do HEAD>"). Arquivo esquecido de outra sessão não desliga os gates das seguintes: é ignorado,
# com aviso. Ela vale para um encerramento só (blocked_exit apaga o arquivo), e gravá-la pede aprovação do
# desenvolvedor (write-guard na ferramenta de escrita, path-guard no Bash fora da nuvem).
if [ -n "$sid" ]; then exception_key="sessão: $sid"; else exception_key="head: $(git rev-parse --verify -q HEAD)"; fi
blocked_valid() {
  [ -f "$BLOCKED" ] || return 1
  if grep -qxF "$exception_key" "$BLOCKED"; then return 0; fi
  emit verification_exception_stale
  echo "Aviso: $BLOCKED é de outra sessão (falta a linha '$exception_key') e foi ignorado; os gates rodam normalmente." >&2
  return 1
}
blocked_exit() { # blocked_exit <o que ficou sem verificar>
  emit verification_exception
  local reason full partial
  full=$(grep -vxF "$exception_key" "$BLOCKED" | tr '\n\r\t"\\' '     ' | LC_ALL=C tr -d '\000-\037')
  reason=$(printf '%s' "$full" | head -c 300)
  # truncado: o último caractere pode ter ficado partido; tira a sequência UTF-8 do fim (no máximo um caractere)
  if [ "$reason" != "$full" ]; then
    partial=$(printf '[\300-\377][\200-\277]*$')
    reason=$(printf '%s' "$reason" | LC_ALL=C sed "s/$partial//")
  fi
  # uso único: a exceção libera este encerramento e sai; o próximo Stop, e o código editado depois, voltam aos gates.
  # O marcador segura o push (push-guard) até um Stop desta sessão com build e testes verdes sobre a árvore limpa: a
  # garantia fica no que sai da máquina.
  mkdir -p .claude/.session
  printf '%s (sessão %s)\nhead: %s\n' "$1" "${sid:-?}" "$(git rev-parse --verify -q HEAD)" > "$UNVERIFIED"
  exception_used=1
  rm -f "$BLOCKED"
  printf '{"systemMessage": "⚠ Turno encerrado sem %s, por exceção aprovada (consumida). Motivo registrado: %s"}\n' "$1" "$reason"
  exit 0
}

# Gate 1: aprendizado registrado depois do último commit de código da sessão.
# Sem session_id não há como achar o HEAD do início da sessão: com o arquivo de calibração (gate adotado), bloqueia em
# vez de pular o gate inteiro. O Claude Code sempre manda o campo; vazio é entrada quebrada.
if [ -z "$sid" ] && [ -f "$LEARN_FILE" ]; then
  blocked_valid && blocked_exit 'verificar o aprendizado (entrada sem session_id)'
  if [ -n "$raw_sid" ]; then
    echo "Não consegui verificar o aprendizado: o session_id da entrada do Stop está fora do formato esperado ([A-Za-z0-9_-]), então não dá para achar o início da sessão." >&2
  else
    echo "Não consegui verificar o aprendizado: a entrada do Stop não traz session_id, então não dá para achar o início da sessão." >&2
  fi
  echo "É problema do ambiente: peça ao desenvolvedor para aprovar a exceção em $BLOCKED (o motivo e a linha '$exception_key'); a gravação pede aprovação dele e vale para um encerramento só." >&2
  exit 2
fi
base_file=".claude/.session/$sid.base"
# Formato da linha de Registro. A mensagem do gate traz o formato e os valores que a transcrição dá (pedidos de hook e
# skills carregadas), para que a sessão escreva a linha sem depender de texto de skill: com o plugin sem skills, a
# sessão que recebia "como manda o fechamento.md" procurava o arquivo no disco (eval/ablation, 2026-12-07).
LEVELS='TRIVIAL|SIMPLES|COMPLEXA|CRITICA|interrompida|investigação'
REGISTRO_FMT="AAAA-MM-DD — <tarefa em poucas palavras> — <${LEVELS}> — achados: C confirmados, R refutados, X recusados, E escaparam — aprendizado: nenhum | aceitas N (<destino>), rejeitadas N, backlog N — pedidos: N (hooks) — princípios: <skills que mudaram uma decisão, separadas por vírgula | nenhum> (carregadas: N)"
scripts="$(cd "$(dirname "$0")/.." && pwd)/scripts"
# caminho da transcrição na entrada do Stop; vazio quando ausente; código diferente de 0 quando node falha ou não é JSON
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
# Com subagente em segundo plano rodando (background_tasks da entrada do Stop: o Claude Code lista cada tarefa com type e
# status, e o prove-subagent-events.sh confere isso), o fim de turno é espera por ele, não entrega: o gate de aprendizado
# fica para o Stop depois que ele termina. Campo ausente, ilegível ou node indisponível conta como nenhum, e o gate roda.
bg_running=$(printf '%s' "$input" | node -e 'let d="";process.stdin.on("data",c=>d+=c).on("end",()=>{let n=0;try{const t=JSON.parse(d)?.background_tasks;if(Array.isArray(t))n=t.filter(x=>x?.type==="subagent"&&x?.status==="running").length}catch{}process.stdout.write(String(n))})' 2> /dev/null)
[[ $bg_running =~ ^[0-9]+$ ]] || bg_running=0
[ "$bg_running" -eq 0 ] || emit learning_deferred_subagent
# Sem o HEAD do início da sessão (o SessionStart não gravou), não dá para saber se houve commit de código nesta sessão:
# aviso e telemetria, não bloqueio, porque o caso vem de sessão aberta antes do plugin ou de hook que falhou.
if [ -n "$sid" ] && [ ! -f "$base_file" ] && [ -f "$LEARN_FILE" ]; then
  emit learning_unverified
  echo "Aviso: sem $base_file (HEAD do início da sessão), o gate de aprendizado não foi conferido nesta sessão." >&2
fi
if [ -n "$sid" ] && [ -f "$base_file" ] && [ -f "$LEARN_FILE" ] && [ "$bg_running" -eq 0 ]; then
  base=$(cat "$base_file")
  if git cat-file -e "$base^{commit}" 2> /dev/null && [ "$(git rev-list --count "$base"..HEAD "${LCODE[@]}")" -gt 0 ]; then
    learned=0
    git diff --quiet HEAD -- "$LEARN_FILE" 2> /dev/null || learned=1
    [ -n "$(git ls-files --others --exclude-standard -- "$LEARN_FILE")" ] && learned=1
    last=$(git log -1 --format=%H "$base"..HEAD -- "$LEARN_FILE")
    if [ -n "$last" ] && [ "$(git rev-list --count "$last"..HEAD "${LCODE[@]}")" -eq 0 ]; then
      learned=1
    fi
    if [ "$learned" -eq 0 ]; then
      emit learning_blocked
      {
        echo "Aprendizado não registrado: há commit de código nesta sessão depois do último registro em $LEARN_FILE."
        echo "Acrescente a linha da tarefa, mesmo sem aprendizado, e tente encerrar de novo."
        registro_hint
        echo "Se esses commits não são desta sessão (troca de branch, commit manual), peça ao desenvolvedor para regravar $base_file com o HEAD atual."
      } >&2
      exit 2
    fi
    # A linha de Registro precisa do campo "princípios:", que o principles.mjs produz no fechamento (fechamento.md da
    # skill lead): linha sem ele é Registro escrito sem a conferência. Vale para as linhas acrescentadas desde o início
    # da sessão, commitadas ou não; arquivo de calibração novo, ainda fora do git, conta inteiro.
    if [ -n "$(git ls-files --others --exclude-standard -- "$LEARN_FILE")" ]; then
      added=$(cat "$LEARN_FILE")
    else
      added=$(git diff "$base" -- "$LEARN_FILE" | sed -n 's/^+//p')
    fi
    if ! grep -q 'princípios:' <<< "$added"; then
      emit learning_blocked
      {
        echo "Registro sem o campo princípios: a linha desta tarefa em $LEARN_FILE não traz '— princípios: ...'."
        registro_hint
      } >&2
      exit 2
    fi
    # O conteúdo do campo, conferido contra a transcrição da sessão (transcript_path da entrada do Stop; os subagentes
    # ficam em <sessão>/subagents): cada skill de "princípios:" precisa ter sido carregada (principles.mjs --cited), e
    # "pedidos:" não pode ser menor que os pedidos de hook da transcrição (permission-asks.mjs). Menor, e não diferente:
    # a transcrição pode estar atrasada em relação ao turno atual, o que só diminui a contagem.
    # Falha fechada: script que não roda, ou sai com código inesperado, e caminho que não dá para ler bloqueiam com "não
    # consegui verificar". Só a transcrição ausente (entrada sem transcript_path, arquivo que não existe) fica como aviso,
    # porque bloquear ali travaria sessões legítimas; nesse caso vale só a presença do campo, conferida acima.
    unverified() { # unverified <o que> <detalhe>: bloqueia por não conseguir conferir; a exceção registrada libera
      blocked_valid && blocked_exit "conferir o campo $1 do Registro"
      emit learning_blocked
      {
        echo "Não consegui verificar o campo $1 da linha de Registro contra a transcrição da sessão: $2"
        echo "Corrija a causa (node, o script do plugin, a transcrição) e tente encerrar de novo. Se for do ambiente e não"
        echo "der para corrigir agora, peça ao desenvolvedor para aprovar a exceção em $BLOCKED (o motivo e a linha"
        echo "'$exception_key'); a gravação pede aprovação dele e vale para um encerramento só."
      } >&2
      exit 2
    }
    # Ler o caminho é parte da conferência: node ausente ou entrada que não é JSON bloqueia (sai diferente de 0); só a
    # entrada válida sem transcript_path, ou o arquivo que não existe, vira aviso.
    # stdout é só o caminho; o stderr vai para outro arquivo (aviso do node na saída viraria caminho falso)
    node_err=$(mktemp)
    transcript=$(transcript_path 2> "$node_err"); rc=$?
    node_msg=$(tail -1 "$node_err"); rm -f "$node_err"
    [ "$rc" -eq 0 ] || unverified 'princípios: e pedidos:' "não consegui ler transcript_path da entrada do Stop (node saiu com código $rc: node ausente ou entrada que não é JSON${node_msg:+; $node_msg})"
    if [ -z "$transcript" ] || [ ! -f "$transcript" ]; then
      emit registry_unverified
      echo "Aviso: transcrição da sessão indisponível (${transcript:-sem transcript_path}); os campos princípios: e pedidos: foram conferidos só pela presença." >&2
    else
      subdir="${transcript%.jsonl}/subagents"
      sub=(); [ -d "$subdir" ] && sub=("$subdir")
      line=$(grep 'princípios:' <<< "$added" | tail -1)
      cited=$(sed -e 's/.*princípios:[[:space:]]*//' -e 's/[[:space:]]*(.*//' -e 's/[[:space:]]*—.*//' <<< "$line")
      out=$(node "$scripts/principles.mjs" "$transcript" ${sub[@]+"${sub[@]}"} --cited "$cited" 2>&1); rc=$?
      case "$rc" in
        0) ;;
        3)
          emit learning_blocked
          {
            echo "O campo princípios: da linha de Registro não confere com a transcrição da sessão:"
            grep -E '^(NÃO CARREGADA|CAMPO AUSENTE)' <<< "$out" || tail -3 <<< "$out"
            echo "Cite só skill carregada nesta sessão (ou 'nenhum'), na forma que o principles.mjs devolve; não carregue a skill agora só para citá-la."
          } >&2
          exit 2 ;;
        *) unverified 'princípios:' "principles.mjs saiu com código $rc: $(tail -1 <<< "$out")" ;;
      esac
      registered=$(grep -o 'pedidos:[[:space:]]*[0-9]\+' <<< "$line" | grep -o '[0-9]\+' | tail -1)
      # conta até a última edição do arquivo de calibração (a gravação da linha): o commit e o push que a publicam, e que
      # podem pedir aprovação, não reabrem o gate
      out=$(node "$scripts/permission-asks.mjs" "$transcript" ${sub[@]+"${sub[@]}"} --until-edit "$LEARN_FILE" 2>&1); rc=$?
      asks=$(sed -n '1s/^pedidos: \([0-9]\+\).*/\1/p' <<< "$out")
      [ "$rc" -eq 0 ] && [ -n "$asks" ] || unverified 'pedidos:' "permission-asks.mjs saiu com código $rc: $(tail -1 <<< "$out")"
      if [ -z "$registered" ] || [ "$registered" -lt "$asks" ]; then
        emit learning_blocked
        {
          echo "O campo pedidos: da linha de Registro está ausente ou abaixo da transcrição: registrado '${registered:-ausente}', a transcrição tem $asks pedido(s) de hook."
          echo "Corrija a linha para '— pedidos: $asks (hooks)', na mesma linha de princípios: (a última linha acrescentada com ele)."
        } >&2
        exit 2
      fi
    fi
    # por último, o formato da linha nova (os campos já conferidos acima acusam primeiro): data, nível e os campos na ordem
    fmt="^(- )?[0-9]{4}-[0-9]{2}-[0-9]{2} — .+ — (${LEVELS})( — .*)? — achados: .+ — aprendizado: .+ — pedidos: [0-9]+.* — princípios: .+"
    if ! grep 'princípios:' <<< "$added" | tail -1 | grep -qE "$fmt"; then
      emit learning_blocked
      {
        echo "A linha de Registro desta tarefa em $LEARN_FILE está fora do formato:"
        echo "  $(grep 'princípios:' <<< "$added" | tail -1)"
        registro_hint
      } >&2
      exit 2
    fi
  fi
fi

# Exceção de verificação (só depois do gate de aprendizado: ela dispensa build e testes, não o registro).
blocked_valid && blocked_exit 'verificação verde'

# Gate 2: build, formato e testes no working tree atual, ignorando mudanças só em arquivos de aprendizado.
# Árvore limpa dispensa a verificação, salvo com verificação pendente desta sessão: aí ela roda no que está commitado
[ -z "$(git status --porcelain "${CODE[@]}")" ] && [ ! -f "$UNVERIFIED" ] && exit 0

# Saída sem verificar com o marcador desta sessão: o push continua recusado, e o desenvolvedor vê por quê.
pending_exit() { # pending_exit <motivo, sem aspas nem barra invertida>
  [ -f "$UNVERIFIED" ] && printf '{"systemMessage": "⚠ Verificação pendente desta sessão (%s) continua: %s. O push de branch segue recusado. Para liberar sem nova verificação, o desenvolvedor roda fora do agente, na raiz do projeto: rm -f %s"}\n' "$UNVERIFIED" "$1" "$UNVERIFIED"
  exit 0
}

# Sem os comandos no risk.conf, ou enquanto o arquivo do projeto não existir, não há o que verificar.
[ -n "$SOLUTION" ] && [ -n "$BUILD_CMD" ] && [ -n "$TEST_CMD" ] || pending_exit 'o risk.conf não tem verify_solution, verify_build e verify_test, e sem eles não há verificação que a libere'
[ -f "$SOLUTION" ] || pending_exit 'o arquivo de verify_solution do risk.conf não existe, e sem ele não há verificação que a libere'

# Impressão digital do working tree (diff e conteúdo dos não rastreados), calculada pelo próprio git: sha1sum e xargs -r
# não existem no macOS padrão. Vazia é falha no cálculo: roda a verificação e não grava carimbo, em vez de casar com
# um carimbo vazio e pular build e testes.
untracked=$(git ls-files --others --exclude-standard "${CODE[@]}")
fingerprint=$( { git diff HEAD "${CODE[@]}" 2> /dev/null; printf '%s\n' "$untracked"
  [ -z "$untracked" ] || printf '%s\n' "$untracked" | git hash-object --stdin-paths; } | git hash-object --stdin 2> /dev/null )
# O carimbo é do diff contra o HEAD: com verificação pendente ele não prova nada (outro HEAD dá o mesmo diff)
if [ -n "$fingerprint" ] && [ ! -f "$UNVERIFIED" ] && [ -f "$STAMP" ] && [ "$(cat "$STAMP")" = "$fingerprint" ]; then
  exit 0
fi

log=$(mktemp)
if ! { bash -c "$BUILD_CMD" && { [ -z "$LINT_CMD" ] || bash -c "$LINT_CMD"; } && bash -c "$TEST_CMD"; } > "$log" 2>&1; then
  emit verification_failed
  {
    echo "Verificação falhou: a stop condition não foi atingida. Corrija e tente encerrar de novo."
    echo "Se a falha for preexistente ou um bloqueio real que você não consegue resolver, reporte ao desenvolvedor e peça a aprovação da exceção em $BLOCKED (o motivo e a linha '$exception_key'); a gravação pede aprovação dele e vale para um encerramento só."
    echo "--- últimas linhas ---"
    tail -n 60 "$log"
  } >&2
  rm -f "$log"
  exit 2
fi

rm -f "$log"
[ -z "$fingerprint" ] || echo "$fingerprint" > "$STAMP"
verified=1
emit verification_passed
[ -z "$(git status --porcelain "${CODE[@]}")" ] || pending_exit 'build e testes passaram, mas com mudança sem commit; o push leva o HEAD, então commite e encerre de novo'
exit 0
