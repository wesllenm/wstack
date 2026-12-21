# Migração do harness para o plugin

Inventário da unidade 2.1: para onde vai cada arquivo do harness genérico (121 arquivos). As unidades 2.2 a 2.4 fizeram
a mudança (ver o Estado de cada uma) e esta tabela é a lista de conferência delas.

Destinos:
- **plugin:** vai para `plugin/<pasta>/` e é igual em todo projeto. Hooks entram em `plugin/hooks/hooks.json`; scripts
  são chamados pelo caminho do plugin e aprovados pelo hook aprovador (`docs/decisions.md`, 2026-11-24, scripts no
  plugin).
- **modelo do projeto:** vira modelo em `plugin/templates/`, e o `/wstack:bootstrap` gera a cópia no projeto, que o
  projeto mantém.
- **depois da 0.1.0:** modelo do projeto que fica fora da 2.4 (`docs/decisions.md`, 2026-11-24, destinos do
  inventário).
- **docs do wstack:** documento deste repositório, fora do plugin.
- **fora:** não vai para o wstack.

Classe: `mirror` (o arquivo é igual em todo projeto), `template` (versão genérica de um arquivo que cada projeto
preenche) ou `seed` (o projeto cria e mantém).

## Estado da 2.2

Feita (versão 0.0.4). Hooks em `plugin/hooks/` (ligados em `hooks.json`), scripts em `plugin/scripts/`, setup da
nuvem em `plugin/cloud/`, testes e provas em `plugin/tests/` (CI em `.github/workflows/ci.yml`), matriz de garantias em
`docs/harness-capabilities.md`. Diferenças em relação à tabela abaixo:
- `dotnet-allow.sh` não entrou no `hooks.json` na 2.2: o path-guard importa o `.mjs` quando o `risk.conf` declara
  `allow_module = dotnet`. Entrou na 0.0.40 (ver Depois da 2.4).
- O `cloud/setup.sh` ainda não instala o plugin: a instalação depende da versão fixada pelo projeto, que é da 2.4.
- As chaves do `verify-on-stop` ficaram `verify_solution`, `verify_build`, `verify_lint` e `verify_test`.
- Até a 2.4 criar os modelos, os testes usam fixtures em `plugin/tests/fixtures/` no lugar deles (`risk.conf`,
  `settings.json` com as regras de Edit, `hosts.conf`). Dois casos ficam fracos até a troca: "regra de .gitignore no
  allow" (`test-hook-commands.sh`) passa trivialmente, porque a fixture não tem `allow`; e a classificação de
  `.claude/cloud/` como CRITICA (`test-cloud-setup.sh`) usa uma fixture que já declara esse `critical`. A 2.4 troca as
  fixtures pelos modelos.
- O write-guard recusa a pasta do plugin carregado, salvo quando ela fica dentro do projeto: rodando o plugin direto
  do checkout do wstack, o próprio código-fonte é editável, e o script-allow só aprova com `plugin/` igual à
  `origin/main` (`docs/decisions.md`, edição do plugin no próprio wstack).
- Novo, sem arquivo de origem: `script-allow` (hook aprovador) e os testes `test-risk-conf`, `test-script-allow`,
  `test-verify-on-stop` e `test-plugin-paths`.
- As provas `prove-*.sh` foram adaptadas, mas não rodaram (custam modelo).

## Estado da 2.3

Feita (versão 0.0.10). Skills em `plugin/skills/` (`/wstack:<nome>`) e agentes em `plugin/agents/`, copiados da origem
num commit sem mudança e adaptados nos seguintes; conferência estática em `plugin/tests/test-skills-agents.sh`.
Diferenças em relação às tabelas abaixo:
- Vieram também os 14 `reference/*.md` das skills `performance`, `query-plan` e `review-rubric` (55 arquivos ao todo).
  Ficaram fora a `verify-<app>` (2.4) e as quatro skills do produto de origem (`agent-stage-contract`, `dapr-workflow`,
  `demand-lifecycle`, `source-adapters`), que não são do harness.
- Os comandos de script usam `${CLAUDE_PLUGIN_ROOT}/scripts/`, com o interpretador que o `script-allow` aceita; a skill
  lead tem a seção "Scripts do plugin". Os `reference/*.md` são lidos pelo Read, onde a variável não é trocada: citam o
  script pelo nome.
- Agentes chamados e listados em `Agent(...)` como `wstack:<nome>`, e skills carregadas como `wstack:<nome>`; `skills:`
  do frontmatter fica no nome curto (sonda 3, B e C).
- Sem `memory:` (`docs/decisions.md`, agentes do plugin sem `memory:`): `review-agent`, `review-simplicity` e
  `review-verifier` devolvem uma linha `aprendizado:`, que o lead grava em `docs/gotchas/`; o verificador não tem Write,
  então nem podia gravar arquivo. `TodoWrite` virou `TaskCreate`, `TaskUpdate` e `TaskList`.
- `mcpServers` saiu dos agentes de banco (agente de plugin ignora o campo, pela documentação de subagentes), e o
  `tools:` passou de `mcp__database`, que não casa ferramenta nenhuma, para `mcp__database__*`. O servidor vem da
  configuração de MCP do projeto (depois da 0.1.0).
- A `review-rubric` é do plugin; o que é de cada repositório (Sempre verificar, Não reportar e Projeto) vai para
  `docs/review-rubric.md` do projeto, modelo da 2.4 (`docs/decisions.md`, complemento da rubrica no projeto). Mudança em
  skill, agente ou hook do plugin vira proposta no wstack, não edição no projeto.
- O `worktree.baseRef` virou decisão do wstack; a skill lead não cita mais o arquivo de gotchas da origem.
- Os nomes e fatos do projeto de origem saíram; as referências de stack ficaram como módulos, com exemplos genéricos.
- Saíram as peças da sonda 3 (agentes e skills `sonda-*`).
- Não conferido no Claude Code real: uma sessão com `"agent": "wstack:lead"` (é da 2.4, com o `settings.json` modelo)
  delegando aos agentes reais.

## Estado da 2.4

Feita (versão 0.0.11). Modelos do projeto em `plugin/templates/` (a pasta espelha o destino no projeto), copiados por
`plugin/scripts/bootstrap.sh` e preenchidos pela skill `/wstack:bootstrap`; testes em `test-bootstrap.sh` e
`test-inert.sh`. Decisões em `docs/decisions.md` (2026-11-25: plugin inerte sem risk.conf, versão fixada por tag,
modelos e bootstrap determinístico). Diferenças em relação às tabelas abaixo:
- Entraram como modelo, sem estar no inventário: `.claude/project.md` e `.claude/architecture.md` (a skill lead e o
  planner os citam), `docs/gotchas.md` (o `CLAUDE.md` o importa) e `docs/decisions.md`.
- `settings.json`: `agent` `wstack:lead`, marketplace fixado por `ref` e `enabledPlugins`; saíram as regras de
  `.claude/scripts/` e as de stack (a skill põe as da stack do projeto); `TodoWrite` virou `TaskCreate`, `TaskUpdate`
  e `TaskList`. As regras de `Edit` são as da fixture da 2.2, que o `test-path-guard.sh` confere contra o hook.
- `risk.conf`: chaves `verify_*`; o `critical` de `.claude/hooks`, `.claude/scripts` e da rubrica antiga virou
  `.github/workflows/*` e `docs/review-rubric.md`; as `review_rule` apontam para checklist do projeto (follow-up para
  citar os do plugin). A linha `default_branch = main` é literal (os testes copiam o modelo); o script troca pela
  branch detectada.
- `hosts.conf` ganhou a stack `wstack` (`github.com`, de onde o `claude plugin` clona o marketplace).
- A `verify-<app>` é esqueleto em `templates/verify-app/`, criada só com `--app`; a receita e a prova são da skill.
- As fixtures `risk.conf`, `settings.json` e `hosts.conf` saíram; os testes leem os modelos. Os dois casos fracos da
  2.2 deixaram de ser triviais: o modelo tem `allow`, e a classificação de `.claude/cloud/` vem do `risk.conf` modelo.
- O `setup.sh` instala o plugin na ref do `.claude/settings.json` do projeto e o `--check` acusa versão diferente.
- O gate de aprendizado do Stop passou a contar `docs/gotchas/` e `docs/review-rubric.md` como aprendizado.
- Não conferido no Claude Code real: uma sessão num projeto que passou pelo bootstrap, com `"agent": "wstack:lead"`
  delegando aos agentes; e a tag `v0.0.11`, que só existe depois do merge (publicada depois, no commit do merge).

## Depois da 2.4

- 0.0.12: o projeto nasce na nuvem. No projeto que ainda não cita o plugin, o `setup.sh` instala a maior tag
  `v<versão>` publicada, e o `session-start` do projeto sem `risk.conf` indica o `/wstack:bootstrap`
  (`docs/decisions.md`, plugin antes do bootstrap na nuvem). Antes disso, adotar exigia um passo no Claude Code local.
- 0.0.13: a skill lead vira núcleo com leitura sob demanda (`reference/`) e playbooks por tipo de tarefa; entram as
  skills `correct`, `how`, `why` e `unslop`, a revisão por outro fornecedor (`interrogate.mjs`), a arena de design e os
  princípios citados no relatório (`principles.mjs`).
- 0.0.14: o núcleo da skill lead cai de 6.926 para 4.939 palavras (`pipeline.md` e `fechamento.md` novos); o `Stop`
  exige o campo `princípios:` na linha de Registro; o bootstrap pergunta se o projeto liga a revisão por outro
  fornecedor; `interrogate.mjs` e `principles.mjs` passam a aceitar o texto de modelo com acentos,
  prosa e pontuação, e a chamada que falhou.
- 0.0.15: o `Stop` confere os campos `princípios:` e `pedidos:` da linha de Registro contra a transcrição da sessão
  (`principles.mjs --cited` e `permission-asks.mjs`); o `interrogate.mjs` grava `falhou: ...` e sai 4 quando nenhum
  modelo responde, e na CRITICA isso segura o commit.
- 0.0.16: a conferência do Registro no `Stop` falha fechada: script de conferência que não roda ou sai com código
  inesperado bloqueia ("não consegui verificar"), e só a transcrição ausente fica como aviso; o `principles.mjs` não
  conta Skill ou Read sem resultado na transcrição.
- 0.0.17: no `Stop`, não conseguir ler o `transcript_path` (node ausente, entrada que não é JSON) bloqueia em vez de
  cair no aviso; a chamada dos scripts de conferência funciona no bash 3.2 do macOS.
- 0.0.18: o `Stop` deixa de pular a verificação por falta de ferramenta: a impressão digital vem do `git hash-object`
  (sem `sha1sum` nem `xargs` GNU, que o macOS padrão não tem), aviso do node não vira caminho de transcrição, e entrada
  sem `session_id` bloqueia o gate de aprendizado.
- 0.0.19: no `Stop`, o `.claude/verify-blocked.md` libera o que o ambiente impediu de conferir (sem `session_id`,
  script ou node quebrados), com o motivo visível ao desenvolvedor; divergência de conteúdo no Registro continua
  bloqueando. Sem o HEAD do início da sessão, o gate de aprendizado avisa.
- 0.0.20: o `.claude/verify-blocked.md` só vale para a sessão que o gravou (linha `sessão: <id>`, ou `head: <SHA>` sem
  `session_id`); arquivo de outra sessão é ignorado com aviso, e o `SessionStart` avisa quando ele existe. O
  `session_id` só é aceito em `[A-Za-z0-9_-]`.
- 0.0.21: só o desenvolvedor cria a exceção de verificação: gravar `.claude/verify-blocked.md` pede aprovação
  (`write-guard` na ferramenta, também na nuvem; `path-guard` no Bash fora dela), e ela vale para um encerramento,
  porque o `Stop` a apaga ao usar.
- 0.0.22: turno encerrado pela exceção de verificação segura o push: o `Stop` grava `.claude/.session/unverified`, e o
  `push-guard` recusa o push de branch até um encerramento com todos os gates verdes (o checkpoint `wip/` segue).
- 0.0.23: o marcador de verificação pendente só sai quando o build e os testes rodaram e passaram cobrindo o HEAD
  gravado nele (árvore limpa não conta; com o marcador, o build roda sobre o commitado). Um marcador por sessão
  (`unverified-<sessão>`), e qualquer um segura o push; o `SessionStart` avisa do de outra sessão. Gravar em
  `.claude/.session/` é recusado pelo `write-guard` e pelo `path-guard`, também na nuvem, onde o `path-guard` recusa
  ainda comando que cita `.claude/verify-blocked.md`.
- 0.0.24: todo o estado dos hooks fica fora do alcance do agente, também na nuvem: o `path-guard` recusa comando que
  cita `.claude/.session/` (o `checkpoint-ok` incluído) ou `.claude/.verify-ok`, e o `write-guard` recusa gravá-los.
  O marcador de verificação pendente só sai com a árvore limpa (verde com conserto sem commit o mantém e pede o
  commit), e saída sem verificação com o marcador avisa que o push segue recusado. Mensagem de commit que cite esses
  caminhos vai por arquivo (`git commit -F`).
- 0.0.25: marcador de verificação preso (commit da exceção reescrito por amend ou rebase, sessão encerrada, formato
  antigo) diz como destravar: a recusa do `push-guard`, o aviso do `SessionStart` e o `systemMessage` do `Stop` trazem
  o `rm -f` dos marcadores, para o desenvolvedor rodar fora do agente.
- 0.0.26: o `rm -f` da recusa só lista nomes no formato que o `Stop` grava (arquivo `unverified*` com outro nome segura
  o push e é avisado); o aviso do `Stop` com o `risk.conf` incompleto traz o comando; sem `CLAUDE_PROJECT_DIR` e fora
  de repositório git, o `push-guard` recusa o push.
- 0.0.27: revisão com prova por execução, lacuna de lente e comentário de restrição (lote 1 do pstack). Candidato
  bloqueante ou importante de comportamento leva `prova: <comando> → <saída esperada>`; sem ela, o
  `check-findings.mjs` o marca `situação: a confirmar`, e o `review-verifier` roda a prova antes de confirmar. Cada
  lente termina com `status: achados | sem achados | falhou: <motivo>`, e o `check-findings.mjs` recebe um arquivo por
  lente: sem status é lacuna (código 4), nunca `sem achados`. O `diff-smells.mjs` separa o comentário de restrição
  (`RESTRICAO`). Lista de candidatos sem linha de status, que antes passava, agora sai 4.
- 0.0.28: verificação (lote 2 do pstack). O modelo da `verify-<app>` ganha as seções Regras e Manutenção
  (`/verify-<app> manutenção`) e o modelo das quatro seções de cada feature; o aviso do `map-staleness.mjs` cita o
  comando e o commit de partida. Skill nova `blast-radius`, no plano de CRITICA e de COMPLEXA com contrato público,
  migration ou mensageria. Os Degraus de prova da `review-rubric` viram a escada de evidência, com os rótulos medida,
  inferida e palpite no relatório. Projeto que já tem a `verify-<app>` copia as seções novas à mão: o bootstrap não
  sobrescreve o que existe.
- 0.0.29: aprendizado (lote 3 do pstack). **Exige ação no projeto:** `allow_module`, `review_exclude` e `smell_exclude`
  só valem com `| vence: AAAA-MM-DD | motivo: <texto>`; sem isso são ignorados (as formas do dotnet voltam a pedir, o
  arquivo excluído volta à revisão e ao `diff-smells`) e o `SessionStart` avisa a linha. Acrescentar a validade às
  linhas do `.claude/risk.conf` (a edição pede aprovação). Também: `/correct historico`; seção Regras e garantias no
  `CLAUDE.md` do modelo e Backlog de mecanismo no `docs/review-calibration.md` (projeto existente copia à mão); triagem
  das lições em aceitas, rejeitadas e backlog no campo `aprendizado:` do Registro; tipo de tarefa "sem playbook".
- 0.0.30: planejamento e playbooks (lote 4 do pstack). Esboço da fatia (uso e assinaturas) no sprint contract de
  COMPLEXA e CRITICA, com desvio sinalizado pelo `implementer`; checkpoint de paralelismo no plano; arena com `planner`
  juiz e pontuação independente do lead; skills `attack-the-premise`, `build-the-lever`, `separate-before-serializing` e
  `subtract-before-you-add`; playbooks `diagnostico-runtime.md` e `prototipo.md` e a subida iterativa no
  `performance.md`; pausa antes da compactação no `sessao.md`. O `iteration-guard` ignora `session_id` fora de
  `[A-Za-z0-9_-]`. Sem ação no projeto.
- 0.0.31: relatório e PR (lote 5 do pstack). Seção Decisões pendentes no fim do relatório (na nuvem, também no
  topo); `why` com hipóteses concorrentes, bloco Preservar / Mudar / Evitar / Risco e fontes puladas; corpo do PR nas
  seções Por quê, O que mudou, Escopo, Trade-offs, Raio de impacto e Verificação, conferido por `slop-check.mjs --pr`,
  e PR em draft com verificação pendente; `test-readme-counts.sh` no CI. Acompanhamento do PR (5.5) registrado como
  planejado para depois da 0.1.0. Sem ação no projeto.
- 0.0.32: candidato sem severidade ou com severidade fora da lista exige prova; a saída esperada vai no campo
  `esperado:` (`->` não separa mais); o verificador não grava arquivo e devolve `plausível — falta prova` para o lead
  pedir o teste ao `implementer`; Limites da prova na `review-rubric`; `RESTRICAO` fora do `--gate` do `diff-smells` e
  procurada também em `///`; escalas definidas na `blast-radius`; `slop-check --pr` aceita título sem acento. Sem ação
  no projeto.
- 0.0.33: `diff-smells.mjs` com a base ausente (clone raso) diz isso na saída e reprova o `--gate`, em vez de comparar
  só com o HEAD calado; prosa com cara de código deixa de ser `CODIGO_COMENTADO`; comentário `--` de SQL é lido;
  prefixo do diff fixo. `check-findings.mjs` não corta a `prova:` na seta quando há `esperado:`. Projeto com
  `diff-smells --gate` no CI e clone raso precisa buscar a base (`git fetch --depth=<n> origin <base>`) antes.
- 0.0.34: `check-findings.mjs` ancora o achado sobre código removido no ponto do corte (`ancoragem: removido`) e
  conta o trecho que só remove como linha alterada; lente com todos os candidatos descartados sai em `descartes:`.
  Diff lido pelas contagens do `@@` (`diff-parse.mjs`), no `check-findings` e no `diff-smells`. O `SessionStart` avisa
  chave desconhecida e linha malformada no `risk.conf`. README com o mapa do plugin em colunas por etapa. Sem ação
  no projeto.
- 0.0.35: `base =` vazio no `risk.conf` reprova o `diff-smells --gate`, como a base ausente; linha movida só conta
  dentro do mesmo arquivo; `check-findings` não usa diff parcial e separa lentes de mesmo nome pelo caminho; o
  `SessionStart` avisa valor vazio no `risk.conf`. Projeto com `base =` vazio passa a ter o gate reprovado até
  preencher a base.
- 0.0.36: hook `verifier-guard` nos comandos do `review-verifier`: nega rede e execução arbitrária, deixa passar as
  formas conhecidas de prova e pede aprovação para o resto (inclusive `node -e`). `check-findings` descarta candidato
  com chave repetida e avisa trecho cortado. Sem ação no projeto; prova que dependia de `node -e` passa a pedir
  aprovação.
- 0.0.37: prova `prove-verifier-guard.sh` com o Claude Code real (o `agent_type` chega como
  `wstack:review-verifier` na 2.1.332) e o risco aceito de rodar teste do projeto registrado no README. Sem ação no
  projeto.
- 0.0.38: `verifier-guard` pede aprovação a subagente sem `agent_type`; nega `sort -o`, `sort --compress-program`,
  `rg --pre` e `sed -i`; trata `&` como separador; libera `npx` só com `--no-install`, `git diff`/`show`/`log` só com
  `--no-ext-diff --no-textconv`, `git blame` só com `--no-textconv` e `sed -n` só com número de linha e `p`; segue
  symlink antes de liberar script do repositório. Sem ação no projeto; prova nas formas antigas (`npx vitest`,
  `git log` sem as opções) passa a pedir aprovação.
- 0.0.39: `verifier-guard` com lista fechada: no `review-verifier` só passam executor de teste, script do repositório e
  `git log`/`show`/`blame` com as flags listadas no hook. `grep`, `rg`, `cat`, `sed`, `sort`, `find`, `git diff`,
  `git grep` e pipe para filtro (`| tail`) passam a pedir aprovação; o verifier lê código com Read, Grep e Glob. Sem
  ação no projeto.
- 0.0.40: `dotnet-allow.sh` registrado no `hooks.json`: com `allow_module = dotnet` válido no `risk.conf`, as formas
  fechadas do `dotnet` passam sem pedido, sem regra exata no `allow` do `settings.json`. A `testing-strategy` volta a
  pedir avaliação a cada mudança de prompt, skill ou modelo. Projeto .NET com o `allow_module`: pode tirar do `allow`
  as regras exatas de `dotnet` que só existiam por falta do hook.
- 0.0.41: as skills `commit`, `lead` (aprendizado e paralelo), `why`, `recall`, `correct` e `unslop` abrem, leem e
  rotulam PR pela API REST (`gh api`), não pelo `gh pr`, que usa GraphQL e recebe 403 na nuvem. O `setup.sh --docker`
  apaga também o PID velho do `containerd` gerenciado. Sem ação no projeto; regra `allow` para `gh pr ...` no
  `settings.json` do projeto deixa de ser usada pelo plugin.
- 0.0.42: destinos de documento configuráveis pelas chaves `doc_decisions`, `doc_gotchas`, `doc_gotchas_dir`,
  `doc_calibration`, `doc_rubric` e `doc_state` do `risk.conf` (`doc-paths.mjs`); sem a chave, o caminho de antes. Com
  `doc_state`, a pendência e o "onde paramos" saem do `SESSION.md` para o arquivo versionado. Sem ação no projeto que
  usa os caminhos padrão; o projeto que já tem esses fatos em outro lugar aponta as chaves e confere o aviso do
  `SessionStart`.
- 0.0.43: chave `override` do `risk.conf` para as skills e agentes do plugin que o projeto substitui (`overrides.mjs`);
  a lista `Agent(...)` da `lead` traz os agentes do plugin também sem prefixo, e assim chama o agente do projeto de
  mesmo nome. Projeto com skill ou agente de mesmo nome de um do plugin: o `SessionStart` passa a avisar, e a troca
  (que o pré-carregamento já fazia) se declara com `override = <nome>`.
- 0.0.44: chave `companion` do `risk.conf` para os repositórios que mudam junto na mesma tarefa (`companions.mjs`):
  `classify-diff.sh --companions` dá o nível da tarefa, o `Stop` verifica cada companheiro com o `risk.conf` dele e o
  `checkpoint-tests` usa as áreas do repositório do commit. O timeout do `Stop` sobe de 900 s para 1800 s. Sem ação no
  projeto de um repositório só; o push do companheiro ainda pede aprovação (2ª parte).
- 0.0.45: o `push-guard` julga o push do repositório companheiro com o `risk.conf` dele (pela pasta ou por `git -C`),
  e a verificação pendente no projeto segura também esse push. A skill `commit` abre um PR por repositório, que se
  citam (`Par:`) e trazem a mesma `## Ordem de merge`, seção que o `slop-check --pr` passa a aceitar. Sem ação no
  projeto.
- 0.0.46: medições `measure-hook-cost.sh`, `measure-permission-asks.sh` e `measure-stop-locked-build.sh`, para rodar
  à mão na máquina do projeto, também no Windows com Git Bash. Os exemplos do plugin passam a usar nomes neutros, e o
  `test-skills-agents.sh` recusa nome de projeto em qualquer arquivo do plugin. Sem ação no projeto.
- 0.0.47: o `verifier-guard` deixa a prova terminar em redirecionamento para a pasta temporária da sessão ou para
  `/dev/null` (`> <arquivo> 2>&1`, `>>`, `&>`); para o repositório, com `..` ou por symlink, continua pedindo
  aprovação. Sem ação no projeto.
- 0.0.48: chaves opcionais do `push-guard`, no formato com validade: `push_force_with_lease = activity` libera o push
  com lease para branch de atividade, e `push_delete = merged` libera apagar a branch de atividade cujo conteúdo já
  está na branch padrão. Sem a declaração, nada muda.
- 0.0.49: o `path-guard` não trata o `.git` do fim de uma URL de repositório como a pasta `.git`; o `push-guard`
  não pede de novo pelo caminho protegido que o remoto já tem na branch, conferido no próprio remoto, e aceita
  `git -c push.negotiate=true push`. Sem ação no projeto.
- 0.0.50: no gate de aprendizado do `Stop`, commit só de documentação não cobra o Registro, e o `pedidos:` conta até a
  gravação da linha; o `checkpoint.sh --aprovado` publica caminho protegido com a aprovação do desenvolvedor no pedido de
  permissão. Projeto cujo CI roda em push de qualquer branch: pôr `branches-ignore: ['wip/**']` no workflow.
- 0.0.51: o `setup.sh` instala a CLI do Aspire na versão do AppHost; o `review-verifier` pode clonar raso uma URL
  https para a pasta temporária; o `revisao.md` dá prazo às lentes (10 min, 15 para `review-critical` e
  `security-agent` em CRITICA) e escopo ao diff pequeno. Projeto com Aspire: sai o passo manual da CLI.
- 0.0.52: o gate de aprendizado do `Stop` não cobra o Registro enquanto um subagente em segundo plano roda
  (`background_tasks` da entrada); cobra no fim de turno depois que ele termina.
- 0.0.53: corrige a brecha das versões 0.0.50 a 0.0.52 em que `checkpoint.sh '--aprovado'` entre aspas era aprovado
  pelo `script-allow` sem pedido. Agora a forma com `--aprovado` nunca é aprovada; no modo default cai no pedido ao
  desenvolvedor, e em outro modo é negada. Projeto em 0.0.50 a 0.0.52: atualizar. O `ref` do marketplace aceita o SHA
  do commit no lugar da tag.
- 0.0.54: o `checkpoint.sh` com `$`, crase ou barra invertida fora de aspas simples comuns conta como `--aprovado`
  (`$'\055-aprovado'` e `$"--aprovado"` passavam na 0.0.53 sem veredito); sem node, todo comando que cita o
  script é negado. Projeto em 0.0.53: atualizar.
- 0.0.55: `companion_min_level` no `risk.conf` muda o piso da tarefa com mais de um repositório mudando código
  (padrão COMPLEXA). Abaixo de COMPLEXA, só no formato com validade:
  `companion_min_level = SIMPLES | vence: AAAA-MM-DD | motivo: <texto>`.
- 0.0.56: o gate de aprendizado do `Stop` recusa a linha de Registro nova fora do formato (data `AAAA-MM-DD`, nível,
  `achados:`, `aprendizado:`, `pedidos:` e `princípios:`, nessa ordem; o `- ` de lista é aceito) e passa a trazer o
  formato e os valores da sessão na mensagem. As linhas antigas não são conferidas. Projeto que escreve o Registro em
  outro formato: ajustar a linha da próxima tarefa. Skills e agentes ficaram menores (auditoria do texto em
  `docs/auditoria-texto.md`). O `review-dispatch.mjs` passa a achar a referência de stack no plugin quando o projeto
  não tem cópia (antes o `stack_refs` saía sempre vazio).
- 0.0.57: no projeto com o wstack, o `SessionStart` diz a pasta dos scripts do plugin (`Scripts do plugin: <pasta>`), e
  o modelo do `CLAUDE.md` aponta para essa linha onde cita o `classify-diff.sh`. Projeto com `CLAUDE.md` já gerado:
  trocar a linha do nível de risco pela do modelo.
- 0.0.58: em COMPLEXA e CRITICA, o `lead` delega a implementação ao `implementer` por sprint contract em vez de
  implementar sozinho; fora da CRITICA, o `security-agent` roda em sonnet. Medição em `docs/decisions.md`, 2026-12-07.
- 0.0.59: volta o texto da 0.0.58 (delegação e modelo do `security-agent`): a medição mostrou custo três vezes maior
  na réplica que delegou, e as outras duas ignoraram a instrução. Nada a fazer no projeto.
- 0.0.60: skill `no-prose` (só por `/no-prose`) e `scripts/ablation.mjs`: o projeto mede o próprio texto (CLAUDE.md,
  gotchas, skills e agentes do projeto) por ablação cega. Opcional: criar `.claude/ablation.json` e as tarefas em
  `.claude/ablation/tasks/` quando quiser medir.
- 0.0.61: fábrica de PRs (`scripts/backlog.mjs`, `reference/fabrica.md` da lead, hook no `SessionStart`): com uma
  atividade ou nenhuma em andamento, a sessão sugere o lote do backlog que roda em paralelo, e cada item aprovado vira
  uma sessão na nuvem que entrega o PR. Opcional: criar `.claude/fabrica.json` (o bootstrap pergunta a fonte da fila).
  Sem o arquivo, nada muda.
- 0.0.62: levantamento de pendências é tipo de tarefa da `lead`, com o lote paralelo do `backlog.mjs plan` mesmo sem
  `.claude/fabrica.json`; o `SessionStart` busca o remoto e avisa da branch atrás ou divergente (`hooks/remote-check.mjs`).
  Projeto que pôs em `docs/gotchas.md` a regra de buscar o remoto ou de analisar o paralelismo no levantamento: apagar
  a linha, que passa a repetir o plugin.
- 0.0.63: o `verifier-guard` libera `cat`, `head -n`, `tail -n`, `wc -l` e `ls` de caminho da pasta temporária e
  `psql -X -h localhost` com o SQL conferido (sem barra invertida, `COPY`, `PROGRAM`, leitura de arquivo do servidor
  nem SQL dinâmico); na nuvem, o que pediria aprovação ao verifier é recusado com o motivo. O modelo do `settings.json`
  passa `Bash(git branch -D:*)` do `deny` para o `ask`. Projeto já criado: mover a linha no próprio
  `.claude/settings.json` se quiser (o bootstrap não sobrescreve o arquivo).
- 0.0.64: fábrica contínua. `"merge": "auto"` no `.claude/fabrica.json` liga a reposição até a meta (`threshold`,
  agora 3 por padrão), a revisão registrada e o squash merge pela própria sessão do item, que apaga a branch e fecha o
  item na fonte; um pulso de hora em hora cobre sessão que caiu. Fontes novas: `gitlab`, `azure` e `bitbucket`. O
  `.claude/fabrica.json` entra no núcleo de caminhos protegidos, e o `backlog.mjs` no `script-allow`. Projeto com
  fábrica que contava com o limite 2 padrão: gravar `"threshold": 2`. Sem `"merge": "auto"`, nada muda além disso.
- 0.0.65: suíte de regressão do fluxo do próprio wstack (`eval/regressao/`, workflow `regressao`), fora do plugin. O
  executor isolado da ablação passou para `scripts/isolated-claude.mjs` e a montagem do projeto de avaliação para
  `eval/lib/projeto.sh`, sem mudar o comportamento da ablação. O agente `lead` passa a carregar a skill `lead` pela
  ferramenta Skill antes de qualquer ação: como agente principal da sessão, o `skills:` não a pré-carregava. O projeto
  não precisa mudar nada; a sessão passa a seguir o fluxo completo da `lead` desde o início, e custa mais por isso.
- 0.0.66: a suíte de regressão mede também a consistência (pass^3: chance de três tentativas seguidas passarem
  todas) e mostra a queda dela na comparação, sem reprovar. Só `eval/regressao`; o plugin e os projetos não mudam.
- 0.0.67: sete tarefas novas na regressão (14 no total). O `scripts/isolated-claude.mjs` grava a saída da sessão direto
  em `<tentativa>/stream.jsonl`; com o pipe, a ablação e a regressão em paralelo perdiam a linha de resultado de
  tentativas longas. O projeto não precisa mudar nada.
- 0.0.68: seis tarefas novas na regressão (20 no total), só em `eval/`. O plugin e os projetos não mudam.
- 0.0.69: hook novo `registro-lembrete` (`PostToolUse` em Bash). Depois de um `git commit` que deixa commit de código
  sem linha de Registro, ele entrega à sessão o formato da linha e os valores dela; o `Stop` continua cobrando. Vem
  pelo `hooks.json` do plugin, e o projeto não precisa mudar nada.
- 0.0.70: o `registro-lembrete` também dispara depois de `rebase`, `merge`, `cherry-pick`, `pull`, `revert` e `am`, e
  confere o `pedidos:` na gravação da linha de Registro. A linha de base da regressão passa a ter as 14 tarefas medidas
  com a 0.0.69. O projeto não precisa mudar nada.
- 0.0.71: sem ferramenta para abrir sessão, a fábrica roda cada item num subagente `implementer` em segundo plano
  (`refill --subagentes`, `start --subagente`), até `subagentes` por vez (chave nova e opcional do `.claude/fabrica.json`,
  padrão 2). Comandos novos `backlog.mjs ci` e `backlog.mjs status`; o `merge` aproveita a revisão anterior quando só
  a base entrou. O projeto não precisa mudar nada.
- 0.0.72: PBI com tasks na fábrica (`pbi: <n>` no corpo da task, branch `pbi/<n>/<slug>`, comando `backlog.mjs pbi`).
  Chaves novas e opcionais no `.claude/fabrica.json`: `pbi_prefix` (padrão `pbi/`) e `ci_completo` (padrão
  `ci-completo`). Quem não usa PBI não muda nada. Para usar, o workflow do projeto roda o CI rápido em PR para `pbi/*`,
  o completo em PR para a base e em PR com `risco:CRITICA`, e o job completo publica o check `ci-completo`.
- 0.0.73: dois falsos alarmes a menos. O `push-guard` não lê mais `git stash push` como push, e o `path-guard` não
  pede aprovação quando o `.git` aparece só como exclusão (`--exclude=.git`, `--exclude-dir=.git`, `rg -g '!.git'`),
  fora do `rsync --delete-excluded`. As mensagens da fábrica pedem o push numa chamada só para ele. O projeto não
  precisa mudar nada.
- 0.0.74: quatro regras novas no `lead`, só de texto. Na revisão, só o que dá para mostrar segura a entrega
  (bloqueante confirmado, prova que falha no HEAD, gate vermelho, documentação que o diff deixou errada); o resto vira
  acompanhamento no PR, e na fábrica o `--confirmados` conta só o que segura. O PR abre em draft no primeiro push, e o
  diff com comportamento visível leva a execução real da funcionalidade na `## Verificação`. Lição na segunda
  ocorrência vai para o degrau 1 ou 2, ou leva o motivo. Nova tentativa do `implementer` vai para um subagente novo. O
  projeto não precisa mudar nada.
- 0.0.75: primeira parte da concessão por escopo. O hook `concessao` (`UserPromptSubmit`) registra a concessão que o
  desenvolvedor digita com `/wstack:conceder tarefa até <nível>`, `card <id> até <nível>` ou `revogar`, e a skill
  `conceder` só confirma. Nesta versão a concessão fica registrada, e nada muda no comportamento: o `push-guard` passa
  a conferir o teto e o `lead` passa a segui-la nas próximas versões. O projeto não precisa mudar nada.
- 0.0.76: o `push-guard` confere o teto da concessão. Com concessão da sessão, ou com a chave `concessao` no
  `.claude/fabrica.json` da branch padrão (`{"teto": "<nível>", "vence": "AAAA-MM-DD"}`, para as branches da fábrica),
  o push acima do teto pede aprovação no terminal e é recusado na nuvem; com as duas, vale o menor teto. O push com a
  árvore diferente do HEAD também pede. Sem concessão, nada muda. Nesta versão, o plano ainda espera a aprovação única.
- 0.0.77: dentro da concessão o plano é registro. Com a concessão registrada e o plano dentro do teto, o `lead` grava o
  plano em `docs/planos/<atividade>.md` com a linha `Concessão:` e executa sem esperar; acima do teto, para. Com a chave
  `concessao` no `.claude/fabrica.json`, o `backlog.mjs refill` deixa fora do lote o item acima do teto ou sem nível
  estimado. Sem concessão, nada muda.
- 0.0.78: primeira parte da trilha durável. O `checkpoint.sh` da nuvem leva também o `.claude/SESSION.md`, e o
  `retomada.sh <atividade> [<branch>]` devolve à árvore o delta e a trilha do checkpoint mais recente, no lugar da
  sequência de comandos do `nuvem.md`. O projeto não precisa mudar nada.
- 0.0.79: segunda parte da trilha durável. Em SIMPLES, COMPLEXA e CRITICA o `lead` cria o `.claude/SESSION.md` no
  início da execução e escreve cada decisão nele na hora; com entrega por PR, cada unidade verificada vai por push,
  também no terminal local, e na nuvem ganha um checkpoint `wip/`. As skills `pausar` e `retomar` fazem a pausa
  e a retomada, e o SessionStart avisa da trilha deixada no meio. O projeto não precisa mudar nada; na nuvem, a
  sessão passa a deixar uma ref `wip/` por unidade para apagar depois do merge.
- 0.0.80: primeira parte da detecção de agente parado pelo efeito. O `backlog.mjs state` traz, para cada item da
  fábrica em andamento, o último efeito (commit da branch, checkpoint `wip/<id>-<n>` ou CI no head) e `parado` depois
  de `parado_horas` (chave nova do `.claude/fabrica.json`, padrão 2) sem efeito; o SessionStart e o `status` mostram.
  O `efeito.sh <pasta> [<prazo>]` mede o mesmo num worktree local. Nada muda no comportamento: o pulso e o `lead`
  passam a usar isso na próxima versão.
- 0.0.81: segunda parte da detecção de agente parado. No modo automático, o pulso substitui uma vez a sessão do item
  parado, com a mensagem do `backlog.mjs substituto <id>` (o plano do start, com a retomada do checkpoint); uma
  segunda parada vai para o desenvolvedor. O `lead` registra cada subagente em segundo plano na seção Subagentes do
  `SESSION.md` e o troca quando o `efeito.sh` ou o prazo dizem que parou. O projeto não precisa mudar nada.
- 0.0.82: o hook novo `pr-guard` recusa abrir PR com head numa ref de checkpoint `wip/`, pelo `gh` e pela ferramenta
  MCP de PR, e o `push-guard` passa a julgar o push da linha seguinte a um comentário (antes, o push para a main
  depois de um `#` pedia aprovação em vez de ser recusado). O projeto não precisa mudar nada.
- 0.0.83: **mudança de comportamento.** O merge automático da fábrica (`backlog.mjs merge`) só acontece dentro da
  concessão da fila, lida do `.claude/fabrica.json` da branch padrão no remoto, com o nível do PR até o teto; CRITICA
  nunca. Fora dela, o `merge` sai com o código novo 8 e o PR fica pronto para o merge de uma pessoa. Um projeto com
  `"merge": "auto"` e sem a chave `concessao` deixa de mesclar sozinho: para manter o merge automático até COMPLEXA,
  acrescente `"concessao": {"teto": "COMPLEXA", "vence": "AAAA-MM-DD"}` e faça o merge dessa mudança na branch padrão.
  O PR pronto que espera o seu merge continua ocupando vaga da meta: sem o merge, a fábrica para de repor.
- 0.0.84: chave nova `"despacho": "interno" | "externo"` no `.claude/fabrica.json` (padrão `interno`, que não muda
  nada). Com `externo`, um processo de fora abre as sessões dos itens: a `lead` só devolve as mensagens, a sessão do
  item termina numa linha `RESULTADO` sem repor a fila, e o `backlog.mjs pulso --check` (novo, sai 0 ou 9) diz quando
  há o que fazer. O projeto que não usa despacho externo não precisa mudar nada.
- 0.0.85: variável de ambiente nova `WSTACK_SEM_HUMANO=1`, para execução sem ninguém para responder fora da nuvem: todo
  pedido de aprovação dos hooks vira recusa com o motivo. O servidor que roda o Claude Code sozinho (um orquestrador da
  fábrica com despacho externo, por exemplo) deve defini-la. Sem a variável, nada muda.
- 0.0.86: o `backlog.mjs pulso --check` ganha três campos informativos (`para_pessoa`, `parados_substituidos`,
  `fila_fora`) e deixa de acordar o pulso pelo item parado já substituído e pelo item que o `refill` deixou de fora
  sem mudança desde então. O `substituto` marca a substituição no remoto (`refs/fabrica/substituido/<id>`) e recusa a
  segunda. Quem despacha e lia `parados` para decidir substituir passa a avisar pelo `parados_substituidos`; o resto
  não precisa mudar.
- 0.0.87: opção nova `backlog.mjs refill --max <n>`, que inicia no máximo n itens nesta chamada. Sem ela, nada muda.
  No despacho externo com um pool de instâncias dividido entre repositórios, quem despacha passa o número de
  instâncias livres na mensagem da sessão que repõe.
- 0.0.88: o `state` traz `substituido` em cada atividade parada (o `status` e o SessionStart também dizem), e o
  `merge` do item apaga a marca de substituição. Sem mudança para quem não usa o `substituto`.
- 0.0.89: agente novo `plan-verifier` e validação de plano em COMPLEXA dentro da concessão (dois candidatos do
  `planner`, sinais de alerta, síntese e refutação). O projeto pode acrescentar sinais próprios em
  `docs/sinais-de-alerta.md`. O item COMPLEXA da fábrica grava `docs/planos/<id>-validacao.md`. Fora da concessão, nada
  muda.
- 0.0.90: dentro da concessão, o desenvolvedor só é chamado por falta de informação que só uma pessoa tem (regra de
  negócio, prioridade, dado externo, credencial), com a pergunta e as opções; o resto vira acompanhamento na `## Escopo`
  do PR. A mensagem do item diz isso, e no despacho externo o bloqueio desse tipo volta como
  `estado=bloqueado motivo=falta de informação: <pergunta>`. O orquestrador que lê o `RESULTADO` pode separar esse
  bloqueio dos outros pelo começo do motivo.
- 0.0.91: dentro da concessão, TRIVIAL e SIMPLES registram um plano de poucas linhas e a revisão LLM é uma lente só,
  pela área do diff (`security-agent`, `review-failures`, `review-domain` ou `review-agent`), mais o `review-verifier`.
  Saem a `review-simplicity` e as outras lentes do caminho pesado; as camadas determinísticas continuam. Fora da
  concessão e em COMPLEXA e CRITICA, nada muda.
- 0.0.92: chave `revisao_externa` no `.claude/fabrica.json` (só com despacho externo e merge automático) e comando `backlog.mjs ajuste`,
  que o Revisor de outro fornecedor usa para registrar a revisão. Com a chave, o merge e o pulso só aceitam a marca
  dele, e a do `review` não conta; o `pulso --check` ganha `revisao_externa_pendente` e `ajustes`. Sem a chave, nada
  muda. O `script-allow` passa a negar o `backlog.mjs ajuste` fora do modo default.
- 0.0.93: o `backlog.mjs merge` passa a sair 8, com qualquer teto, no PR cujo diff toca a configuração do agente ou do
  CI (`.claude/**`, `.github/workflows/**`, `.github/actions/**`, os pipelines do GitLab, Azure, Bitbucket, CircleCI
  e Jenkins, `**/risk.conf`, `**/CLAUDE.md`, `**/AGENTS.md`, `.mcp.json` e `**/CODEOWNERS`) ou um glob da nova chave `nunca_autonomo` do `.claude/fabrica.json`: o PR de fábrica
  que mexia nesses caminhos e era mesclado sozinho agora espera você. Com `revisao_externa`, a concessão da fila aceita
  teto CRITICA, e o `ajuste` ganha `--evidencia` e `--reversivel`, que o merge de CRITICA exige.
- 0.0.94: skill `verify-app`, com os modos criar (a `verify-<app>` num projeto que já adotou o wstack, pelo
  `bootstrap.sh --app <app> --so-app`) e manter (o mapa de features a partir do commit que o aviso cita). O aviso do
  `map-staleness.mjs` passa a citar `/wstack:verify-app manter <app>` no lugar de `/verify-<app> manutenção`, e o
  modelo da `verify-<app>` aponta para a skill do plugin na seção Manutenção. A `verify-<app>` gerada antes continua
  com o procedimento antigo na própria seção; para trocar, apontar a seção para `/wstack:verify-app manter <app>`.
- Sem origem no harness, e por isso fora das tabelas abaixo (`docs/decisions.md`, entradas de 2026-11-25): o núcleo da
  skill lead com `reference/` e `playbooks/`; as skills `correct`, `how`, `why` e `unslop`; os scripts
  `interrogate.mjs`, `principles.mjs` e `slop-check.mjs`, com os testes deles.

## Hooks

Todos para `plugin/hooks/`, na unidade 2.2. Os que hoje leem `"$CLAUDE_PROJECT_DIR"/.claude/...` para achar a si mesmos
ou a outro hook passam a usar a pasta do plugin; o que é do projeto (risk.conf, git, arquivos protegidos) continua vindo
de `$CLAUDE_PROJECT_DIR`.

| Arquivo | Classe | Destino | Evento | Ajuste |
|---|---|---|---|---|
| `.claude/hooks/checkpoint-tests.sh` | mirror | plugin | PreToolUse Bash, TaskCompleted | lê `checkpoint` do risk.conf do projeto |
| `.claude/hooks/closed-forms.mjs` | mirror | plugin | módulo | |
| `.claude/hooks/cloud-services.sh` | mirror | plugin | SessionStart | lê `cloud_service`/`cloud_ready` do risk.conf do projeto; chama o `cloud/setup.sh` pelo caminho do projeto, que muda com ele |
| `.claude/hooks/dotnet-allow.mjs` | mirror | plugin | módulo | módulo de stack .NET: o path-guard o importa quando o risk.conf declara `allow_module = dotnet` |
| `.claude/hooks/dotnet-allow.sh` | mirror | plugin | PreToolUse Bash, se registrado | hook próprio (o teste e a skill lead o tratam assim); no inventário constava como não registrado na origem, mas o SquadOS o registrava desde 2026-11-19; entra no `hooks.json` na 0.0.40, condicionado ao `allow_module = dotnet` válido |
| `.claude/hooks/edit-check.sh` | mirror | plugin | PostToolUse edição | lê as regras do risk.conf do projeto |
| `.claude/hooks/git-read-allow.mjs` | mirror | plugin | módulo | |
| `.claude/hooks/git-read-allow.sh` | mirror | plugin | PreToolUse Bash | |
| `.claude/hooks/git-repo.mjs` | mirror | plugin | módulo | |
| `.claude/hooks/iteration-guard.sh` | mirror | plugin | PostToolUse edição | |
| `.claude/hooks/notify.sh` | mirror | plugin | Notification | renomear as variáveis de ambiente que levam o nome do projeto de origem |
| `.claude/hooks/path-guard.mjs` | mirror | plugin | módulo | proteção revista: os hooks e scripts saem do projeto; protege o `settings.json` (com a versão fixada do plugin) e o `risk.conf` do projeto, e cobre os caminhos do plugin (seu pedido vale sobre a aprovação do hook aprovador) |
| `.claude/hooks/path-guard.sh` | mirror | plugin | PreToolUse Bash | idem |
| `.claude/hooks/protected-paths.mjs` | mirror | plugin | módulo | lista de caminhos protegidos revista como no path-guard |
| `.claude/hooks/push-guard.mjs` | mirror | plugin | módulo | |
| `.claude/hooks/push-guard.sh` | mirror | plugin | PreToolUse Bash | |
| `.claude/hooks/redirect-guard.mjs` | mirror | plugin | módulo | |
| `.claude/hooks/redirect-guard.sh` | mirror | plugin | PreToolUse Bash | |
| `.claude/hooks/risk-conf.mjs` | mirror | plugin | módulo | lê `$CLAUDE_PROJECT_DIR/.claude/risk.conf`, não a pasta `.claude` onde o arquivo está |
| `.claude/hooks/session-start.sh` | mirror | plugin | SessionStart | o wstack já tem um `plugin/hooks/session-start.sh` (o da sonda); o que fica continua imprimindo `wstack <versão> carregado.`, que é como se confere a versão em uso |
| `.claude/hooks/verify-on-stop.sh` | template | plugin | Stop | `SOLUTION`, `BUILD_CMD`, `LINT_CMD` e `TEST_CMD` saem do arquivo e viram chaves do risk.conf; exige o arquivo de calibração, que o bootstrap cria (2.4) |
| `.claude/hooks/write-guard.mjs` | mirror | plugin | módulo | |
| `.claude/hooks/write-guard.sh` | mirror | plugin | PreToolUse edição | |
| `.claude/hooks/write-rule.mjs` | mirror | plugin | módulo | |

Novo na 2.2, sem arquivo de origem: o hook aprovador dos scripts do plugin (PreToolUse Bash), com a forma fechada de
cada script e seus argumentos.

## Scripts

Para `plugin/scripts/`, na unidade 2.2, salvo os de teste (`plugin/tests/`) e os indicados. "Chamado por" diz onde o
caminho muda.

| Arquivo | Classe | Destino | Chamado por | Ajuste |
|---|---|---|---|---|
| `.claude/scripts/bdn-to-tsv.cs` | mirror | plugin | comando `bench` do risk.conf, por `$BENCH_SCRIPTS` | módulo de stack .NET |
| `.claude/scripts/bench-compare.sh` | mirror | plugin | skills lead, performance, review-rubric; agente performance-agent | exporta `BENCH_SCRIPTS` com a pasta de scripts do projeto: passa a ser a do plugin |
| `.claude/scripts/bundle-size.sh` | mirror | plugin | comando `bench` do risk.conf, por `$BENCH_SCRIPTS` | módulo de frontend; o risk.conf modelo traz o exemplo |
| `.claude/scripts/calibrate-risk.sh` | mirror | plugin | skill lead | chama o classify-diff pelo caminho do projeto |
| `.claude/scripts/check-findings.mjs` | mirror | plugin | skills lead, review-rubric; agentes de revisão | |
| `.claude/scripts/check-trajectory.mjs` | mirror | fora | só a matriz de garantias | ver pendência 5 |
| `.claude/scripts/checkpoint.sh` | mirror | plugin | skill lead | importa `../hooks/protected-paths.mjs`: depende de `scripts/` e `hooks/` lado a lado |
| `.claude/scripts/classify-diff.sh` | mirror | plugin | skills lead, commit; agente lead; calibrate-risk | o CLAUDE.md e o risk.conf modelo citam o caminho |
| `.claude/scripts/compare-bench.sh` | mirror | plugin | bench-compare, por `$BENCH_SCRIPTS` | |
| `.claude/scripts/compare-results.mjs` | mirror | fora | só a matriz de garantias | ver pendência 5 |
| `.claude/scripts/criterion-to-tsv.sh` | seed | plugin | comando `bench` do risk.conf, por `$BENCH_SCRIPTS` | módulo de stack Rust |
| `.claude/scripts/diff-smells.mjs` | mirror | plugin | skills lead, clean-code; workflow gates (depois da 0.1.0, baixando o wstack) | |
| `.claude/scripts/enviar-nuvem.sh` | mirror | plugin | skill lead | pede aprovação de propósito: fica fora do hook aprovador |
| `.claude/scripts/folded-top.sh` | seed | plugin | comando `profile` do risk.conf (opcional, sem exemplo no modelo) | módulo de perfil (Rust, C/C++, Go) |
| `.claude/scripts/hot-methods.cs` | mirror | plugin | comando `profile` do risk.conf (opcional, sem exemplo no modelo) | módulo de stack .NET; o uso no cabeçalho cita o caminho do projeto |
| `.claude/scripts/map-staleness.mjs` | mirror | plugin | SessionStart | vira hook do plugin |
| `.claude/scripts/nova-atividade.sh` | mirror | plugin | skill lead | |
| `.claude/scripts/otlp-sink.mjs` | mirror | plugin | session-start, summarize-runs | recebe a telemetria que o `env` do settings.json modelo aponta para ele |
| `.claude/scripts/permission-asks.mjs` | mirror | plugin | skill lead | |
| `.claude/scripts/pr-risk-gate.mjs` | mirror | plugin | workflow merge-por-risco (depois da 0.1.0, baixando o wstack) | |
| `.claude/scripts/prove-redirect-guard.sh` | template | plugin (`tests/`) | à mão, com `claude -p` | prova com o Claude Code real; fora do CI |
| `.claude/scripts/prove-write-matrix.sh` | template | plugin (`tests/`) | à mão, com `claude -p` | idem |
| `.claude/scripts/prune-merged.sh` | mirror | plugin | skill lead | |
| `.claude/scripts/quality-diff.mjs` | mirror | plugin | quality-signals | |
| `.claude/scripts/quality-signals.sh` | mirror | plugin | skills lead, review-rubric; agente review-simplicity | |
| `.claude/scripts/recall.mjs` | mirror | plugin | skill recall | |
| `.claude/scripts/review-dispatch.mjs` | mirror | plugin | skills lead, review-rubric | |
| `.claude/scripts/sessions.sh` | mirror | plugin | SessionStart, Stop, SessionEnd; skill lead | os três eventos viram hooks do plugin |
| `.claude/scripts/summarize-runs.mjs` | mirror | plugin | à mão | |
| `.claude/scripts/test-classify.sh` | mirror | plugin (`tests/`) | CI do wstack | |
| `.claude/scripts/test-cloud-setup.sh` | mirror | plugin (`tests/`) | CI do wstack | trocar o exemplo de imagem que leva nome da stack do projeto de origem |
| `.claude/scripts/test-dotnet-allow.sh` | template | plugin (`tests/`) | CI do wstack | |
| `.claude/scripts/test-git-read-allow.sh` | mirror | plugin (`tests/`) | CI do wstack | |
| `.claude/scripts/test-hook-commands.sh` | mirror | plugin (`tests/`) | CI do wstack | passa a testar os comandos de `plugin/hooks/hooks.json` |
| `.claude/scripts/test-path-guard.sh` | template | plugin (`tests/`) | CI do wstack | casos revistos com a proteção nova |
| `.claude/scripts/test-permission-asks.sh` | mirror | plugin (`tests/`) | CI do wstack | |
| `.claude/scripts/test-prune-merged.sh` | mirror | plugin (`tests/`) | CI do wstack | |
| `.claude/scripts/test-push-guard.sh` | template | plugin (`tests/`) | CI do wstack | um caso confere uma linha do arquivo de gotchas da origem: sai |
| `.claude/scripts/test-redirect-guard.sh` | mirror | plugin (`tests/`) | CI do wstack | |
| `.claude/scripts/test-write-guard.sh` | mirror | plugin (`tests/`) | CI do wstack | |
| `.claude/scripts/validate-result.mjs` | mirror | fora | nenhum | ver pendência 5 |
| `.claude/scripts/worktree-env.sh` | mirror | plugin | skill lead; nova-atividade | |

## Nuvem

| Arquivo | Classe | Destino | Unidade | Ajuste |
|---|---|---|---|---|
| `.claude/cloud/setup.sh` | mirror | plugin | 2.2 | chamado pelo cloud-services e pela skill lead pelo caminho do projeto, que muda; é também o texto colado no setup script do ambiente, que roda antes de o plugin existir na máquina, então precisa funcionar sozinho e instalar o plugin (ver pendência 2); trocar o exemplo de imagem que leva nome da stack do projeto de origem |
| `.claude/cloud/hosts.conf` | template | modelo do projeto | 2.4 | |

## Agentes

Todos para `plugin/agents/`, na unidade 2.3, com os caminhos de script trocados pelos do plugin. Os `template` vão na
versão genérica (feito; ver Estado da 2.3). Conferido na 2.3: o Claude Code pode ignorar campos do frontmatter em agentes de plugin
(`mcpServers`, `hooks`, `permissionMode`); `database-helper`, `database-reviewer` e `performance-agent` declaram
`mcpServers: [database]`, que também depende da configuração de MCP do projeto (depois da 0.1.0). Os `skills:` do
frontmatter citam skills sem o prefixo `wstack:`: conferir se resolvem dentro do plugin.

| Arquivo | Classe | Destino |
|---|---|---|
| `.claude/agents/ci-reviewer.md` | mirror | plugin |
| `.claude/agents/database-helper.md` | template | plugin |
| `.claude/agents/database-reviewer.md` | template | plugin |
| `.claude/agents/e2e-critical-review.md` | template | plugin |
| `.claude/agents/explore.md` | mirror | plugin |
| `.claude/agents/implementer.md` | mirror | plugin |
| `.claude/agents/lead.md` | template | plugin |
| `.claude/agents/performance-agent.md` | template | plugin |
| `.claude/agents/planner.md` | template | plugin |
| `.claude/agents/playwright-e2e.md` | template | plugin |
| `.claude/agents/review-agent.md` | template | plugin |
| `.claude/agents/review-critical.md` | template | plugin |
| `.claude/agents/review-domain.md` | template | plugin |
| `.claude/agents/review-failures.md` | template | plugin |
| `.claude/agents/review-simplicity.md` | mirror | plugin |
| `.claude/agents/review-verifier.md` | mirror | plugin |
| `.claude/agents/security-agent.md` | template | plugin |
| `.claude/agents/simplify.md` | mirror | plugin |

## Skills

Para `plugin/skills/`, na unidade 2.3 (ficam `/wstack:<nome>`), salvo a `verify-<app>`.

| Arquivo | Classe | Destino |
|---|---|---|
| `.claude/skills/api-design/SKILL.md` | template | plugin |
| `.claude/skills/clean-architecture/SKILL.md` | template | plugin |
| `.claude/skills/clean-code/SKILL.md` | template | plugin |
| `.claude/skills/commit/SKILL.md` | template | plugin |
| `.claude/skills/concurrency/SKILL.md` | template | plugin |
| `.claude/skills/continuous-delivery/SKILL.md` | template | plugin |
| `.claude/skills/db-evolution/SKILL.md` | template | plugin |
| `.claude/skills/domain-modeling/SKILL.md` | template | plugin |
| `.claude/skills/event-driven/SKILL.md` | template | plugin |
| `.claude/skills/frontend/SKILL.md` | template | plugin |
| `.claude/skills/lead/SKILL.md` | template | plugin |
| `.claude/skills/observability/SKILL.md` | template | plugin |
| `.claude/skills/performance/SKILL.md` | template | plugin |
| `.claude/skills/query-plan/SKILL.md` | template | plugin |
| `.claude/skills/recall/SKILL.md` | mirror | plugin |
| `.claude/skills/refactoring/SKILL.md` | template | plugin |
| `.claude/skills/resilience/SKILL.md` | template | plugin |
| `.claude/skills/review-rubric/SKILL.md` | template | plugin |
| `.claude/skills/security/SKILL.md` | template | plugin |
| `.claude/skills/tdd/SKILL.md` | template | plugin |
| `.claude/skills/test-audit/SKILL.md` | template | plugin |
| `.claude/skills/testing-strategy/SKILL.md` | template | plugin |
| `.claude/skills/ux/SKILL.md` | template | plugin |
| `.claude/skills/verify-<app>/SKILL.md` | seed | modelo do projeto (2.4) |
| `.claude/skills/vertical-slice/SKILL.md` | template | plugin |

## Configuração e arquivos do projeto

| Arquivo | Classe | Destino | Unidade | Ajuste |
|---|---|---|---|---|
| `.claude/settings.json` | template | modelo do projeto | 2.4 | a seção `hooks` vai para `plugin/hooks/hooks.json` (2.2); as regras de `.claude/scripts/...` saem (o hook aprovador as substitui, salvo o script que pede aprovação de propósito); ficam as permissões, `agent` (passa a `wstack:lead`), `worktree.baseRef` (a skill lead depende dele), o `env` da telemetria (o otlp-sink a recebe) e o plugin fixado numa versão (ver pendência 2) |
| `.claude/risk.conf` | template | modelo do projeto | 2.4 | ganha as chaves de build, formato e teste do verify-on-stop; os comentários que citam `.claude/scripts/` e `.claude/hooks/` passam a citar o plugin; as linhas `critical = .claude/hooks/*`, `.claude/scripts/*` e `.claude/cloud/*` apontam para pastas que deixam de existir no projeto |
| `CLAUDE.md` | template | modelo do projeto | 2.4 | cita `.claude/scripts/classify-diff.sh` (passa a citar o script do plugin) e importa `@docs/gotchas.md` (a 2.4 cria o arquivo ou tira o import) |
| `.github/workflows/claude-review.yml` | template | depois da 0.1.0 | | |
| `.github/workflows/gates.yml` | template | depois da 0.1.0 | | baixa o wstack na versão fixada e roda o diff-smells de lá |
| `.github/workflows/merge-por-risco.yml` | mirror | depois da 0.1.0 | | baixa o wstack na versão fixada e roda o pr-risk-gate de lá |
| `.mcp.json` | seed | depois da 0.1.0 | | só para projeto com banco |
| `.claude/toolbox/tools.yaml` | seed | depois da 0.1.0 | | idem |
| `docs/review-calibration.md` | seed | modelo do projeto | 2.4 | o verify-on-stop (2.2) exige este arquivo para o gate de aprendizado |
| `docs/review-rubric.md` | seed | modelo do projeto | 2.4 | novo na 2.3, sem arquivo de origem: as seções Sempre verificar, Não reportar e Projeto da rubrica do projeto, que a `review-rubric` do plugin manda ler |
| `docs/harness-capabilities.md` | seed | docs do wstack | 2.2 | a matriz descreve os hooks, que passam a ser do plugin |

## Ajustes em todos os arquivos (2.2 a 2.4)

- **Caminhos:** `"$CLAUDE_PROJECT_DIR"/.claude/hooks/...`, `.claude/scripts/...` e `.claude/cloud/...` viram caminhos
  do plugin, inclusive nos modelos do projeto (settings.json, risk.conf, CLAUDE.md). No texto de skill e agente,
  `${CLAUDE_PLUGIN_ROOT}` (o Claude Code troca pelo caminho); nos hooks e scripts, a pasta do próprio arquivo.
- **Referências ao documento de origem:** 39 arquivos citam seções "§" do documento de bootstrap, que não vem para o
  wstack. Cada citação vira o trecho que importa ou uma referência a documento do wstack.
- **Decisões datadas da origem:** 5 arquivos as citam (`session-start.sh`, `redirect-guard.mjs`,
  `protected-paths.mjs`, `path-guard.mjs`, `merge-por-risco.yml`). O porquê que sustenta uma trava vira decisão nova
  em `docs/decisions.md` deste repositório, com a evidência; a citação sai (senão apontaria para outra decisão do
  wstack).
- **Gotchas:** só a skill lead (o `worktree.baseRef`) e o `test-push-guard.sh` citam o arquivo de gotchas da origem;
  essas citações saem, e o porquê vira decisão do wstack quando sustentar uma trava. As outras citações de
  `docs/gotchas.md` (CLAUDE.md, verify-on-stop, pr-risk-gate, skills lead, refactoring, observability, concurrency,
  query-plan, security, recall) mandam o projeto escrever no próprio arquivo de gotchas: ficam.
- **Nomes do projeto de origem:** além dos três arquivos marcados acima, a conferência final é o grep da condição de
  parada.
- **Sondas:** as peças das sondas 1 e 2 (skills `sonda` e `sonda-caminhos`, `sonda-*` em hooks e scripts, o hook
  `session-start.sh` da sonda, as regras `allow` de teste do `.claude/settings.json` deste repositório) saem quando os
  hooks reais entrarem.

## Pendências

1. *(decidida: workflows baixam o wstack na versão fixada; ver `docs/decisions.md`)*
2. *(decidida: a versão fixada é a referência que o marketplace declara no `settings.json` do projeto; o
   `autoUpdate` atualiza dentro dela e o setup script da nuvem declara a mesma; conferir na 2.4)*
3. *(decidida: o arquivo de calibração entra na 2.4 como modelo do projeto)*
4. *(decididas: os conversores de stack vão para o plugin; a matriz de garantias vira docs do wstack; workflows e
   configuração de MCP ficam para depois da 0.1.0)*
5. *(decidida: a avaliação comportamental fica para depois da 0.1.0, no repositório wstack, entre portar estes
   scripts e usar o `claude plugin eval`)*

Todas as pendências estão decididas (`docs/decisions.md`, 2026-11-24, destinos do inventário).
