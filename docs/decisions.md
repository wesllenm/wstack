# Decisões do wstack

Cada decisão: data, o que se decidiu, por quê (com a evidência) e o que muda. Decisão nova entra no fim; decisão que
muda uma anterior cita a anterior pela data.

## 2026-11-24: scripts no plugin, aprovados por hook (sonda 2)

**Decisão:** os scripts que skills, agentes e hooks rodam ficam dentro do plugin (opção A). As skills os chamam pelo
caminho que o Claude Code escreve no texto ao trocar `${CLAUDE_PLUGIN_ROOT}`. Um hook `PreToolUse` do próprio plugin
aprova esses comandos sem regra `allow` no projeto, conferindo o comando inteiro contra formas fechadas montadas com a
pasta real do plugin, nunca por prefixo. A opção B (copiar os scripts para o `.claude/` de cada projeto) não foi
desmentida pela sonda; foi descartada pelo desenvolvedor porque obriga cada projeto a carregar cópias e o bootstrap a
mantê-las na versão do plugin, enquanto em A há uma cópia só, versionada com o plugin.

**Evidência** (`docs/sonda.md`, Resultado da sonda 2; uma sessão na nuvem, home `/root`):
- O Claude Code trocou `${CLAUDE_PLUGIN_ROOT}` pelo caminho absoluto do plugin em todo o texto do SKILL.md, e o script
  chamado assim rodou da pasta do plugin. O Bash não tinha a variável.
- O comando que só o hook aprovava rodou com `permission_decision` `reason_type: hook`.
- Um hook Node do plugin importou um módulo da mesma pasta e um de outra pasta do plugin.
- Regra `allow` do projeto não se mediu: o controle sem regra rodou com `reason_type: rule, source: config`, igual
  aos números com regra, e o registro não diz qual regra casou. Ficou sem conferir se a regra veio de configuração da
  plataforma ou do `~/.claude/settings.json` do container.

**O que muda:**
- Hooks e scripts vão para `plugin/hooks/` e `plugin/scripts/`, lado a lado (há script que importa módulo de hook por
  caminho relativo); o bootstrap não copia script para o projeto.
- O texto das skills não pode citar a variável como texto: toda ocorrência vira caminho. Os scripts não recebem
  `CLAUDE_PLUGIN_ROOT` no Bash; se precisarem da própria pasta, tiram de `$0` (ou de `import.meta.url`, no Node).
- A sonda só provou a forma exata de um comando sem argumento. Os scripts reais recebem argumentos (atividade, commit,
  caminhos, transcrição); a forma fechada de cada um, com o que cada argumento aceita, é desenho da 2.2. Até ter forma
  fechada, o script pede aprovação. Script que hoje pede aprovação de propósito (o que manda trabalho para a nuvem)
  fica fora do aprovador.
- O hook aprovador é uma trava: cada forma liberada precisa de teste que prove que as variações (aspas, `$(...)`,
  argumento a mais, outro caminho) não são aprovadas. Ele roda junto com os hooks que pedem aprovação no mesmo
  comando, e o pedido de um deles vale sobre a aprovação do outro, então a revisão do path-guard cobre os caminhos
  do plugin.
- O que se mediu sobre hooks e modos: `deny` vindo de hook foi respeitado em "Accept edits" (sonda 2, passo C); `ask`
  vindo de hook, no modo automático, foi respondido pelo classificador sem diálogo (sonda 1, segunda rodada). Regra
  `allow` do projeto não mudou nada na sessão da nuvem; regra `deny` do projeto não foi testada.

## 2026-11-24: plugin atualizado ao iniciar a sessão na nuvem

**Decisão:** o setup script do ambiente de nuvem instala o plugin e grava `"autoUpdate": true` na entrada do
marketplace `wstack` em `~/.claude/settings.json`.

**Evidência:**
- Uma sessão nova recebeu o plugin 0.0.1 com a `main` já na 0.0.3. O registro dela mostra "Restored saved setup" e
  "Setup script cached from previous run": o ambiente reusou o container guardado sem rodar o script de novo.
- Num container com o plugin 0.0.1 instalado, `claude plugin install wstack@wstack` respondeu que o plugin já estava
  instalado e que o marketplace oferecia a 0.0.3, mandando rodar `claude plugin update`; o `update` levou à 0.0.3.
- O próprio Claude Code (2.1.331) descreve `autoUpdate` como "atualizar este marketplace e os plugins instalados ao
  iniciar" e diz, na mensagem sobre a chave, que ela só é lida de "user settings, --settings and managed settings";
  por isso ela vai no `~/.claude/settings.json`, não no do projeto.

**O que muda:** a troca do setup script fez a sessão seguinte montar um container novo, com a 0.0.3. A atualização
automática ainda não foi vista acontecer: conferir pela versão na mensagem do `SessionStart` quando sair a próxima
versão. Como ela convive com o plugin fixado numa versão pelo projeto é pendência do inventário (`docs/migracao.md`).

## 2026-11-24: destinos do inventário

Decisões do desenvolvedor sobre as pendências do inventário (`docs/migracao.md`):
- Os workflows do GitHub Actions do projeto baixam o wstack na versão fixada pelo projeto e rodam de lá os scripts
  de que precisam; o bootstrap não copia script para o projeto, nem para o CI.
- Os conversores de stack que a origem tratava como arquivo do projeto vão para o plugin, como os demais: não têm
  dado do projeto.
- A matriz de garantias dos hooks é documento do wstack, não modelo do projeto: os hooks agora são do plugin.
- Os workflows e a configuração de MCP do banco ficam para depois da 0.1.0.
- O arquivo de calibração da revisão entra na 2.4 como modelo do projeto: o hook de Stop exige esse arquivo para
  registrar o aprendizado da sessão.
- A versão fixada pelo projeto é a referência que o marketplace declara no `settings.json` do projeto; o
  `autoUpdate` atualiza dentro dela, e o setup script da nuvem declara a mesma referência. Conferir na 2.4 com o
  `claude plugin validate` e uma sessão de teste.
- A avaliação comportamental fica para depois da 0.1.0, no repositório wstack (não no plugin), decidindo então entre
  portar os scripts da origem e usar o `claude plugin eval`.

## 2026-11-24: trava mínima nos comandos

**Decisão:** os hooks que leem o texto dos comandos Bash (path-guard, redirect-guard, push-guard) são cinto de
segurança, não fronteira. Pedem aprovação só para o que desligaria as próprias travas (os arquivos do plugin, o
`settings.json` e o `risk.conf` do projeto, `.git`, `.gitignore`, workflows, `.mcp.json`) ou exporia segredo; o resto é
livre. A fronteira é o PR revisado, o isolamento da sessão e as regras `deny`.

**Por quê:** no modo automático e no "Accept edits", o Claude Code não aplica as regras `ask` de Edit aos comandos de
terminal (`plugin/tests/prove-write-matrix.sh` mede isso com o Claude Code real); só um hook que leia o comando cobre
esse caminho. Ler texto de comando nunca é completo (aspas no meio do nome, caminho montado em variável), então pedir
aprovação para tudo o que parece arriscado só gera pedidos que o desenvolvedor aprova sem ler.

**O que muda no plugin:** os hooks e os scripts que eles e as skills rodam moram em `~/.claude/plugins/...`, fora do
projeto e fora do que o push publica. Por isso `.claude/plugins` entrou nas travas do path-guard (comando que cita ou
roda nessa pasta pede aprovação) e `Edit(~/.claude/plugins/**)` entra no `deny` do `settings.json` modelo: o plugin muda
por `claude plugin update`, nunca por edição. O script do plugin chamado pelo caminho da própria pasta do plugin, no
começo do comando e com a pasta do comando na raiz do projeto, não conta como citação de trava (o resto do comando
continua conferido); `.claude/scripts` e `.claude/hooks` num projeto deixam de ser do harness e pedem como qualquer
trava.

## 2026-11-24: trava por texto na nuvem

**Decisão:** na sessão na nuvem (`CLAUDE_CODE_REMOTE=true`), a mera citação de caminho do harness (arquivos do plugin,
`.claude/` do projeto, workflows) não pede aprovação. Continuam pedindo: `.git` (config e hooks do git executariam
código no push com a credencial da sessão), `~/.claude.json`, segredos, credenciais e comandos de config que executam
programa.

**Por quê:** a VM da nuvem é descartável e ninguém está olhando para aprovar a cada pedido; a trava por texto é
contornável de qualquer jeito. O que importa é o que sai da VM: o push-guard e o `checkpoint.sh` conferem os caminhos
protegidos do que o push publica, e o resto passa pelo PR.

**Risco aceito:** dentro da VM, o agente pode alterar os arquivos do plugin, inclusive o push-guard e o
protected-paths, e com isso desligar essa conferência para os pushes seguintes da mesma sessão. A alteração não sai da
VM (o plugin não é publicado pelo push), mas o que o push leva passa a depender só do lado do GitHub: o PR revisado e a
proteção da branch padrão. Fora da nuvem, a pasta do plugin pede aprovação (path-guard) e a ferramenta de escrita não
grava nela (write-guard).

## 2026-11-24: gates do Stop configurados pelo projeto

**Decisão:** o hook de Stop (verify-on-stop) é do plugin e lê os comandos do projeto do `.claude/risk.conf`
(`verify_solution`, `verify_build`, `verify_lint`, `verify_test`); sem eles, o gate de verificação não roda. O gate de
aprendizado (commit de código na sessão exige um registro no arquivo de calibração) só vale no projeto que tem
`docs/review-calibration.md`, que o bootstrap cria.

**Por quê:** os comandos eram lacunas preenchidas no próprio arquivo do hook, que agora é igual em todo projeto. E o
setup da nuvem instala o plugin no escopo do usuário: os hooks rodam em todo repositório do ambiente, inclusive nos que
não adotaram o workflow, onde o gate de aprendizado bloquearia o fim de toda sessão com commit e mandaria seguir uma
skill que o projeto não usa. No projeto que tem o arquivo, o gate é o mesmo (`plugin/tests/test-verify-on-stop.sh`).

**Pendente (2.4):** o resto do comportamento num repositório sem bootstrap. Hoje o iteration-guard age com o limite
padrão (40 edições), o session-start e o iteration-guard criam `.claude/.session/` e o push-guard pede aprovação para
todo push fora de `ccr-` e `wip/` (sem `activity_branch`). Decidir se o plugin fica inerte sem `.claude/risk.conf`,
mantendo só as travas de segurança.

## 2026-11-24: no ambiente do wstack, o plugin vem do clone

Muda a decisão de 2026-11-24 "plugin atualizado ao iniciar a sessão na nuvem".

**Decisão:** o setup script do ambiente `wstack` instala o plugin de um marketplace local, a pasta do clone
(`claude plugin marketplace add /home/user/wstack` e `claude plugin install wstack@wstack`), sem `autoUpdate` e sem
atualização forçada.

**Por quê** (`docs/sonda.md`, sonda 3, fato 0 e resultado com a 0.0.7):
- O `autoUpdate` não atualizou o plugin na partida, e o setup script só roda quando o ambiente remonta o container
  (troca do script ou dos hosts, ou cache vencido, cerca de 7 dias). Cada versão nova exigia mexer no script.
- Marketplace local é carregado da própria pasta: na sessão com o script novo, `${CLAUDE_PLUGIN_ROOT}` virou
  `/home/user/wstack/plugin`, embora o `installed_plugins.json` registre a pasta de cache. Cada sessão clona o
  repositório de novo, então carrega o plugin da branch em que abriu.

**O que muda:**
- Visto acontecer (2026-11-24): a primeira sessão depois do merge da 0.0.8, sem troca no script, deu
  `wstack 0.0.8 carregado.` com o cache só em `0.0.7`. O `session-start.sh` lê a versão do `plugin.json` da pasta do
  próprio hook, então ele rodou do clone. Na mesma sessão, Edit em `plugin/hooks/write-guard.mjs` foi aceito (decisão
  seguinte).
- Vale só para o ambiente do próprio wstack, cujo clone é o plugin. O ambiente de outro projeto continua instalando do
  GitHub e fica na versão do dia da montagem; como ele se atualiza fica pendente para a 2.4.
- O write-guard recusa gravação na pasta do plugin, e agora essa pasta é `plugin/` do clone: Edit e Write em
  `plugin/` seriam recusados nas sessões deste ambiente. Resolvido na decisão seguinte.

## 2026-11-24: edição do plugin no próprio wstack

**Decisão:** quando a pasta real do plugin fica dentro do projeto (`$CLAUDE_PROJECT_DIR`), o write-guard deixa a
ferramenta de escrita gravar nela. É o caso do repositório do wstack com o plugin carregado do clone; um link para a
pasta do plugin não conta. Nesse caso, o script-allow só aprova os scripts do plugin com a pasta `plugin/` inteira igual
à de `origin/<branch padrão>`: nada alterado, apagado, fora do git ou marcado para o git não ver
(`assume-unchanged`, `skip-worktree`). Sem `origin/<branch padrão>`, não aprova.

**Por quê:** no ambiente do wstack o plugin é o código do projeto e muda por edição e PR; a recusa impedia o
desenvolvimento dele. O write-guard recusava a pasta do plugin para que um script alterado não fosse aprovado pelo
script-allow; a comparação com a branch padrão mantém isso: script ou módulo alterado na sessão volta a pedir
aprovação, e só o que passou por PR roda sem pedir. A pasta inteira, porque um script importa hooks e módulos.

**Risco aceito:** o hook alterado vale já na sessão (o plugin é lido da pasta), então a sessão pode afrouxar as
próprias travas, inclusive o push-guard. Na nuvem isso já era possível pelo Bash (decisão "trava por texto na nuvem");
o que muda é que no wstack a alteração sai da VM pelo push, porque `plugin/` é código do repositório e não é caminho
protegido. A barreira é o PR revisado e a proteção da `main`. Fora da nuvem, o path-guard continua pedindo aprovação
para comando que cite a pasta do plugin.

## 2026-11-24: agentes do plugin sem `memory:`

**Decisão:** na unidade 2.3, os agentes do harness entram no plugin sem depender do campo `memory:` do frontmatter. O
que um agente precisar guardar entre sessões vai para arquivo do projeto que ele lê e grava pelas ferramentas
(`docs/gotchas.md`, `docs/review-calibration.md`), como o harness de origem já faz nas skills.

**Por quê** (`docs/sonda.md`, sonda 3, resultados com a 0.0.7 e a 0.0.9): na nuvem, `memory: project` não deu pasta de
memória nem ao agente de projeto, mesmo com Read, Write e Edit declarados. Não se sabe se vale em agente de plugin, e
o ambiente em que o wstack é desenvolvido e testado não mostra a memória funcionando em agente nenhum.

**O que muda:**
- Os nomes que a sonda 3 decidiu valem para a 2.3: agente do plugin é chamado e listado em `Agent(...)` só como
  `wstack:<nome>`; `skills:` pré-carrega skill do plugin pelo nome curto ou com prefixo; `${CLAUDE_PLUGIN_ROOT}` no
  corpo do agente vira o caminho do plugin.
- **Pendente:** rodar o passo E numa sessão local. Se a memória valer em agente de plugin, um agente pode passar a usá-la
  numa mudança própria, com decisão nova.

## 2026-11-24: subagente isolado nasce do HEAD (`worktree.baseRef`)

**Decisão:** o `settings.json` modelo do projeto (2.4) grava `"worktree": { "baseRef": "head" }`. A skill lead conta com
isso para delegar com `isolation: worktree` (seção Delegação) e para abrir atividade com `claude -w` (Modo paralelo
assistido).

**Por quê** (medido no harness de origem em 2026-11-18, Claude Code 2.1.133 ou mais novo): sem a chave, o subagente com
`isolation: worktree` nasceu da branch padrão (a sonda isolada devolveu o commit da `main` com o HEAD da sessão em
outro commit), sem o trabalho em andamento nem o plano; com a chave, nasceu do HEAD, e a mudança valeu na sessão sem
reiniciar. Mudança não commitada não vai para a worktree em nenhum dos casos.

**O que muda:** a citação do arquivo de gotchas da origem sai da skill lead, que passa a dizer o efeito da chave. A 2.4
confere a chave no modelo do `settings.json`.

## 2026-11-24: complemento da rubrica no projeto (`docs/review-rubric.md`)

**Decisão** (do desenvolvedor, na 2.3): a skill `review-rubric` é do plugin e igual em todo projeto. O que é de um
repositório (as seções Sempre verificar, Não reportar e Projeto) fica em `docs/review-rubric.md` do projeto, que a skill
manda ler e somar às seções de mesmo nome. A calibração e a escada de aprendizado da skill lead gravam nesse arquivo.
Uma entrada de Não reportar do projeto não rebaixa o que a Severidade da skill chama de bloqueante.

**Por quê:** na origem, a rubrica morava no `.claude/` do projeto, e a escada de aprendizado a editava: a seção Projeto
era toda do produto, e Sempre verificar e Não reportar cresciam com a calibração. No plugin, o projeto não edita skill
(o plugin muda por PR no wstack), então a parte que muda por projeto precisa de um arquivo do projeto.

**O que muda:** a 2.4 cria o modelo do arquivo no bootstrap. Mudança no texto de skill, agente ou hook do plugin, vinda
do aprendizado de um projeto, vira proposta no wstack. Sem o arquivo, vale só a rubrica do plugin.

## 2026-11-25: plugin inerte sem risk.conf

Fecha a pendência de 2026-11-24 "gates do Stop configurados pelo projeto" (o resto do comportamento num repositório sem
bootstrap).

**Decisão** (do desenvolvedor, no plano da 2.4): no repositório que não adotou o wstack os hooks de workflow ficam
inertes e só as travas de segurança continuam. "Não adotou" é `.claude/risk.conf` ausente na árvore **e** em todo
commit que o repositório aponta: HEAD, branches locais, refs remotas, tags e os reflogs, lidos sem objetos de troca
(`confAbsent` em `risk-conf.mjs`; os hooks de shell perguntam a ele com `node risk-conf.mjs --absent`, que sai 10, a regra
mora num lugar só). Na dúvida (git sem resposta, ref quebrada, node que falha), o projeto conta como adotado.
- Inertes: o `session-start` deixa de gravar `.claude/.session/` (continua dizendo a versão, a indicação do
  `/wstack:bootstrap` e o aviso do `safe.bareRepository`), o `iteration-guard` não conta, o `sessions.sh` não registra a
  sessão. O `verify-on-stop`, o
  `edit-check`, o `checkpoint-tests` e o `map-staleness` já não faziam nada sem as chaves.
- Travas que continuam: write-guard, path-guard, redirect-guard, git-read-allow, script-allow e, no push-guard, a
  branch padrão recusada (`main`, `master` e a do `origin/HEAD`, que faz as vezes do `default_branch`), o force e o
  núcleo de caminhos protegidos. O que deixa de acontecer é o pedido forçado para toda branch fora dos prefixos de
  atividade: sem `risk.conf` não há prefixos, e a decisão volta para as regras e o modo da sessão.

**Por quê:** o setup da nuvem instala o plugin no escopo do usuário, e ele roda em todo repositório do ambiente. Gravar
`.claude/` num projeto alheio e pedir aprovação para todo push é atrito sem proteção; as travas de segurança não
dependem de o projeto ter adotado o workflow.

**Risco aceito e o que o fecha:** apagar o arquivo da árvore, ou pôr o HEAD num commit anterior ao bootstrap (um
checkout que não cita a trava), não liga o modo inerte enquanto o arquivo estiver em alguma branch ou ref remota: o hook
continua na falha fechada de antes. A primeira versão olhava só o HEAD, e a revisão CRITICA da 2.4 mostrou o checkout
afrouxando o push-guard (achado bloqueante, corrigido antes do commit). A revisão do delta achou mais dois caminhos, também
corrigidos: um `git replace` que troca a ponta (ou a subárvore `.claude`) por uma sem o arquivo, fechado lendo o git com
`GIT_NO_REPLACE_OBJECTS=1` (também no push-guard e no protected-paths, que o mesmo replace cegava antes da 2.4); e
`git branch -d` com `-d -r`, que apagam as branches e as refs de rastreio sem citar a trava, fechado pelos reflogs (lidos também com o HEAD numa branch órfã).
Sobra limpar também os reflogs (`git reflog expire`), uma sequência de comandos que um a um não citam a trava: o hook é
cinto de segurança, não fronteira (Riscos aceitos em `docs/harness-capabilities.md`). Um commit que apaga o arquivo é
mudança em caminho protegido, e publicá-lo pede aprovação. No modo inerte, destino em
espaço de nome do git (`refs/tags/...`, `tags/...`) continua pedindo: tag não é branch. Provas: `test-inert.sh`,
`test-push-guard.sh` (projeto sem `risk.conf`, tag, arquivo apagado da árvore, HEAD num commit anterior ao bootstrap),
`test-risk-conf.sh` (inclui ref quebrada, replace, reflog, branch órfã e 20 mil refs); os três reprovam o código anterior.

## 2026-11-25: versão do plugin fixada por tag, instalada pelo setup da nuvem

Fecha as pendências de 2026-11-24 "destinos do inventário" (conferir a versão fixada na 2.4) e "no ambiente do wstack, o
plugin vem do clone" (como o ambiente de outro projeto se atualiza).

**Decisão** (do desenvolvedor, no plano da 2.4): o `settings.json` modelo declara o marketplace `wstack` com
`"ref": "v<versão>"`, a tag do wstack para aquela versão do `plugin.json`. Cada versão publicada ganha a tag na `main`,
depois do merge. O `cloud/setup.sh` lê essa referência do `.claude/settings.json` do projeto (só com `enabledPlugins`
ligado, fonte `github` e repositório e ref no alfabeto fechado) e instala o plugin nela, no escopo do usuário; o
`--check` (que o `cloud-services.sh` põe no contexto) acusa plugin ausente ou em outra versão. Sem `ref`, o setup não
mexe no plugin (é o caso do ambiente do próprio wstack, que instala do clone).

**Evidência** (Claude Code 2.1.332, HOME isolado):
- `claude plugin marketplace add "wesllenm/wstack#<sha>" --scope project` gravou `"ref": "<sha>"` na fonte do
  marketplace, e o `install` trouxe a versão daquele commit (0.0.10), registrada com `version` e `gitCommitSha` em
  `installed_plugins.json`.
- Com a entrada já declarada nas configurações do usuário, `marketplace add` com outra ref é recusado ("its source
  doesn't match its extraKnownMarketplaces entry"); `marketplace remove`, `add` com a ref nova e `install` levam à
  versão nova. O setup faz essa sequência só quando o instalado não confere.
- A instalação real pelo `setup.sh` num repositório sintético instalou o commit fixado; o `--check` saiu 0 e a segunda
  rodada reconheceu a versão instalada.
- `claude plugin validate plugin` e `claude plugin validate .` passaram.

**O que muda:** container restaurado do guardado não roda o setup (decisão de 2026-11-24); a versão nova chega na
montagem seguinte ou rodando o `setup.sh` na sessão, que o aviso do `--check` manda fazer. Até a tag `v0.0.11` existir
no GitHub, o bootstrap fixa no commit (`--ref <sha>`, a skill confere com `git ls-remote --tags`).

## 2026-11-25: plugin antes do bootstrap na nuvem

**Contexto:** o setup só instalava o plugin com a versão fixada no `.claude/settings.json` do projeto, que só existe
depois do `/wstack:bootstrap`. A primeira sessão de um projeto novo na nuvem subia sem o plugin, então sem o bootstrap;
e cada sessão começa num contêiner novo, então instalar à mão numa sessão não vale para a seguinte. Adotar exigia um
passo no Claude Code local.

**Decisão** (do desenvolvedor, no plano da unidade seguinte à 2.4: "a ideia era já nascer na nuvem"): o projeto cujo
`settings.json` não cita `wstack@wstack` (ou que não tem `settings.json`) recebe do setup a maior tag
`v<maior>.<menor>.<correção>` do wstack no GitHub (`git ls-remote --tags`, ordenada por versão; pré-release e tag fora
desse formato ficam de fora), instalada como a versão fixada. O projeto que cita o plugin sem `ref` continua sem
instalação pelo setup (o ambiente do próprio wstack). Sem rede ou sem tag, só aviso. O `session-start` do projeto sem
`risk.conf` passa a indicar o `/wstack:bootstrap`.

**Por quê:** a tag é versão publicada e é a mesma que o bootstrap vai fixar, então a troca para a versão fixada não
reinstala nada. Instalar a `main` levaria código não publicado a toda máquina; embutir a versão no `setup.sh`
envelheceria no texto colado no ambiente. Sem `risk.conf` o plugin fica inerte, salvo as travas (plugin inerte sem
risk.conf), então ele ligado num repositório que não vai adotar o wstack não grava nada nem pede aprovação a mais.

**Evidência:** `test-cloud-setup.sh` (tags `v0.0.9`, `v0.0.10`, `v0.0.11` e duas fora do formato num repositório local
visto como o GitHub pelo `insteadOf`: instala a `v0.0.11`; sem tag, só aviso; projeto sem `ref` não muda);
`test-inert.sh` (a indicação do bootstrap só sem `risk.conf`); o `setup.sh` real num repositório vazio, `HOME`
isolado, clonou a `v0.0.11` do GitHub e instalou o commit `b5488ba`, e o `--check` saiu 0.

## 2026-11-25: modelos do projeto e bootstrap determinístico

**Decisão:** os arquivos que o projeto mantém ficam em `plugin/templates/` e o `/wstack:bootstrap` os copia por um
script (`scripts/bootstrap.sh`) que nunca sobrescreve, nunca grava por link simbólico e só troca marcadores de alfabeto
fechado; o resto (comandos, globs, domínios) a skill preenche depois da aprovação única. Entram também
`.claude/project.md` e `.claude/architecture.md`, que o inventário não listava mas a skill lead e o planner citam (a
tabela Domínios), e `docs/gotchas.md` e `docs/decisions.md`, que o `CLAUDE.md` modelo importa ou cita. A `verify-<app>`
entra como esqueleto, só com `--app`, e é escrita e provada pela skill. O script pede aprovação de propósito (grava no
projeto): fica fora do `script-allow`.

**Por quê:** a cópia é a parte em que um erro custa caro (apagar a configuração que o projeto já tem) e é
determinística; o preenchimento depende do diagnóstico e fica com o modelo, na aprovação única. Os testes do plugin
passam a ler os modelos no lugar das fixtures da 2.2, e os dois casos fracos anotados ali deixam de ser triviais.

**O que muda:** as `review_rule` do modelo apontam para checklist do próprio projeto: o `review-dispatch.mjs` exige o
arquivo dentro do projeto, então os checklists de `review-rubric/reference/paths/` do plugin não podem ser citados ali
(follow-up). O gate de aprendizado do Stop passa a tratar `docs/gotchas/` e `docs/review-rubric.md` como arquivos de
aprendizado, onde a escada da skill lead grava desde a 2.3.

## 2026-11-25: skill lead em núcleo e leitura sob demanda

**Decisão:** o `SKILL.md` da skill `lead` fica só com o que vale em toda tarefa (classificar, planejar, aprovação
única, roteamento, testes, as duas velocidades da revisão, commits, pipeline, interrupções, stop condition, aprendizado
e relatório). O detalhe que só parte das tarefas usa vai para `plugin/skills/lead/reference/`: `revisao.md`,
`delegacao.md`, `limpeza.md`, `sessao.md`, `paralelo.md`, `nuvem.md`, `lote.md` e `aprendizado.md`. A tabela Leitura sob
demanda do núcleo diz quando ler cada um, e cada seção que saiu deixa no núcleo um parágrafo com o gatilho e o que não
muda em nenhum caso. O texto foi movido sem reescrita; só mudaram as referências cruzadas e `${CLAUDE_PLUGIN_ROOT}`,
que em `reference/` vira `<plugin>`. A primeira mensagem de toda tarefa passa a trazer as linhas Objetivo e Menor
mudança, e o plano parte delas.

**Por quê:** com 76 KB carregados em toda tarefa, as regras do meio do arquivo eram as que mais se perdiam. O núcleo
ficou com cerca de 43 KB, e o detalhe passa a ser lido no momento em que é usado, mais perto da ação. A linha de menor
mudança segura o escopo antes de o processo crescer em volta dele.

**O que muda:** o relatório ganha os campos Objetivo e menor mudança e Referências lidas; arquivo que o momento pedia e
não foi lido conta como passo pulado. O `test-skills-agents.sh` passa a conferir os caminhos `${CLAUDE_PLUGIN_ROOT}/skills/…`,
os scripts na forma `<plugin>/scripts/<x>` de `reference/` e que todo `reference/<x>.md` seja citado no `SKILL.md` da
skill. Que o modelo leia o arquivo no momento certo é orientação, sem hook que confira: o campo Referências lidas e a
calibração mostram se falha.

## 2026-11-25: correção do desenvolvedor registrada na hora (skill `correct`)

**Decisão:** a skill `correct` (`/wstack:correct`, ou carregada pelo `lead` quando o desenvolvedor corrige o agente)
corrige o trabalho em curso, escreve a correção como fato de uma linha, procura se ela já estava escrita (primeira,
ignorada ou repetida), escolhe o degrau da escada de correção e grava tudo na seção Correções do `.claude/SESSION.md`.
Texto do projeto (degraus 3 a 5) é aplicado na hora. Mecanismo (degraus 1 e 2), hook, `settings.json` e texto do plugin
ficam como proposta para o relatório. O passo Aprendizado do `lead` consome a seção, e o Clean state check exige destino
para cada linha.

**Por quê:** a escada já promovia na primeira vez a correção vinda do desenvolvedor, mas só no fim da tarefa. A correção
feita no meio se perdia em compactação, reinício da VM ou interrupção. O `SESSION.md` já é arquivo de aprendizado para o
gate do Stop (gravar nele não dispara build) e já é lido no Início e no Aprendizado.

**O que não faz:** nenhum hook detecta a correção. Que a skill seja carregada depende do gatilho da `description` e da
linha na seção Aprendizado do `lead`; o `/wstack:correct` cobre o caso em que o modelo não percebe. Um `UserPromptSubmit`
que reconheça correção por texto fica para quando a calibração mostrar correções perdidas.

## 2026-11-25: playbooks por tipo de tarefa na skill lead

**Decisão:** depois de classificar o risco, o `lead` escolhe o tipo da tarefa pela tabela Tipo de tarefa do núcleo e
põe os passos do playbook na lista de tarefas. Só três tipos ganham playbook, em `plugin/skills/lead/playbooks/`, porque
só eles mudam a sequência de passos: `bug.md` (reproduzir, achar a causa, corrigir), `investigacao.md` (hipóteses e
evidência, sem diff nem commit; a resposta substitui o relatório) e `performance.md` (alvo, linha de base, uma mudança
por vez medida de novo, ganho preso por teste). Feature segue o Pipeline do nível; refatoração, auditoria de testes,
manutenção do aprendizado e retomada apontam para o que já existia (skill `refactoring`, Pipeline, `aprendizado.md`,
`sessao.md`).

**Por quê:** o nível de risco decidia quanto processo aplicar, mas tratava toda tarefa como "implementar uma mudança".
Um bug corrigido sem reprodução e sem causa, ou uma otimização sem linha de base, passam por todos os gates e continuam
errados. Risco e tipo são eixos separados: um bug CRITICA segue o playbook de bug com os gates da CRITICA.

**O que muda:** o Registro aceita `investigação` no lugar do nível (o `summarize-runs.mjs` a conta) e o relatório ganha
o campo Tipo. O `test-skills-agents.sh` aplica a `playbooks/` as mesmas regras de `reference/`. Que o tipo seja escolhido
e o playbook lido é orientação; o campo Referências lidas do relatório mostra quando não foi.

## 2026-11-25: interrogatório por outro fornecedor e arena de design

**Decisão (interrogatório):** o `interrogate.mjs` manda o pacote de revisão de COMPLEXA e CRITICA para os modelos que
o projeto declara em `interrogate_cmd` no `risk.conf` (`<nome> <comando>`, um por modelo; o comando lê o pedido da
entrada padrão). Cada modelo tenta quebrar o diff e devolve candidatos no formato da `review-rubric`, que passam pela
ancoragem do `check-findings.mjs` e pelo `review-verifier` como os das lentes: um ataca, o outro confirma. Desligado
por padrão. O `script-allow` o aprova sem pedido porque o consentimento é o `interrogate_cmd`, num arquivo que já é
trava (ask/deny).

**Por quê:** as lentes, o verificador e o `review-critical` são todos do mesmo fornecedor, e erram parecido. Um modelo
de outro fornecedor tende a errar diferente. O plugin não escolhe fornecedor nem guarda chave: o comando é do projeto,
como os `verify_*`.

**Riscos aceitos:** o pacote sai da máquina para o fornecedor, então ligar é decisão registrada no `docs/decisions.md`
do projeto (em projeto de cliente, decisão do cliente). O diff pode trazer texto hostil para o modelo externo: a CLI
deve ser configurada sem ferramentas de escrita nem de execução, e a saída dele só vira correção depois do verificador.
O ganho ainda não foi medido: o relatório conta por modelo os candidatos, os descartados na ancoragem e os
confirmados, e a manutenção do aprendizado decide se o interrogatório fica.

**Decisão (arena):** em decisão de design cara de reverter (modelagem de domínio, contrato público, forma do dado
persistido), no plano de COMPLEXA ou CRITICA, dois ou três `planner` em paralelo com posturas diferentes, critérios
escritos antes das propostas, e protótipo em worktree por `implementer` só para critério que só se decide rodando. A
comparação vai ao plano, e a aprovação única decide. Arena de N implementações completas para juntar as melhores partes
ficou de fora: juntar partes que tocam o mesmo invariante é uma proposta nova, e o custo de integrar e revisar N
implementações não se paga onde a decisão difícil é de design.

## 2026-11-25: princípios citados na decisão

**Decisão:** o campo Skills usadas do relatório vira Princípios aplicados, `skill — regra — decisão que mudou`, um por
linha, e só vale skill carregada na sessão e regra que fez o plano ou o código sair diferente; `nenhum` é resposta
válida. No fechamento, o `principles.mjs` lê a transcrição da sessão e dos subagentes, lista o que foi carregado
(ferramenta Skill, `/comando`, pré-carga dos agentes chamados) e lido (`reference/`, `playbooks/`), e recusa citação sem
leitura. A linha de Registro ganha `— princípios: <citadas> (carregadas: N)`, que o `summarize-runs.mjs` conta.

**Por quê:** "Skills usadas" listava o que foi carregado, não o que mudou alguma coisa, e não havia como conferir. Com a
citação presa a uma decisão e a leitura conferida na transcrição, o raciocínio fica auditável e a manutenção de 90 dias
ganha o dado que o orçamento de complexidade pedia: skill carregada e nunca citada tem gatilho largo ou texto que não
muda decisão; skill que nem aparece é candidata a sair.

**O que muda:** as skills de engenharia continuam como estão (já eram skills separadas e curtas). O `principles.mjs`
pede aprovação, como o `permission-asks.mjs`, porque lê a transcrição. Que a regra citada tenha de fato mudado a
decisão continua sendo palavra do relatório: o script só garante que ela foi lida.

## 2026-11-25: skills de entender código (`how` e `why`)

**Decisão:** duas skills só de leitura, fora do pipeline de risco do `lead` (sem classificação, plano, aprovação nem
Registro), invocáveis por `/wstack:how` e `/wstack:why` ou pela `description`, e válidas em repositório sem o wstack
adotado. A `how` segue o caminho da entrada ao efeito lendo o código, com `arquivo:linha` em cada passo e o que foi
deduzido sem abrir separado em Não verificado. A `why` acha no histórico o commit que mudou o significado do trecho
(`git log -L` e `git log -S`, que o `git-read-allow` aprova; `git blame` pediria permissão), o PR e a revisão, as
decisões e os gotchas, e separa motivo registrado de inferido.

**Por quê:** perguntar algo sobre o código exigia passar pelo `lead` ou chamar o `explore` à mão, e o `explore` devolve
localização, não explicação nem motivo. Em projeto de cliente, entender antes de mudar é a maior parte do trabalho.
Separar registrado de inferido importa porque a pergunta "por que isso está aqui" costuma preceder "posso tirar?".

**O que não faz:** não decide se o código pode sair, não roda experimento (isso é o playbook de investigação) e não
reescreve o histórico de onde a resposta vem: em clone raso, diz que o histórico acaba ali.

## 2026-11-25: texto técnico em PT-BR sem enfeite (skill `unslop`)

**Decisão:** a skill `unslop` reúne as regras de escrita para commit, PR, documentação, relatório e comentário de
revisão em português: o que cortar, o que trocar, formato e a gramática que texto gerado erra. O que dá para checar por
padrão foi para o `slop-check.mjs`. **Erro** é o que sempre sai: abertura e fecho vazios, "este commit", muleta de
ênfase, gerundismo, "a nível de", "o mesmo" como pronome e emoji. **Aviso** é palavra suspeita, que só fica se disser
algo concreto. A skill `commit` passa a escrever a mensagem num arquivo da pasta temporária, rodar o script e commitar
com `git commit -F <arquivo>`. O corpo do PR passa pelo mesmo script antes do `gh pr create`.

**Por quê:** os commits são em português, e as listas de anti-slop que existem são de inglês. Erro e aviso ficaram
separados porque palavras como "otimizar" e "através de" têm uso legítimo. Nos commits desta branch, o script deu um
aviso e nenhum erro; em `docs/decisions.md`, dois avisos legítimos.

**O que não faz:** não julga clareza nem estrutura, que continuam com a skill. Não é hook: rodar antes do commit é
orientação da skill `commit`. O script imprime só a linha e o padrão, nunca o texto, porque o `script-allow` o aprova
sem pedido e ele não pode servir para ler um arquivo protegido por tabela.

## 2026-11-26: núcleo do lead menor e Registro com princípios exigido no Stop

**Decisão (núcleo):** saem do núcleo, sem reescrita, para `reference/`: a sequência por nível (`pipeline.md`), o Clean
state check, os scripts que completam a linha de Registro e o modelo do relatório (`fechamento.md`), a triagem de
medições, o caminho pesado por extenso e o fluxo de banco (`revisao.md`), as regras ao subir na escada
(`aprendizado.md`), a retomada (`sessao.md`) e o início em worktree (`paralelo.md`). No núcleo fica um gatilho com o
que não muda. Medido com `wc -w`: de 6.926 para 4.939 palavras. O que sobra é o que vale em toda tarefa: Início,
aprovação única, tipo de tarefa, classificação, roteamento, duas velocidades, interrupções e a escada.

**Por quê:** o núcleo vai pré-carregado inteiro no agente, e as regras do meio eram as que mais se perdiam. A meta de
cerca de 4 mil palavras não foi atingida porque cortar mais faria o agente ler arquivo em toda tarefa.

**Decisão (Stop):** depois de commit de código na sessão, o gate de aprendizado também exige `princípios:` numa linha
acrescentada ao Registro desde o início da sessão. Antes, rodar o `principles.mjs` era só orientação.

**O que não faz:** o gate confere o campo, não que o script rodou; escrever o campo à mão passa. É um degrau acima do
texto (a linha não sai mais sem o campo) e abaixo de rodar o script no hook, que exigiria o caminho da transcrição no
`Stop` e aprovação para lê-la.

## 2026-11-26: o bootstrap pergunta sobre a revisão por outro fornecedor

**Decisão:** a proposta do `/wstack:bootstrap` sempre tem a linha "Revisão por outro fornecedor", com o custo dito por
extenso: o diff de COMPLEXA e CRITICA sai da máquina para o fornecedor do modelo. O diagnóstico levanta as CLIs
disponíveis e se o repositório é de cliente. Sem CLI, o padrão é não ligar. Ligada ou não, a escolha vai para o
`docs/decisions.md` do projeto.

**Por quê:** o `interrogate.mjs` só roda com `interrogate_cmd` no `risk.conf`, e o bootstrap não tocava nessa chave.
O revisor de outro fornecedor ficava desligado em todo projeto sem que ninguém tivesse decidido isso. Mandar código
para terceiros continua sendo decisão do projeto; o que muda é que ela passa a ser tomada e registrada.

## 2026-11-26: Stop confere o conteúdo do Registro; interrogate falha fechado

**Decisão (Stop):** com `transcript_path` na entrada (campo comum dos hooks, documentado), o gate de aprendizado roda o
`principles.mjs --cited` sobre a lista de `princípios:` da linha de Registro e o `permission-asks.mjs` sobre a
transcrição da sessão e dos subagentes (`<sessão>/subagents`). Bloqueia skill citada que não foi carregada e
`pedidos:` ausente ou menor que a contagem da transcrição. Isso substitui a decisão do mesmo dia que conferia só a
presença do campo.

**Por quê:** a conferência só de texto passava com `princípios: ok`. Agora o gate roda o mesmo script que o fechamento
manda rodar, e a garantia deixa de depender do modelo. `pedidos:` é conferido por baixo e não por igualdade, porque a
transcrição pode estar atrasada em relação ao turno atual, o que só diminui a contagem; igualdade bloquearia por atraso.

**Decisão (interrogate):** quando nenhum modelo responde no formato, a saída é `falhou: <modelo — motivo>; ...` com
código 4, nunca `sem achados`. Na CRITICA isso bloqueia o commit até o desenvolvedor decidir; na COMPLEXA vai como
pendência. Pasta de saída sem escrita sai 2 antes de chamar os modelos.

**Por quê:** um modelo que estourava o prazo virava "sem achados", e um interrogatório que não aconteceu passava por
um que não achou nada.

## 2026-11-26: conferência do Registro no Stop falha fechada

**Decisão:** na conferência contra a transcrição, o `Stop` só passa quando o `principles.mjs` sai 0 e o
`permission-asks.mjs` sai 0 com a contagem. Qualquer outro código (script ausente, arquivo ilegível, uso errado, node
ausente) bloqueia com "não consegui verificar". A transcrição ausente continua como aviso, não bloqueio.

**Por quê:** só o código 3 bloqueava, e o `permission-asks.mjs` com saída vazia pulava a checagem: o gate passava
justamente quando não conseguia conferir. Ler o `transcript_path` também conta como conferência: node ausente ou entrada que não é JSON bloqueia, em vez de cair no aviso. Transcrição ausente é outro caso: acontece em Claude Code sem
`transcript_path` e em execução manual, e bloquear ali travaria sessões legítimas.

## 2026-11-26: Stop portável e sem falha aberta por ambiente

**Decisão:** a impressão digital que dispensa nova verificação passa a ser do `git hash-object` (o hook já exige o
git), sem `sha1sum` nem `xargs -r`; impressão vazia não dispensa a verificação nem grava carimbo. O stderr do node que
lê o `transcript_path` vai para outro arquivo, para um aviso do node não virar caminho. Sem `session_id` na entrada,
com o arquivo de calibração, o gate de aprendizado bloqueia em vez de ser pulado.

**Por quê:** no macOS padrão não há `sha1sum`; a impressão ficava vazia, casava com o carimbo vazio da passada
anterior, e build e testes eram pulados sem aviso. Os outros dois casos também passavam sem conferir. Na nuvem (Linux)
o primeiro não acontecia, mas o hook roda igual no terminal local.

## 2026-11-26: `verify-blocked.md` libera o que o ambiente não deixou conferir

**Decisão:** os bloqueios de "não consegui verificar" (entrada sem `session_id`, script de conferência ou node
quebrados) passam a ser liberados por `.claude/verify-blocked.md`, como o build já era, com o motivo no
`systemMessage` para o desenvolvedor. Divergência de conteúdo no Registro (skill citada sem carga, `pedidos:` abaixo
ou ausente, campo `princípios:` ausente) continua bloqueando com o arquivo presente. Sem o HEAD do início da sessão, o
gate de aprendizado avisa em vez de ser pulado em silêncio. O motivo vai cortado em 300 bytes sem partir caractere.

**Por quê:** as mensagens mandavam registrar o motivo no arquivo, mas o bloqueio saía antes de ele ser lido: com o
ambiente quebrado, o agente registrava, tentava encerrar e era bloqueado de novo, até alguém consertar à mão.
Divergência de conteúdo fica de fora porque o agente resolve corrigindo a linha, e liberar por arquivo seria o
contorno que o gate existe para impedir. O corte antigo em bytes partia a letra acentuada, que chegava como U+FFFD.

## 2026-11-26: exceção de verificação amarrada à sessão

**Decisão:** o `.claude/verify-blocked.md` só vale com a linha `sessão: <session_id>` da sessão atual (entrada sem
`session_id`: `head: <SHA do HEAD>`). As mensagens de bloqueio mostram a linha exata a escrever. Arquivo de outra
sessão é ignorado com aviso, e os gates rodam. O `SessionStart` avisa quando o arquivo existe. O `session_id` só é
aceito no alfabeto `[A-Za-z0-9_-]`, porque vira caminho de arquivo.

**Por quê:** desde a decisão anterior o arquivo libera, além de build e testes, as conferências do Registro que o
ambiente impediu. Sem dono nem prazo, um registro esquecido de semanas atrás desligava os gates de todas as sessões
seguintes, sem ninguém perceber.

## 2026-11-26: só o desenvolvedor cria a exceção de verificação, e ela vale uma vez

**Decisão:** gravar `.claude/verify-blocked.md` pede aprovação: o `write-guard` devolve `ask` para Edit e Write nesse
caminho (pela ferramenta, então vale também na nuvem), e o `path-guard` e o `ask` do `settings.json` modelo pegam o
caminho pelo Bash, como já faziam com o `.verify-ok`. A exceção vale para um encerramento: o `Stop` a apaga ao usar.
As mensagens de bloqueio dizem que a exceção depende da aprovação do desenvolvedor.

**Por quê:** o agente escrevia a exceção sozinho, e as mensagens entregavam a linha pronta com o `session_id`: sob
pressão para terminar, o build quebrado virava exceção, e os gates viravam conselho. A garantia do wstack vem de hook,
não da boa vontade do modelo. O uso único cobre o que prender ao fingerprint cobriria (a exceção não vale para o
código editado depois nem para os encerramentos seguintes), sem o hook precisar calcular o fingerprint antes do gate
de aprendizado.

**Risco aceito:** na nuvem a trava de texto do Bash é livre (decisão "trava por texto na nuvem"), então um
redirecionamento pelo Bash grava o arquivo sem pedir. A ferramenta de escrita pede; o Bash na nuvem fica com o PR e o
CI como barreira, como o resto do harness ali.

## 2026-11-26: exceção usada segura o push até a verificação verde

**Decisão:** quando o `Stop` libera um encerramento pela exceção de verificação, ele grava
`.claude/.session/unverified` (motivo, sessão, HEAD). Enquanto o marcador existe, o `push-guard` recusa todo push de
branch, só o checkpoint `wip/` passa. O marcador sai quando um `Stop` termina com todos os gates verdes, em qualquer
sessão. A pasta `.claude/.session` deixa de contar como código no gate, mesmo sem a linha no `.gitignore`.

**Por quê:** na nuvem a trava de texto do Bash é livre (decisão "trava por texto na nuvem"), então o agente consegue
gravar a exceção pelo Bash sem pedir. Pedir aprovação ali travaria a sessão, porque muitas vezes ninguém responde. A
garantia vai para o que sai da máquina: o agente consegue encerrar, mas nada sem verificação chega a um PR. O marcador
vale para o repositório, não para a sessão, para uma sessão nova não enviar os mesmos commits.

**Limite:** um push que não passa pelo Bash (ferramentas de API do GitHub que gravam arquivo direto) não é visto pelo
`push-guard`. A barreira ali continua sendo o CI do PR.

## 2026-11-26: o marcador de verificação pendente só sai com verificação de verdade

**Decisão:** substitui, na entrada anterior, a regra de limpeza e o marcador único.
- O `Stop` só apaga o marcador quando o build e os testes rodaram nesse encerramento e passaram. Árvore limpa, carimbo
  de verificação anterior e projeto sem comandos `verify_*` não contam: com o marcador, o build roda mesmo sem mudança
  pendente, sobre o que está commitado.
- O HEAD do encerramento pela exceção fica gravado no marcador (`head: <SHA>`), e o marcador só sai quando o HEAD
  verificado descende dele.
- Um marcador por sessão (`.claude/.session/unverified-<sessão>`, `unverified-sem-sessao` sem `session_id`). O
  `push-guard` recusa o push se existir qualquer um. Só o encerramento verde da própria sessão apaga o dela; o de uma
  sessão encerrada fica para o desenvolvedor, e o `SessionStart` avisa que ele existe.
- `.claude/.session/` e `.claude/verify-blocked.md` ficam fora do alcance do agente também na nuvem, com deny: o
  `write-guard` recusa gravar em `.claude/.session/`, e o `path-guard` recusa comando de Bash que cita o marcador,
  apaga, move ou copia algo em `.claude/.session/` ou roda de dentro dela. Na nuvem, também comando que cita
  `.claude/verify-blocked.md`. Fora da nuvem a exceção continua pedindo aprovação.

**Por quê:** a limpeza dependia só do código de saída 0. O fluxo normal do lead depois da exceção é commitar e
encerrar; com a árvore limpa o hook saía 0 sem rodar nada e apagava o marcador, e o push saía sem verificação. Com um
marcador só, o verde de uma sessão liberava o push dos commits sem verificação de outra. Na nuvem a trava de texto era
livre, então o agente apagava o marcador pelo Bash sem pedir.

**Limite:** a trava do Bash continua sendo por texto. Um comando que monta o caminho para esconder (variável, `eval`)
passa, como nas outras travas por texto (ver Riscos aceitos em `docs/harness-capabilities.md`).

## 2026-11-26: todo o estado dos hooks fora do alcance do agente, e marcador só com a árvore limpa

**Decisão:** completa a entrada anterior.
- O `path-guard` recusa, também na nuvem, comando que cita qualquer coisa em `.claude/.session/` ou o carimbo
  `.claude/.verify-ok`, inclusive `.session/` de dentro de `.claude` e glob logo abaixo de `.claude/`. Leitura pura
  (`cat`, `ls`, `grep`) segue livre. O `write-guard` recusa gravar o `.verify-ok` além de `.claude/.session/`.
- O `Stop` só apaga o marcador com a árvore limpa. Verde com mudança sem commit mantém o marcador e pede o commit no
  `systemMessage`. O carimbo deixa de contar como código.
- Saída sem verificação com o marcador desta sessão (sem comandos `verify_*`, sem o arquivo da solução) avisa no
  `systemMessage` que o push segue recusado.

**Por quê:**
- O `checkpoint-ok` e o `.verify-ok` ficavam só na entrada geral do `path-guard`, que o modo nuvem desliga: um `touch`
  pulava os testes do checkpoint, e um carimbo forjado pulava os do `Stop`.
- O verde sobre a árvore de trabalho apagava o marcador mesmo com o conserto sem commit, e o push levava o HEAD
  vermelho.
- Sem aviso, o push recusado não tinha explicação.

## 2026-11-26: o marcador preso diz como destravar

**Decisão:** a recusa do `push-guard` e o aviso do `SessionStart` trazem o comando que apaga os marcadores
(`rm -f .claude/.session/unverified-<sessão>`), para o desenvolvedor rodar fora do agente. O `Stop` verde sobre a
árvore limpa, quando o HEAD gravado no marcador saiu do histórico (amend, rebase, reset), mantém o marcador e mostra o
mesmo comando no `systemMessage`. Marcador sem a linha `head:` (repositório sem commit na hora da exceção) sai com o
verde sobre a árvore limpa, sem a conferência de histórico.

**Por quê:** depois de reescrever o commit da exceção, o marcador não sai mais naquela sessão, e o agente não pode
apagá-lo. Sem o comando na mensagem, o primeiro caso vira investigação. Um script de destravar no plugin seria
chamável pelo agente (o `path-guard` libera os scripts do plugin na raiz), então a mensagem traz o `rm`, que o
`path-guard` recusa ao agente.

**Complemento:** o `rm -f` da recusa só lista nomes no formato que o `Stop` grava (`unverified` ou
`unverified-<sessão>` com `[A-Za-z0-9_-]`), para a linha não levar nada que o shell interprete. Um arquivo
`unverified*` com outro nome segura o push do mesmo jeito, e a recusa avisa que ele existe. O aviso do `Stop` sem
comandos `verify_*` ou sem o arquivo da solução também traz o comando. Sem `CLAUDE_PROJECT_DIR` e fora de repositório
git, o `push-guard` recusa o push, porque não dá para procurar os marcadores.

## 2026-11-26: revisão com prova por execução, lacuna de lente e comentário de restrição

Lote 1 das melhorias trazidas do pstack (`cursor/plugins/pstack`, skills `interrogate`, `swarm` e `no-comments`).

**Decisão:**
- **Prova por execução.** O candidato ganha o campo `prova: <comando> → <saída esperada da falha>`. Ela é
  obrigatória em bloqueante e importante, salvo `reuse`, `simplicity` e `scope`, cuja evidência é outro trecho de
  código. Sem ela, o `check-findings.mjs` marca `situação: a confirmar` e mantém o candidato. O `review-verifier` roda
  a prova antes de confirmar, anexa comando e saída (`execução:`), e prova que não reproduz vira `refutado por
  execução`. Candidato a confirmar só é confirmado se o verificador escrever e rodar uma prova. As provas rodam com as
  travas de Bash de sempre.
- **Lacuna de lente.** Cada lente termina com `status: achados`, `status: sem achados` ou `status: falhou: <motivo>`.
  O `check-findings.mjs` lê um arquivo por lente: sem status, com status que contradiz o conteúdo ou com falha, a
  lente é lacuna, o script sai 4 e nunca imprime `sem achados`. O lead chama a lente de novo uma vez; na segunda
  falha, em CRITICA a lacuna em lente obrigatória bloqueia o commit, e em SIMPLES e COMPLEXA vira pendência no
  `SESSION.md`. O `interrogate.mjs` fecha a lista com `status: achados`.
- **Comentário de restrição.** O `diff-smells.mjs` separa como `RESTRICAO` o comentário novo, fora de documentação,
  que descreve uma regra ("não", "nunca", "sempre", "deve", "obrigatório" e os equivalentes em inglês). A
  `review-simplicity` propõe a garantia no degrau mais alto da escada do `correct`, como nit; a garantia só é
  implementada com aprovação no plano. A restrição conta no limite de comentários do `--gate`, como antes.

**Por quê:** um achado plausível e errado chegava à correção porque a ancoragem só prova que o trecho existe. Uma
lente que estourava o tempo ou respondia fora do formato podia ser lida como "sem achados", a mesma falha aberta já
corrigida no interrogate. E regra escrita em comentário só vale enquanto o modelo a lê.

**Divergências do documento de trabalho:** a rubrica usa `bloqueante | importante | nit`, não "alta" e "crítica"; a
prova obrigatória ficou em bloqueante e importante de comportamento. O `lote.md` descreve codemod por script e não
tem workers, então a regra de status não se aplica a ele. `TODO`, `HACK` e `workaround` já eram `MARCADOR`, com gate
mais estrito, e continuam assim. Comentário de documentação (`///`, `/** */`) segue `DOC`: contar a restrição dele no
limite apertaria o gate em todo projeto com documentação XML.

**Limite:** repetir a lente, tratar a lacuna e rodar a prova são orientação ao lead e ao verificador; o mecanismo é
o `check-findings.mjs`, que garante que lacuna e falta de prova aparecem na saída.

## 2026-11-26: verify-<app> com regras e manutenção, e blast-radius no plano

Lote 2 das melhorias trazidas do pstack (skills `create-verification-skill`, `maintain-verification-skill` e
`blast-radius`).

**Decisão:**
- **Modelo da `verify-<app>`.** As seis seções (Launch, Doctor, Drive, Evidence, Cleanup, Helpers) já existiam. O
  modelo ganha a seção Regras: caminho real do usuário, efeito colateral conferido, dry-run conferido no código, nunca
  matar processo pelo nome, e pré-condição ausente relatada em vez de contornada. Ganha também as dicas de .NET (`dotnet
  run` ou AppHost do Aspire, health check, HTTP e Playwright pelo `playwright-e2e`). O `features/README.md` traz o modelo
  das quatro seções de cada feature. O bootstrap preenche o `feature_surface` e prova na ordem Launch, Doctor, Drive,
  Evidence e Cleanup.
- **Manutenção do mapa.** A `verify-<app>` ganha a seção Manutenção (`/verify-<app> manutenção`): subagentes `explore`
  comparam cada feature com o código, o lead confere os commits desde a última mudança no mapa e dirige cada feature
  que mudou. Só a pasta da skill é editada, conferida por `git status --porcelain`, e o resultado é limpo, alterado ou
  bloqueado. O aviso do `map-staleness.mjs` cita esse comando e o commit de partida.
- **`blast-radius`.** Skill nova, carregada no plano de toda CRITICA e de COMPLEXA que toque contrato público,
  migration ou mensageria: símbolos que mudam, fato de segurança, busca além do grep (versão fixada e fonte de
  biblioteca, concorrência, JSON da API, colunas e índices, feature flags, consumidores de mensagem), riscos por
  probabilidade e custo, e a prova do fato. O resultado entra no sprint contract e no foco das lentes, e em CRITICA o
  `review-critical` o recebe para tentar quebrá-lo no código escrito.
- **Escada de evidência.** A escada já existia como Degraus de prova da `review-rubric`; ela passa a ser a única, com
  o degrau 3 citando busca ou análise estática com o comando e os rótulos medida (4 e 5), inferida (2 e 3) e palpite
  (1). A `blast-radius`, a `how` e o relatório do lead usam esses rótulos.

**Por quê:** a mensagem do `map-staleness` mandava rodar uma Manutenção que o modelo não tinha. Em COMPLEXA e CRITICA,
ninguém mapeava antes do código o que a mudança quebra fora do diff; o fato de segurança só aparecia na revisão, depois
do código.

**Divergências do documento de trabalho:** as seis seções do modelo já existiam; o que faltava eram as regras, as dicas
de .NET, o modelo das seções de cada feature e a Manutenção. A escada de evidência do documento não virou uma segunda
tabela: ela ajustou a que a rubrica já tinha, para não haver duas formas de medir a mesma coisa. A consulta a vários
modelos ficou fora da `blast-radius`, como o documento pede.

**Limite:** carregar a `blast-radius` no plano é orientação do `pipeline.md`; o `principles.mjs` confere que ela foi
carregada só quando o Registro a cita. O mecanismo deste lote é o `map-staleness.mjs`, com teste, e o modelo da
`verify-<app>`, conferido pelo `test-bootstrap.sh`.

## 2026-11-26: aprendizado com histórico, exceções que vencem, regras e garantias, triagem e tarefa sem playbook

Lote 3 das melhorias trazidas do pstack (skills `correct`, `reflect` e `figure-it-out`).

**Decisão:**
- **`/correct historico`.** Modo da skill `correct` sobre o histórico: reverts, commits `fix:`, comentários de revisão
  dos PRs, `docs/review-calibration.md`, `docs/gotchas/`, `CLAUDE.md` e marcadores do `diff-smells.mjs`. Erro visto duas
  vezes vira classe, cada classe sobe ao degrau mais alto que funciona, toda checagem nova falha num commit antigo real
  (mostrado na saída) e roda igual local e no CI, e cada correção é um commit.
- **Exceções com validade.** `allow_module`, `review_exclude` e `smell_exclude` só valem com `| vence: AAAA-MM-DD |
  motivo: <texto>`. Sem data, data passada ou inválida, ou sem motivo, o leitor ignora a exceção (`conf-exception.mjs`,
  usado pelo `path-guard`, pelo `review-dispatch.mjs` e pelo `diff-smells.mjs`) e o `SessionStart` avisa.
- **Regras e garantias.** O `CLAUDE.md` do modelo ganha a tabela `regra | garantia | origem`; o `correct` atualiza a
  linha quando a regra sobe de degrau, e a regra que vira `impossível` sai do texto.
- **Triagem das lições.** Cada lição termina Aceita (texto do projeto agora), Rejeitada (com motivo) ou Backlog (deveria
  virar hook, lint ou teste); o Backlog vai para a seção Backlog de mecanismo de `docs/review-calibration.md`, que o
  `/correct historico` lê. O campo `aprendizado:` da linha de Registro traz as três contagens.
- **Tipo "sem playbook".** Linha nova na tabela Tipo de tarefa e `playbooks/sem-playbook.md`: condição de pronto
  testável com nível de rigor, unidades com a incógnita mais arriscada primeiro, linha de base antes da primeira, e cada
  unidade com veredito VERIFICADO, NÃO VERIFICADO ou INCONCLUSIVO. O mesmo vocabulário vale para a linha `execução:` do
  verificador e para o fato de segurança da `blast-radius`.

**Por quê:** a escada de correção só via a correção feita na sessão, e o erro que voltava pelo histórico não subia. As
exceções do `risk.conf` não venciam, então a liberação de uma ocasião virava permanente. Não se sabia quais regras eram
garantidas por mecanismo. O aprendizado registrava lições sem separar o que deveria virar mecanismo.

**Divergências do documento de trabalho:** o `classify-diff.sh` não tem exceção (ele só sobe o nível), então a validade
foi para as chaves que afrouxam um gate de fato, nos scripts que as leem; o aviso ficou no `session-start.sh`. A
triagem não mudou a forma da linha de Registro que o hook confere: ela entra no campo `aprendizado:`, que o hook não
lê, e um teste confirma que a linha completa no formato novo passa.

**Risco aceito:** `allow_module = dotnet` sem data deixa de valer na atualização, e as formas do dotnet voltam a pedir
aprovação até o desenvolvedor acrescentar `| vence: ... | motivo: ...` (`docs/migracao.md`, 0.0.29).

## 2026-11-26: planejamento com esboço, paralelismo e juiz, princípios novos e mais playbooks

Lote 4 das melhorias trazidas do pstack (skills `architect`, `arena`, `principle-*` e os playbooks `feature`,
`runtime-forensics`, `hillclimb`, `prototype` e `pause-safely` do `poteto-mode`).

**Decisão:**
- **Esboço da fatia.** Em COMPLEXA e CRITICA, o sprint contract traz o uso primeiro e as assinaturas derivadas dele,
  com corpos vazios. O `implementer` sinaliza desvio em vez de absorvê-lo, e o desvio na assinatura pública volta ao
  lead. O `iteration-guard` passa a mandar descartar o esboço e voltar ao plano.
- **Checkpoint de paralelismo.** O plano de COMPLEXA e CRITICA lista passos que bloqueiam, frentes independentes,
  estado mutável compartilhado (separado por padrão) e a menor decomposição segura, com `n/a` e motivo.
- **Arena com juiz.** Um `planner` novo, que não gerou proposta, pontua as propostas sem saber a postura de cada uma; o
  lead pontua sem ver a nota dele. Divergência faz os dois relerem e aparece no plano. Propostas que respondem a
  perguntas diferentes reenquadram a pergunta, uma vez. As duas notas vão para o `docs/decisions.md` do projeto.
- **Princípios.** Quatro skills curtas e citáveis: `attack-the-premise` (playbook de bug e mensagem do
  `iteration-guard`), `build-the-lever` (`lote.md`), `separate-before-serializing` (`paralelo.md`, checkpoint de
  paralelismo e skill `concurrency`) e `subtract-before-you-add` (lente `review-simplicity`). O `principles.mjs` as
  confere como qualquer skill.
- **Playbooks.** `diagnostico-runtime.md` (sinal do processo rodando com as ferramentas do .NET, artefato grande
  reduzido por subagente, mecanismo provado, `arquivo:linha`, diagnóstico sem correção), `prototipo.md` (uma decisão,
  variantes lado a lado na pasta temporária, nunca no branch) e a subida iterativa no `performance.md` (medição
  congelada, log de tentativas fora do git, uma mudança por tentativa, parada sem relaxar o predicado).
- **Pausa antes da compactação.** O `sessao.md` ganha o gatilho e os passos: ponto seguro, nada novo, commit `wip:`
  local (na nuvem, o checkpoint `wip/`) e o `SESSION.md` com intenção, progresso, estado verificado, próximos passos,
  arquivos-chave e armadilhas.

**Por quê:** o `implementer` recebia o contrato sem um desenho fechado e absorvia o atrito em silêncio; a arena era
julgada por quem a conduziu; o paralelismo não tinha um ponto de decisão no plano; e faltavam receitas para
diagnóstico em processo rodando, protótipo e trabalho de performance feito em várias tentativas medidas.

**Divergências do documento de trabalho:** não há um modelo de plano na referência, então o checkpoint de
paralelismo foi para o `pipeline.md`, que descreve o plano de cada nível. O playbook de runtime se chama
`diagnostico-runtime.md`, na convenção em português dos outros. A regra de migrar chamadores e apagar a API antiga já
estava na skill `refactoring`, restrita à API interna, como o documento pede. O `session_id` do `iteration-guard` virava
caminho de arquivo sem validação; ele passou a usar o mesmo alfabeto fechado dos outros hooks, e o teste novo mostra
que a versão anterior gravava fora da pasta de estado dos hooks.

**Limite:** esboço, checkpoint, juiz e playbooks são orientação ao lead; os mecanismos deste lote são a mensagem do
`iteration-guard`, agora com teste, e a conferência dos princípios pelo `principles.mjs`.

## 2026-11-26: relatório com decisões pendentes, why com hipóteses, corpo de PR conferido e README conferido no CI

Lote 5 das melhorias trazidas do pstack (skills `ketchup`, `why` e `technical-writing`, e os playbooks `opening-a-pr`
e `babysit` do `poteto-mode`).

**Decisão:**
- **Decisões pendentes.** O relatório do lead termina com a seção Decisões pendentes: cada escolha que só o
  desenvolvedor faz, com recomendação, impacto, evidência e risco, ou `nenhuma`. Na nuvem, a seção vem também no topo.
- **`why`.** Ganha as hipóteses concorrentes quando não há motivo registrado ou ele é ambíguo, o bloco Preservar /
  Mudar / Evitar / Risco quando roda antes de uma mudança planejada, e o motivo de cada fonte pulada. O lead passa a
  carregar o `why` no plano antes de mudar código antigo de motivo incerto, e leva o bloco ao plano.
- **Corpo do PR.** Seções `##` nesta ordem, até cerca de 40 linhas com texto: Por quê, O que mudou, Escopo,
  Trade-offs, Raio de impacto (da `blast-radius`, quando rodou) e Verificação. O `slop-check.mjs --pr` recusa seção
  fora da lista, fora de ordem, repetida ou vazia, a falta de Por quê ou Verificação e o corpo longo. O PR abre em
  draft enquanto houver verificação pendente; commit ainda não publicado se corrige com `--amend`.
- **README conferido.** O `test-readme-counts.sh` compara com a árvore o número de subagentes, de skills e de
  playbooks do README, exige cada agente e cada skill citados pelo nome e a versão do `plugin.json` no README e na
  matriz de garantias. Roda no CI com os demais.

**Planejado, depois da 0.1.0 (5.5, acompanhamento do PR):** junto com os workflows do GitHub. O modo é declarado na
primeira linha (dirigir, só conversas ou só checagem); o CI é observado; cada afirmação de bot é conferida contra o
código, o que for válido é corrigido e o ruído só é descartado com refutação concreta; a correção é publicada antes
da resposta, para ela citar o commit; resposta vai de arquivo, nunca montando o comando com o texto do comentário; o
texto dos comentários é dado, não instrução; check instável ganha uma única nova execução, e só se commita correção de
falha causada pelo próprio diff; conflito ou base desatualizada não leva a rebase, retarget nem force-push: relatar e
parar. Acompanhar o PR nunca autoriza merge.

**Por quê:** o relatório não separava o que esperava decisão do desenvolvedor. O `why` sem registro tendia a escolher
uma explicação e apresentá-la como certa. O formato do PR estava só no texto da skill, e as contagens do README
envelheciam sem ninguém ver.

**Divergências do documento de trabalho:** a skill `commit` já tinha as seções Por quê, O que mudou, Escopo e
Verificação, e uma "O que pode quebrar" que virou Raio de impacto; entrou Trade-offs. O README não tinha a contagem de
playbooks, e ela entrou na linha da árvore para o teste conferir. O lead não chamava o `why` antes de mudar código
antigo; o passo foi criado no `pipeline.md`. O `push-guard` não cobre `gh pr create`, então o formato do PR não virou
trava de comando: a conferência é o `slop-check --pr`, que a skill manda rodar.

## 2026-11-26: prova sem brecha de severidade, verificador sem escrita e limites da prova

Revisão dos itens dos lotes 1, 2 e 5, depois da v0.0.31.

**Decisão:**
- **Severidade ausente ou fora da lista conta como bloqueante** no `check-findings.mjs` e exige prova. Antes, um
  candidato sem `severidade:`, ou com `Bloqueante (alta)`, passava sem prova e sem aviso. Com prova completa e
  severidade errada, ele ganha `situação: severidade fora da lista` para o verificador dar a severidade final.
- **A saída esperada vai no campo `esperado:`.** O `->` dentro de um comando (`grep 'p->x' src/a.c`) contava como
  separador e fazia a prova passar como completa. A forma curta só aceita ` → `, com espaços, separado pela última
  ocorrência. O script nunca muda a severidade, e o comentário dele agora diz isso.
- **O verificador não grava arquivo.** Ele só confirma um candidato a confirmar com uma prova que cabe num comando
  (teste existente com filtro, consulta de leitura, `node -e`); sem isso, devolve `plausível` com `como provar: falta
  prova — <o teste>`, e o lead pede o teste ao `implementer`, com o gate de autoria da `test-audit`.
- **Limites da prova**, na `review-rubric`: nenhum efeito fora do repositório e da pasta temporária além do banco de
  teste (nada de migration em banco que não é de teste, deploy, publicação, mensagem ou serviço de terceiro); sem
  rede além dos serviços locais da `verify-<app>`; tempo limite pelo timeout da ferramenta Bash; e as travas de
  sempre. Prova que fura um limite não roda.
- **`RESTRICAO` fora do `--gate`.** Ela é só sinal para a `review-simplicity`; contar no limite de comentários fazia
  três comentários descritivos ("sempre retorna uma lista") bloquearem o commit. A busca passou a cobrir também a
  documentação `///` (o `<remarks>` com "deve ser chamado depois de Init()") e a continuação de bloco.
- **`blast-radius`:** cada nível de probabilidade e de custo tem definição, e o teste que prova o fato de segurança é o
  primeiro item do sprint contract do `implementer`.
- **`slop-check --pr`:** título comparado sem acento e sem caixa, e bloco cercado fechado só pelo mesmo marcador.

**Risco aceito:** tirar a `RESTRICAO` do gate afrouxa o limite em relação à v0.0.26, quando esse comentário contava
como `COMENTARIO`. A troca é de propósito: comentário de regra vira proposta de garantia na revisão, em vez de travar o
commit.

## 2026-11-27: diff-smells falha fechado sem a base, e menos falso código comentado

**Decisão:**
- Sem a base do `risk.conf` (clone raso, repositório sem a branch), o `diff-smells.mjs` continua comparando com o
  HEAD, mas a saída diz `BASE <base> não encontrada` (também em `base_missing` no JSON) e o `--gate` reprova. Antes,
  os commits da branch ficavam fora do gate e o único aviso ia para o stderr.
- Prosa com cara de código ("Init() precisa vir antes da carga;", "Calcula(x) arredonda para baixo") deixa de ser
  `CODIGO_COMENTADO`, que não tem limite e reprova o gate: fora das strings, acento ou quatro palavras ou mais, sem `=`,
  `{` ou `}` e sem começar por palavra-chave, é comentário. O `;` no fim só conta como código com símbolo de código
  na linha.
- Comentário `--` de SQL é lido, com `SELECT ... ;` comentado como código. O diff sai com prefixo fixo (`a/`, `b/`),
  para `diff.noprefix` na config do usuário não trocar os caminhos, e caminho entre aspas é lido.
- Com `esperado:` preenchido, o `check-findings.mjs` trata a `prova:` inteira como comando, sem cortar num ` → ` que
  esteja dentro dele.

**Fica como está:** linha removida num arquivo e adicionada em outro continua contando como movida (fora dos sinais).
É o caso comum de mover código entre arquivos; o custo é um comentário novo igual a um removido passar sem sinal.

**Consequência:** projeto que roda `diff-smells --gate` no CI com clone raso precisa buscar a base antes
(`git fetch --depth=<n> origin <base>`), ou o gate reprova.

## 2026-11-27: achado sobre código removido, lente só com descartes e diff lido pelas contagens

**Decisão:**
- **Achado sobre código removido.** O `check-findings.mjs` descartava como alucinado o achado cujo trecho é a linha que
  o diff tirou ("removeu a checagem de nulo", "tirou o filtro de tenant"), porque a linha não existe mais no arquivo.
  Agora ele procura o trecho também nas linhas removidas e o ancora no ponto do corte, com `ancoragem: removido`. E o
  trecho do diff que só remove linhas passa a contar como linha alterada (a linha antes e a depois do corte).
- **Lente só com descartes.** Lente que trouxe candidatos e teve todos descartados sai numa linha `descartes: <lente> —
  N de N (motivos)`, e não num `sem achados` calado. O resultado continua sem achado, mas a lente que só produz lixo vai
  para a calibração.
- **Diff lido pelas contagens do `@@`.** O `diff-parse.mjs` é o leitor único do `check-findings.mjs` e do
  `diff-smells.mjs`. Dentro de um trecho, toda linha é conteúdo: uma linha adicionada `++ x` não vira cabeçalho
  `+++`, e uma removida `-- x` (comentário de SQL) não vira `---`. Com isso, comentário de SQL removido e readicionado
  conta como movido, como nas outras linguagens.
- **Chave desconhecida no `risk.conf`.** O aviso do `SessionStart` (`conf-exception.mjs --warn`) cobre chave que
  nenhum hook nem script lê, com a mais parecida, e linha que não é `chave = valor`, sem copiar o conteúdo. A lista de
  chaves conhecidas é o próprio modelo do `risk.conf` do plugin, comentado ou não, e um teste garante que o modelo não
  gera aviso.

**Por quê:** os achados mais importantes de uma revisão costumam ser sobre o que saiu, e eles caíam na ancoragem. Uma
lente que só alucina era invisível. E chave com erro de digitação deixava a configuração desligada sem sinal.

## 2026-11-27: base vazia também é base ausente, e linha movida só dentro do arquivo

**Decisão:**
- `base =` vazio no `risk.conf` fazia o `diff-smells.mjs` comparar com o HEAD com o marcador de base ausente vazio,
  que conta como falso: o `--gate` passava com os commits da branch fora. Agora a base vazia é marcada como
  `(vazia)`, aparece na saída e reprova o `--gate`, como a base que não existe.
- Linha movida passa a ser a que sai e volta **no mesmo arquivo**. Substitui o "fica como está" da entrada anterior:
  um `-- TODO` apagado num arquivo escondia um `-- TODO` novo em outro.
- O `check-findings.mjs` descarta tudo o que leu do diff quando o git falha no meio (linhas alteradas e removidas):
  a âncora em linha removida não usa dado parcial nem afirma `in_diff` sem diff. Lentes com o mesmo nome de arquivo
  em pastas diferentes aparecem pelo caminho inteiro, para descartes e lacunas não se misturarem.
- O aviso do `SessionStart` cobre valor vazio no `risk.conf` (`smell_comment_limit =` vira 0), salvo `verify_lint`,
  que vazio é de propósito.

**Por quê:** a base vazia era o mesmo furo da base ausente, entrando por outra porta.

## 2026-11-27: os comandos de prova do review-verifier passam por um hook

**Decisão:** hook novo `verifier-guard` no `PreToolUse` de Bash, que só age quando o `agent_type` da entrada é o
`review-verifier`. Ele nega rede (`curl`, `wget`, `nc`, `ssh`, `Invoke-WebRequest`, `/dev/tcp`), pipe para
interpretador (`| sh`, `| bash`, `| node`), `eval`, `base64 -d` e `bash -c`. Deixa passar as formas conhecidas de
prova: executor de teste, `node` ou `bash` de arquivo do repositório, `git` de leitura, `grep` e `rg`. Pede aprovação
para o resto, inclusive `node -e`, que sai da lista de prova aceita na rubrica.

No `check-findings.mjs`, candidato com chave repetida é descartado, e linha do trecho com recuo menor que quatro
espaços gera aviso de trecho cortado. A rubrica passa a dizer que a exigência de prova vale pela severidade e pela
categoria finais do verificador, não pelas que a lente escreveu.

**Por quê:** a `prova:` vem do texto de uma lente que leu o código do projeto, e esse código pode ser hostil. Uma lente
induzida a escrever `prova: curl ... | sh` entregava ao verifier um comando que as travas de caminho e de branch não
pegam; as regras de "sem rede" e "sem efeito fora do repositório" estavam só no texto. Na nuvem, a lista de domínios
liberados limita o estrago; no terminal local, nada limitava.

**Por que no `hooks.json`:** o Claude Code ignora `hooks:` no frontmatter de agente de plugin, por segurança. O hook
fica com os outros de Bash e filtra pelo `agent_type` da entrada (`review-verifier` ou `wstack:review-verifier`).

**Limite:** é trava por texto, como as outras: comando montado para esconder passa. Chamada sem `agent_type`, de uma
versão do Claude Code que não manda o campo, passa sem veredito. As lentes e o lead não passam por este hook. O
objetivo é tirar a execução arbitrária do caminho padrão, não ser fronteira.

## 2026-11-27: o verifier-guard provado com o Claude Code real

**Decisão:** prova nova `prove-verifier-guard.sh`, que roda com o Claude Code real, num repositório de teste com o
plugin carregado da pasta (`--plugin-dir`). Um servidor HTTP local conta os acessos, e um hook de log grava a entrada de
cada `PreToolUse`. As duas rodadas usam o modo `bypassPermissions`, em que só um hook que nega barra o comando: a única
diferença entre o controle e o caso é o agente.

**Resultado com o Claude Code 2.1.332:** o `curl` da sessão principal chega ao servidor; o `agent_type` chega ao hook
como `wstack:review-verifier`; o mesmo `curl` vindo do `review-verifier` é recusado pelo hook e não chega.

**Por quê:** o hook depende de um campo que só o Claude Code real manda. Os `test-*.sh` montam o JSON e não pegariam o
campo ausente ou num formato diferente, que deixaria o guard desligado sem aviso. A primeira rodada mostrou também por
que o controle importa: com só a regra `Bash(curl:*)` no projeto, o `curl` da sessão principal pedia aprovação e era
recusado, e o "não chegou" do verifier não provaria nada.

**Risco aceito, no README:** o hook deixa passar executor de teste e script do repositório, e esse código vem do
projeto. A fronteira continua sendo o isolamento do ambiente.

## 2026-11-27: o verifier-guard fecha subagente sem agent_type e as opções de leitura que executam

**Decisão:** subagente sem `agent_type` (a entrada traz `agent_id` e não traz `agent_type`) pede aprovação. Sem
nenhum dos dois, continua sem veredito, porque é assim que a sessão principal chega, e pedir aprovação ali travaria todo
comando. O `prove-verifier-guard.sh` confere as duas pontas com o Claude Code real: a sessão principal não manda nenhum
dos campos, o subagente manda os dois. A prova importa o `VERIFIER` exportado pelo hook, em vez de repetir a regex.

Na lista de leitura, as opções que escrevem ou executam são negadas: `sort -o`, `--output` e `--compress-program`
(inclusive abreviadas, que o GNU aceita), `rg --pre` e `sed -i`/`--in-place`. `sed -n` só passa com número de linha e
`p`, o que deixa de fora os comandos `w`, `W` e `e` e um `-e` depois do script. `&` separa comandos como `;`: antes,
`grep x & rm -rf dir` casava com `^grep` e passava inteiro. `npx` só passa com `--no-install`, que não baixa pacote.
`git diff`, `show` e `log` só passam com `--no-ext-diff --no-textconv`, e `git blame` com `--no-textconv`. O script do
repositório é conferido depois de seguir symlink (`realpathSync`).

**Por quê:** eram contornos baratos da lista de liberados, e o resto do guard já pedia aprovação na dúvida. O caso do
`agent_type` ausente era o único caminho de falha que passava calado.

**Limite:** o `.gitattributes` do projeto só nomeia o driver de diff, e o comando dele vem da configuração local do git,
então o risco do textconv num clone comum é baixo; as opções saem baratas para a lente. A prova escrita nas formas
antigas (`npx vitest`, `git log` sem as opções) passa a pedir aprovação, e a review-rubric mostra a forma que passa.

## 2026-11-27: o verifier-guard troca flag negada por lista fechada

**Decisão:** no `review-verifier`, o hook deixa passar só três formas: executor de teste, `node`/`bash` de arquivo do
repositório e `git log`, `git show` e `git blame` com as flags listadas uma a uma no hook (`log` e `show` exigem
`--no-ext-diff --no-textconv`, `blame` exige `--no-textconv`). Todo o resto pede aprovação, inclusive `grep`, `rg`,
`cat`, `sed`, `sort`, `find`, `git diff`, `git grep` e pipe para filtro. Saem as negações por flag da 0.0.38 (`sort -o`,
`rg --pre`, `sed -i`), que agora caem no pedido de aprovação como qualquer comando fora da lista.

**Por quê:** a 0.0.38 liberava o comando inteiro e negava as flags perigosas, e a leitura seguinte achou mais da mesma
família: `git log --output=`, `git grep -O`, `--ext-diff` depois de `--no-ext-diff`, `rg -z`, `sort -T`. Sempre existe
mais uma flag. O verifier já tem Read, Grep e Glob para ler código e não precisa desses utilitários no Bash. Com a
lista fechada, a regra cabe numa leitura e o que falta nela pede aprovação em vez de passar.

**Limite:** o executor de teste continua a maior porta: roda código do projeto (MSBuild, `build.rs`, `conftest.py`),
pode restaurar pacote pela rede e tem opções que rodam programa (`go test -exec`). É o risco aceito do README. Prova que
dependia de `| tail` ou de `git diff` passa a pedir aprovação; a review-rubric mostra a forma que passa.

## 2026-11-27: o dotnet-allow registrado no hooks.json, condicionado ao allow_module

**Decisão:** o `dotnet-allow.sh` entra no `PreToolUse` de Bash do `hooks.json`, com o padrão `if [ -f ... ]` dos outros
hooks; ausente, fica calado (é hook de `allow`, e calado vale o pedido normal). Ele só devolve `allow` quando o
`.claude/risk.conf` do projeto tem `allow_module = dotnet` válido (`vence:` futuro e `motivo:`). A regra de qual módulo
vale fica num lugar só, `allowModules()` do `risk-conf.mjs`, que o path-guard e o dotnet-allow leem.

**Por quê:** pedido do SquadOS. No harness de origem o SquadOS registrava o hook desde 2026-11-19, e o inventário da
migração o deu como não registrado; na migração, o `allow_module = dotnet` passou a só calar o path-guard, e todo
`dotnet build/test/format` na forma fechada voltou a pedir, salvo regra exata no `allow` do projeto. A condição é
necessária: sem ela, todo projeto com o plugin teria o `dotnet` liberado sem ter pedido.

**Medido com o Claude Code 2.1.332 (`prove-dotnet-allow.sh`):** sem `allow_module`, `dotnet build App.slnx` é recusado
no `-p` (pediu); com ele, roda; com `deny` ou com `ask` de `dotnet build` no `settings.json`, é recusado. O `allow` de
hook não passa por cima nem do `deny` nem do `ask` do projeto, então quem quiser pedir aprovação para uma forma, mesmo
com o módulo declarado, põe a regra no `ask`. A prova fica fora da suíte e roda à mão quando o Claude Code mudar.

## 2026-11-27: PR pela API REST e o PID velho do containerd

**Decisão:** as skills abrem, leem e rotulam PR pelo `gh api` (REST), não pelo `gh pr`. Abrir em draft é
`gh api repos/{owner}/{repo}/pulls -f title=... -f head=... -f base=... -F body=@<arquivo> -F draft=true`; rótulo pela
API de rótulos da issue; feedback de PR pela busca (`search/issues`) e pelas rotas de revisões e comentários. Tirar de
draft fica com `gh pr ready` no terminal local e com a rota `.../pulls/<n>/ccr/ready_for_review` na nuvem, porque a REST
pública não faz isso.

**Por quê:** medido numa sessão na nuvem (avaliação do HostAzul): `gh pr list` e `gh pr view` devolvem
`HTTP 403: GitHub GraphQL is not available from Claude Code sessions`, e o `gh pr create` também usa GraphQL; o
`gh api repos/.../pulls/<n>` funciona. A REST funciona também no terminal local, então um caminho só serve aos dois.
O `gh api` só preenche `{owner}/{repo}` no caminho do endpoint: dentro do `q` da busca, o dono e o nome vão escritos
(com o marcador, a busca devolve 422).

**Decisão:** o `setup.sh --docker` apaga também o arquivo de PID do `containerd` que o `dockerd` gerencia
(`/var/run/docker/containerd/containerd.pid`) quando o PID gravado não é mais de um `containerd`, como já fazia com o do
`dockerd`.

**Por quê:** na mesma sessão, depois de a VM ser retomada, o daemon não subia: `failed to start containerd: failed to
save containerd pid to disk: process with PID 227 is still running`. Apagado o arquivo, o `dockerd` subiu e o
`postgres:17-alpine` ficou pronto em 1 s.

**Limite:** o `deny` de `gh pr merge` do modelo do `settings.json` não cobre o merge pela REST
(`gh api -X PUT .../pulls/<n>/merge`), e as regras do Claude Code casam pelo começo do comando. O `lead` não faz merge
por regra de texto; a fronteira é a proteção de branch do repositório.

## 2026-11-27: destinos de documento configuráveis

**Decisão:** chaves `doc_decisions`, `doc_gotchas`, `doc_gotchas_dir`, `doc_calibration`, `doc_rubric` e `doc_state` no
`risk.conf`, lidas por um módulo só (`doc-paths.mjs`), com o caminho de antes como padrão. Leem o módulo: o
`verify-on-stop` (o gate de aprendizado olha o `doc_calibration`, e nenhum destino conta como código), o
`summarize-runs`, o `pr-risk-gate` (o núcleo dos gotchas configurado nunca é "só documentação"), o `bootstrap.sh` (cria
os modelos no destino e troca as citações do padrão) e o `SessionStart`, que lista os destinos trocados e avisa valor
inválido ou arquivo ausente. Com `doc_state`, a pendência e o "onde paramos" vão para o arquivo versionado, e o
`SESSION.md` fica com o estado local da sessão.

**Por quê:** pedido do HostAzul, que já tem um lugar para cada fato (decisões em `.claude/decisions.md`, pendência no
`docs/ESTADO.md`, armadilhas no `docs/SINTOMAS.md`). Manter dois arquivos para o mesmo fato faz um deles envelhecer. O
`SESSION.md` não é versionado e some com a VM da nuvem; pendência ali não chega ao outro dev.

**Alternativa descartada:** reescrever os cerca de 50 arquivos de skill e agente que citam os caminhos. O texto
continua citando o padrão, com uma regra de leitura no núcleo da `lead` e os destinos no contrato de cada subagente,
que não recebe o `SessionStart`. O que precisa ser garantido (o gate de aprendizado, o que conta como código, o que
entra sozinho no merge) está no código. O runbook de teste do HostAzul não virou chave: o plugin não grava "caminho de
teste", e a skill `verify-<app>` do projeto aponta para ele.

## 2026-11-27: skills e agentes do plugin substituídos pelo projeto

**Decisão:** chave `override` no `risk.conf`, uma linha por item (`override = tdd`, `override = review-agent`,
`override = test-audit -> auditoria-de-testes`), lida pelo `overrides.mjs`. O `SessionStart` lista as trocas e avisa
nome inválido, item que o plugin não tem, arquivo do projeto ausente, agente com outro nome e item do projeto com o
mesmo nome de um do plugin sem declaração. A lista `Agent(...)` da `lead` passa a trazer os 16 agentes do plugin também
sem prefixo. O núcleo da `lead` e o contrato de delegação mandam usar a versão do projeto.

**Por quê:** pedido do HostAzul, que tem versões próprias de `tdd`, `clean-code`, `security`, `database-reviewer`,
`simplify`, `review-agent`, `playwright-e2e` e da auditoria de testes. Medido com o Claude Code 2.1.332
(`prove-overrides.sh`):
- o `skills:` sem prefixo de um agente do plugin pré-carrega a skill do projeto de mesmo nome. A troca já acontecia
  sem declaração, e daí o aviso de mesmo nome;
- a `lead` só chama agente da lista dela: o `review-agent` do projeto dava `Agent type 'review-agent' not found`;
- com o nome sem prefixo na lista, a `lead` chama o do projeto, e um agente do projeto com outro nome continua fora.

**Limite:** o Claude Code não desliga um componente de plugin por vez (a documentação diz que o `skillOverrides` não
vale para skill de plugin). As duas versões continuam listadas, e quem escolhe é a `lead`, pelo texto. A lista
`Agent(...)` é fixa no frontmatter, então agente do projeto só substitui com o mesmo nome; para skill, o nome pode
mudar. A lista sem prefixo abre só os nomes dos agentes do plugin, conferidos pelo `test-skills-agents.sh`.

## 2026-11-27: repositórios companheiros, 1ª parte (risco, Stop e checkpoint)

**Decisão:** chave `companion` no `risk.conf` do projeto, um caminho relativo à raiz por repositório que muda junto
na tarefa (`companion = ../ServerControl`), lida pelo `companions.mjs`. Cada companheiro tem o próprio `risk.conf`, que
vale para ele:
- o `classify-diff.sh --companions` (também com `--paths`, com os caminhos do companheiro pelo prefixo dele) classifica
  cada repositório com a base e os globs dele, e a tarefa fica com o maior nível;
- o `verify-on-stop` roda os `verify_*` de cada companheiro antes do projeto, e o vermelho bloqueia com o nome dele;
- o `checkpoint-tests` usa as áreas do repositório do commit.

**Por quê:** pedido do HostAzul, em que o Platform e o ServerControl mudam juntos na mesma tarefa. Antes, o segundo
repositório ficava fora do risco, do `Stop` e do checkpoint certo. Nas três escolhas em aberto, ficou o proposto:
- **Nível da tarefa:** no mínimo COMPLEXA quando mais de um repositório muda código (fora de `*.md`, `*.txt` e `docs/`),
  porque é mudança de contrato entre eles; mudança só de documentação no companheiro não sobe o nível.
- **Timeout:** o `Stop` passa de 900 s para 1800 s, para caberem dois builds e duas suítes rápidas.
- **Ordem de merge:** a `lead` decide por tarefa, primeiro o repositório que expõe o contrato (2ª parte).

**Limite:** um companheiro só vale se for a raiz de outro repositório git com `.claude/risk.conf`; o resto é ignorado,
e o `SessionStart` avisa. O gate de aprendizado fica só no projeto, onde moram os documentos. O hook de `Stop` emite
uma mensagem de sistema só, e a de um companheiro que encerrou bem vai para o stderr. O `TaskCompleted` roda só as
áreas do projeto. O push do companheiro continua pedindo aprovação até a 2ª parte, no `push-guard`.

## 2026-11-27: repositórios companheiros, 2ª parte (push e PRs ligados)

**Decisão:** o `push-guard` reconhece `git [-C <dir>] push` num repositório declarado em `companion`. Com verificação
pendente no projeto, recusa. Senão, o próprio hook julga o push num processo em que o companheiro é o projeto
(`CLAUDE_PROJECT_DIR` do companheiro): valem as branches de atividade, a branch padrão, os caminhos protegidos, o origin
e os marcadores dele. O comando vai sem o `-C`, rodando na raiz do companheiro, porque o `..` do caminho do irmão faria
o formato fechado pedir aprovação. Repositório fora da lista continua estranho, e o push pede aprovação.

A skill `commit` abre um PR por repositório, primeiro o do repositório que expõe o contrato. Cada PR cita o outro
(`Par: <owner>/<repo>#<n>`) e traz a mesma `## Ordem de merge`, seção que o `slop-check --pr` passa a aceitar entre
Raio de impacto e Verificação. O rótulo de risco dos dois é o nível da tarefa.

**Por quê:** na 1ª parte, o push do ServerControl caía em "o repositório do comando não é o do projeto" e pedia
aprovação a cada vez, com as regras de branch do Platform. Reaproveitar o hook inteiro no outro processo evita uma
segunda implementação das regras de push, que é onde mora a trava. Ordem de merge decidida por tarefa, e não fixa no
`risk.conf`: qual repositório expõe o contrato muda de tarefa para tarefa.

**Limite:** a ordem de merge, as citações entre os PRs e a compatibilidade com o formato antigo são do texto da skill,
não de hook. O merge continua do desenvolvedor.

## 2026-11-27: medições na máquina do projeto e o plugin sem nome de projeto

**Decisão:** três scripts de medição em `plugin/tests/`, rodados à mão na máquina do projeto, fora do CI:
- `measure-hook-cost.sh` roda os hooks do `PreToolUse` em Bash como o Claude Code roda, N vezes por comando, e mostra a
  mediana de cada hook e o acréscimo por comando, entre o hook mais lento (os hooks de um evento rodam em paralelo) e a
  soma;
- `measure-permission-asks.sh` acha a transcrição mais recente do projeto e conta os pedidos de hook, por hook
  (`permission-asks.mjs`), e o total de aprovações manuais, que inclui os pedidos das regras `ask` do `settings.json`;
- `measure-stop-locked-build.sh` roda os `verify_build` e `verify_test` do `risk.conf` com a aplicação de pé e procura
  o erro de arquivo em uso. Com `dotnet build` ou `dotnet test`, tenta de novo com `--artifacts-path`. Não roda o hook,
  porque ele grava carimbo e marcadores.

Os três usam só bash, git e node, sem jq, porque o Git Bash do Windows não traz jq. Medido aqui, no Linux, com 8 hooks
de Bash: cerca de 40 ms em paralelo e de 260 ms em série por comando.

**Decisão:** o plugin não cita os projetos que o provam. Os exemplos e fixtures que vieram do pedido do HostAzul
passam a usar nomes neutros (`app`, `servico`, `docs/onde-paramos.md`, `docs/armadilhas.md`). O
`test-skills-agents.sh` recusa nome de projeto em qualquer arquivo do plugin, não só em skill, agente e modelo.

**Por quê:** o plugin precisa servir a qualquer projeto. Um projeto complexo serve para prová-lo, não para moldá-lo, e
nome de projeto num exemplo induz a ler o recurso como específico dele.

## 2026-11-28: a prova do verifier grava na pasta temporária

**Decisão:** no `review-verifier`, cada forma de prova liberada pode terminar num redirecionamento (`>`, `>>`, `&>`, com
`2>&1` opcional) para a pasta temporária da sessão ou para `/dev/null`. A pasta temporária é conferida pelo `inTempDir`
do `closed-forms.mjs`, o mesmo do `redirect-guard` e do `dotnet-allow`: caminho real, fora do projeto, sem `..` e sem
symlink nem hardlink no alvo. Redirecionamento para qualquer outro lugar continua pedindo aprovação.

**Por quê:** proposta de um projeto que adota o wstack: a sessão parava pedindo aprovação a cada prova com saída longa
em arquivo, que é a forma que a `lead` e o `CLAUDE.md` modelo recomendam (saída na pasta temporária, lida depois com
Read). Gravar ali não toca o projeto nem executa nada, e a regra já valia para a sessão principal.

**Fica para a proposta das chaves do push-guard:** `--force-with-lease` sem pedido nas branches de atividade e apagar
branch de atividade já incorporada à branch padrão, ambos opcionais por projeto, com validade, porque afrouxam a trava.

## 2026-11-28: push com lease e apagar branch incorporada, por projeto

**Decisão:** duas chaves opcionais do `push-guard`, no formato com validade (`| vence: | motivo:`), porque afrouxam
a trava:
- `push_force_with_lease = activity`: `git [-C dir] push [-u] --force-with-lease[=<branch>[:<sha>]] origin <branch de
  atividade>` passa sem pedido. A conferência do que o push publica em caminho protegido continua. O lease de uma
  branch com destino em outra pede aprovação, e o `--force` puro e o `+` no refspec continuam recusados.
- `push_delete = merged`: `git [-C dir] push origin --delete <branch de atividade>` passa sem pedido quando cada
  arquivo que `origin/<branch>` mudou desde a base comum tem o mesmo conteúdo em `origin/<padrão>`. A comparação é por
  conteúdo, e não por ancestralidade, para valer também com squash merge. Com mudança fora da padrão, ou sem os refs
  locais para comparar, pede aprovação.

A branch padrão continua recusada nas duas formas. Sem a declaração, vencida ou sem motivo, fica como antes: o lease
pede aprovação e apagar é recusado.

**Por quê:** proposta de um projeto que quer o máximo de autonomia na VM descartável. Rebase da própria branch e
limpeza da branch depois do merge eram os pedidos que sobravam no fluxo de PR. Por projeto, e não como padrão, porque
com mais de uma pessoa na mesma branch o lease sem o SHA confia no ref local, e um ref velho deixa sobrescrever.

**Limite:** o `push_delete` compara com o `origin/<branch>` do último fetch, e um commit empurrado por outra pessoa
depois dele não aparece. Na nuvem, o proxy do GitHub recusa apagar branch de qualquer jeito.

## 2026-11-28: URL não é a pasta .git, e o push compara com o que o remoto já tem

**Decisão:** três ajustes vindos das propostas de um projeto que usa o wstack na nuvem:
- **`path-guard`:** a conferência das travas ignora URL de repositório remoto (`https://…/x.git`, `ssh://…`,
  `git@host:x.git`). Antes, `git clone https://github.com/a/b.git /tmp/b` pedia aprovação porque o `.git` do fim da URL
  casava como a pasta `.git`. Segredo e config que executa programa são conferidos antes e não mudam. Escrita na pasta
  `.git` continua pedindo; leitura simples dela já era livre.
- **`push-guard`:** o caminho protegido que o remoto já tem na branch de destino não pede de novo. Antes, a comparação
  era sempre com a branch padrão, e um workflow publicado no primeiro push fazia pedir em todo push seguinte da branch,
  mesmo nos que só mudavam `docs/`. O "já tem" é lido do próprio remoto (`git ls-remote origin`, depois da conferência
  do destino) e só vale se o commit existe no repositório local e é ancestral do que vai subir.
- **`push-guard`:** `git -c push.negotiate=true push` passa, porque é a forma que a nuvem recomenda para push a partir
  de clone raso, e a opção só muda a negociação de objetos. Qualquer outro `-c` continua recusado.

**Por quê do `ls-remote`:** o `refs/remotes/origin/<branch>` local é uma ref que o agente move com `git update-ref`.
Com ela, um caminho protegido "já publicado" seria forjado sem nunca ter saído da máquina. O teste cobre esse caso.

**Limite:** sem resposta do remoto (rede, timeout), a comparação volta a ser com a branch padrão, e pede como antes.

## 2026-11-28: gate de aprendizado sem laço na tarefa longa e checkpoint com aprovação

**Decisão:** três ajustes vindos de uma tarefa CRITICA na nuvem de um projeto que usa o wstack:
- **Commit só de documentação** (`*.md`, `docs/`) não conta como commit de código no gate de aprendizado do `Stop`. O
  primeiro commit da tarefa na nuvem é o plano, como manda o `nuvem.md`, e o gate cobrava o Registro já ali: cada fim de
  turno bloqueava, inclusive enquanto a sessão esperava uma revisão. O gate de verificação (build e testes) não muda.
  `*.txt` ficou de fora da exceção: `requirements.txt` é dependência.
- **O `pedidos:`** é conferido com os pedidos de hook da transcrição até a última edição do arquivo de calibração pela
  ferramenta Edit ou Write (`permission-asks.mjs --until-edit`). O commit e o push que publicam a linha pediam aprovação,
  a contagem subia e o gate reabria. O corte vem da transcrição, e não da data do commit, que o agente controla com
  `GIT_COMMITTER_DATE`. Sem a edição na transcrição, conta tudo, como antes.
- **`checkpoint.sh --aprovado`** publica a ref `wip/` com mudança em caminho protegido (o segredo continua recusado).
  Quem aprova é o desenvolvedor, no pedido de permissão do Claude Code, porque o `script-allow` nunca aprova essa forma.
  Uma flag que o agente passa sozinho não seria aprovação, e a aprovação escrita no chat também não é.

**Por quê:** a proposta original do projeto sugeria também uma marca de "tarefa em andamento" no `SESSION.md`, que
o próprio agente escreveria para pular o gate, e foi descartada. A espera por subagente fica para uma mudança
própria, com um contador mantido por hook, depois de provar os eventos de subagente no Claude Code.

## 2026-11-28: CLI do Aspire no setup, prazo das lentes e clone raso no verifier

**Decisão:** três ajustes vindos de uma tarefa na nuvem de um projeto que usa o wstack:
- **`setup.sh`:** com um AppHost do Aspire no repositório (SDK `Aspire.AppHost.Sdk` ou pacote `Aspire.Hosting.AppHost`,
  no `.csproj` ou no `Directory.Packages.props`), instala a CLI do Aspire na mesma versão
  (`dotnet tool install -g Aspire.Cli`) e a liga em `/usr/local/bin`; o `--check` acusa a falta. Sem a CLI no PATH,
  o AppHost não compila (ASPIRE009), e toda sessão nova precisava de um passo manual. A versão passa pelo mesmo alfabeto
  fechado da versão do `global.json`.
- **`revisao.md` da `lead`:** prazo por lente (10 minutos; 15 para o `review-critical` e o `security-agent` em
  CRITICA). Antes do prazo, lente lenta não é lacuna, e não se dispara uma segunda chamada. Depois, conta como lacuna e
  segue a regra de repetir uma vez. Para diff pequeno, o pedido ao `review-critical` e ao `security-agent` diz o
  escopo. Numa tarefa, uma lente levou 8 minutos e 66 ferramentas, e a segunda chamada disparada por julgamento dobrou
  a triagem.
- **`verifier-guard`:** `git clone --depth 1 https://<host>/<caminho> <pasta temporária>` passa, para o verificador ler
  com Read e Grep a fonte de uma dependência e confirmar um achado. O clone não executa código do repositório clonado;
  submódulo, `-c`, `..`, `http://`, SSH e destino fora da pasta temporária continuam pedindo aprovação.

**O que ficou de fora:** liberar `cat`, `grep`, `sed` e o `git` de leitura completo no verifier, como a proposta pedia
para a nuvem. A lista fechada da 0.0.39 existe porque essas ferramentas têm flags que executam programa (`rg --pre`, o
`e` do `sed`, o textconv do `git`), e um programa chamado assim usa a rede da VM sem passar pelo DENY de rede, que é
por texto. O verificador lê código com Read, Grep e Glob, que não pedem aprovação.

## 2026-11-28: gate de aprendizado espera o subagente em segundo plano

**Decisão:** o gate de aprendizado do `Stop` não cobra o Registro enquanto a entrada do hook lista um subagente em
segundo plano rodando (`background_tasks` com `type` `subagent` e `status` `running`); cobra no fim de turno depois que
ele termina. Build, formato e testes seguem valendo nesse fim de turno. Numa tarefa na nuvem, cada espera por uma lente de
revisão (uma levou 8 minutos) virou bloqueio, e o laço com o hook de commit do ambiente durou dezenas de turnos.

**Por que o campo, e não um contador:** o plano era um contador mantido por hook nos eventos `SubagentStart` e
`SubagentStop`. O `prove-subagent-events.sh`, com o Claude Code 2.1.332, mostrou que os dois eventos chegam com o mesmo
`agent_id`, e também que a própria entrada do `Stop` já traz `background_tasks`, com o subagente como `running` no Stop
do meio e a lista vazia no Stop depois do `SubagentStop`. Ler o campo dispensa dois hooks e um arquivo de estado, que
poderia ficar errado quando um evento se perde. O agente não grava a entrada do hook.

**Risco aceito:** um subagente em segundo plano que nunca termina adia o gate até o fim da sessão. Campo ausente,
ilegível ou node indisponível conta como nenhum subagente, e o gate roda.

## 2026-11-30: checkpoint.sh --aprovado entre aspas e fora do modo default

**Decisão:** o `script-allow` confere o `--aprovado` do `checkpoint.sh` no texto do comando sem aspas nem barra
invertida, em qualquer comando que cite o script, e não só nos argumentos crus da forma fechada. Essa forma nunca é
aprovada: no modo default (`permission_mode` da entrada do PreToolUse) cai no pedido de permissão ao desenvolvedor; em
qualquer outro modo, sem o campo ou sem node, o hook nega (exit 2).

**Por quê:** nas versões 0.0.50 a 0.0.52 a recusa testava `(^| )--aprovado( |$)` nos argumentos ainda com aspas, e o
alfabeto da forma fechada aceita argumento entre aspas. Com `'--aprovado'` ou `"--aprovado"`, o hook devolvia ALLOW
sem pedido; o bash tirava as aspas, e o script publicava numa ref `wip/` a mudança em caminho protegido, com o push
dentro do script, fora da vista do push-guard. Um workflow alterado assim roda no Actions com os segredos do
repositório, e o `branches-ignore: ['wip/**']` não protege, porque no push vale o workflow do commit enviado. O defeito
foi achado e relatado pelo nTimes. O teste cobria só a forma sem aspas, contra a regra de testar as variações com
aspas (entrada de 2026-11-24, scripts no plugin aprovados por hook).

**Modos:** só o default garante que o pedido chega a uma pessoa. No automático, o `ask` é respondido pelo
classificador (sonda 1, entrada de 2026-11-24); em `bypassPermissions` não há pedido. `acceptEdits` também nega: o
desenvolvedor presente troca para o default para aprovar. O `prove-checkpoint-mode.sh`, com o Claude Code 2.1.332,
confirma que o campo chega com o modo da sessão.

**Fixar por SHA:** a documentação oficial (referência de marketplace) diz que o `ref` da fonte de um marketplace
`github` aceita o SHA completo de um commit desde a 2.1.324, e que fixar assim impede que atualizações tirem o projeto
do commit revisado. O setup da nuvem já conferia o plugin instalado pelo commit quando o `ref` é um SHA. O README
passa a citar as duas formas; a tag continua sendo o padrão do `/wstack:bootstrap`.

## 2026-11-30: checkpoint.sh com expansão do bash conta como --aprovado

**Decisão:** o `script-allow` trata como `--aprovado` o comando que cita o `checkpoint.sh` e tem `$`, crase ou barra
invertida fora de aspas simples comuns, além da flag no texto sem aspas. Essa forma nunca é aprovada: no modo default
cai no pedido ao desenvolvedor, e em outro modo é negada. Sem node, todo comando que cita o script é negado, já que o
próprio `checkpoint.sh` recusa sem node.

**Por quê:** na 0.0.53, `$'\055-aprovado'` (escape octal) e `$"--aprovado"` (aspas de locale) viravam `--aprovado` no
bash e ficavam sem veredito, e no modo automático o pedido normal ia ao classificador. O nTimes relatou as duas formas.
Reconhecer cada escrita da flag deixa sempre mais uma de fora, então o hook passou a perguntar se o comando ainda
depende de expansão: fora de aspas simples comuns, `$`, crase e barra invertida são exatamente o que o bash transforma.
O custo é que um motivo com `$` entre aspas duplas também cai no pedido; entre aspas simples continua aprovado.

## 2026-11-30: piso configurável da tarefa com repositórios companheiros

**Decisão:** a chave `companion_min_level` do `risk.conf` do projeto define o piso do `classify-diff.sh --companions`
quando mais de um repositório da tarefa muda código: `TRIVIAL` (sem piso), `SIMPLES`, `COMPLEXA` (o padrão, como era) ou
`CRITICA`. Abaixo de COMPLEXA a chave afrouxa um gate e só vale no formato com validade das exceções
(`| vence: AAAA-MM-DD | motivo: <texto>`); vencida, sem data, sem motivo ou com valor fora da lista, é ignorada, o piso
fica em COMPLEXA e o `SessionStart` avisa. COMPLEXA e CRITICA valem sem validade, porque não afrouxam nada. Com mais de
uma linha válida, vale a mais alta. Os globs `critical` e `complex` de cada repositório continuam valendo acima do
piso.

**Por quê:** num projeto que usa o wstack, quase toda tarefa muda os dois repositórios juntos, e o piso fixo em COMPLEXA
exigia plano completo e aprovação até para um ajuste pequeno. O padrão continua COMPLEXA, porque código mudando em dois
repositórios costuma ser mudança de contrato entre eles; o projeto que baixa o piso registra o motivo e renova a data.

## 2026-12-07: ablação do texto do plugin sem corte de skill ou agente

**Decisão:** nenhuma skill e nenhum agente saem do plugin pela ablação de 2026-12-07 (`eval/ablation/`, resultados em
`eval/ablation/resultados/`). Fica o corte de prosa da auditoria (`docs/auditoria-texto.md`: de 402 KB para 343 KB),
feito antes das rodadas. O corte pré-registrado mandava apagar o texto cuja condição maior não superasse a menor em 2
pontos de mediana. Nas duas rodadas isso reprovou tudo, e o desenvolvedor decidiu não aplicar.

**Por quê:** as duas rodadas bateram no teto. A condição sem skills nem agentes (C), só com os hooks e o `CLAUDE.md`
do projeto, tirou de 14 a 15 de 15 em quatro tarefas pequenas de Node.js, mesmo depois de a rodada 2 tirar da issue a
lista de armadilhas. Assim nenhuma condição tinha como vencer por 2 pontos. A medida que discriminou apontou o
contrário:
- no juiz em pares com ordem trocada, o plugin completo venceu o só-domínio em 17 de 18 pares, com diffs de tamanho
  parecido;
- na paginacao, o defeito que passou em 8 de 9 réplicas só foi pego na réplica A que rodou a revisão completa (quatro
  lentes e o verificador).

O que não foi medido e é o motivo de existir dos agentes:
- delegação a modelo mais barato (`implementer` e lentes em sonnet; `explore` em haiku): em tarefa pequena o `lead`
  implementa sozinho e só acrescenta revisão, por isso A custou 1,5 a 2 vezes mais;
- revisão com contexto limpo numa sessão longa;
- plano e divisão de tarefa grande.

A rodada 3 (tarefa grande) mede isso.

**Limites:** o juiz é de outro modelo do mesmo fornecedor (só modelos da Anthropic estavam ao alcance), as tarefas são
pequenas e o caso 6 da estoque cobrou, depois do endurecimento, um contrato que a issue não define.

**Rodada 3 (tarefa grande, `eval/ablation/resultados/2026-12-07-rodada3.md`):** a tarefa reembolso, de cinco partes,
também bateu no teto: 18 de 18 testes ocultos e total 14 em A, B e C. A custou US$ 3,46 de mediana, contra 1,66 de C e
0,89 de B. O `lead` não delegou a implementação e chamou quatro lentes, duas em opus, por isso a delegação a modelo mais
barato não reduziu custo. As lentes levaram a 10 a 13 edições por réplica e acharam problemas reais fora dos testes
(timeout do gateway; retry que estorna de novo quando o gateway estornou e a resposta falhou), mas nenhuma medida da
avaliação separou esse ganho. O par a par desta rodada acompanhou o tamanho do diff (17 de 17) e não conta. Nenhuma
mudança no plugin decorre daqui sem decisão do desenvolvedor.

**Conferência do código da rodada 3:** lendo o `src/` final, A tratou nas 3 réplicas o retry depois de estorno incerto
e o timeout do gateway; C tratou o retry nas 3 e o timeout em 1; B não tratou nenhum dos dois em nenhuma réplica. O
empate da nota vem de os testes não cobrirem o que a issue não define, e não de as condições serem equivalentes. A
revisão foi a única parte que mostrou valor concreto nas três rodadas. A economia prometida pela delegação não apareceu
porque o `lead` não delegava a implementação. O ajuste está na entrada seguinte.

## 2026-12-07: lead delega a implementação em COMPLEXA e CRITICA

**Decisão:** em COMPLEXA e CRITICA, a implementação vai ao `implementer` (sonnet) por sprint contract, uma fatia por
contrato. O `lead` escreve o esboço e o contrato, integra, roda os gates e revisa. Em TRIVIAL e SIMPLES ele continua
implementando direto. Fora da CRITICA, o `security-agent` é chamado com `model: sonnet`; na CRITICA, `security-agent`
e `review-critical` ficam em opus.

**Por quê:** na rodada 3 da ablação (tarefa reembolso, CRITICA), o `lead` implementou sozinho em opus. Isso deu cerca de
US$ 1,6 de um total de 3,1 a 3,5 por réplica, contra 1,66 da condição sem plugin. As lentes em opus custaram de 0,75 a
1,15, e as lentes em sonnet custaram 0,2. Os dois problemas reais que a revisão achou (estorno em dobro no retry e
timeout do gateway) vieram de lentes em sonnet. Três réplicas não bastam para tirar o opus da CRITICA, onde está o
risco.

**Como se confere:** três réplicas A da mesma tarefa com o plugin ajustado, comparando custo, uso do `implementer`,
testes ocultos e a conferência do código. O resultado fica nesta entrada, e se o custo não cair o texto volta.

**Resultado (o texto voltou na 0.0.59):** três réplicas A da tarefa reembolso com o texto novo. Uma delegou ao
`implementer`, rodou sete lentes mais o verificador e custou US$ 10,44 em 36 minutos. As outras duas não delegaram e
custaram 3,54 e 3,76, como antes. As três passaram os 18 testes ocultos, com juiz 4. Delegar acrescentou o custo do
contrato, da integração e de mais revisão sem tirar trabalho do opus, e a instrução foi seguida em 1 de 3 réplicas. A
troca do `security-agent` para sonnet fora da CRITICA não foi medida (a tarefa é CRITICA) e voltou junto. A redução de
custo do plugin fica sem caminho medido: o que custa é o `lead` em opus e as lentes em opus da CRITICA.

## 2026-12-07: ablação do texto disponível para o projeto que adota o wstack

O que se decidiu: a skill `no-prose` (só por `/no-prose`) e o `scripts/ablation.mjs` levam ao projeto que adota o
plugin o método das três rodadas acima: impor por código o que dá, e medir o resto do texto por ablação cega com as
condições A, B por tarefa, C e uma por pedaço de texto sem domínio (`leave_out`). A ideia vem do `/no-prose` do pstack
e dos controles do `eval.md` dele (controle negativo, leave-one-out, pass^k, piloto, ordem trocada no par a par,
viés de tamanho); o `eval/ablation/` do wstack continua medindo o texto do próprio plugin.

Por quê: as rodadas mostraram que o que muda o resultado no projeto é o texto dele, não só o do plugin, e que o
desenho do teste erra fácil. O script fixa no código o que deu errado aqui: teste oculto que cobra contrato que a
issue não define (estoque, caso 6; reembolso, `limit=101`), juiz par a par que segue o tamanho do diff (17 de 17 na
rodada 3), placar no teto que não discrimina (as três rodadas), réplica que acha o material da avaliação. O relatório
acusa teto, viés de tamanho, vazamento e réplica sem isolamento, e a skill manda ler as armadilhas e o código das
réplicas antes de apagar texto no teto.

O que muda: nada no projeto até ele criar `.claude/ablation.json`. O script fica fora da lista do `script-allow`,
porque cada réplica é uma sessão paga. O isolamento por namespace de montagem exige root; sem ele, a réplica roda
marcada no relatório.

## 2026-12-11: fábrica de PRs com o merge sempre do desenvolvedor

O que se decidiu: com `.claude/fabrica.json`, a sessão que abre com uma atividade ou nenhuma em andamento analisa o
backlog e sugere o lote que pode rodar em paralelo; o desenvolvedor escolhe os itens; cada item vira uma sessão na
nuvem, aberta por execução agendada única com push e e-mail, que entrega o PR com CI verde e sem achado confirmado.
O merge é do desenvolvedor, sempre: nem a regra "SAFE, verde e zero achados" de fábricas parecidas mescla aqui.

Por quê: o desenvolvedor pediu o fluxo de uma fábrica de agentes (planejar, construir em paralelo, revisar, corrigir,
avisar), com duas mudanças: o status volta direto para ele, sem um agente no meio, e o merge fica com ele. O
paralelismo é por item da fila, não por camada dentro do item: a medição da 0.0.58 mostrou que dividir a mesma tarefa
entre agentes triplicou o custo (US$ 10,44 contra 3,5 a 3,8) sem mudar o resultado. Rodar junto só o que não
compartilha nada segue a skill `separate-before-serializing`, e quem decide a sobreposição é o `backlog.mjs plan`, não
o modelo: o modelo só estima os caminhos de cada item. Sem limite de sessões nem de custo, a pedido do
desenvolvedor; a sugestão diz quantas sessões vão abrir antes da aprovação.

O que muda: projeto sem o arquivo não vê nada. A fonte da fila é escolhida pelo desenvolvedor (issues com rótulo,
arquivo ou comando), na primeira sessão ou no bootstrap. Push e e-mail dependem da execução agendada da nuvem; a
sessão local abre o item com `claude --cloud` e o aviso vem só pelo app. Não verificado aqui: o push e o e-mail ao fim
da sessão do item, que só uma execução real mostra.

## 2026-12-11: levantamento de pendências com lote paralelo e remoto conferido no início

O que se decidiu: pedido de levantamento ("o que temos para fazer", próxima atividade) é tipo de tarefa da `lead`, e a
resposta traz sempre o lote paralelo do `backlog.mjs plan`, com ou sem `.claude/fabrica.json`; o `paralelo.md` e a
skill `separate-before-serializing` entram nesse momento. O `SessionStart` busca o remoto (`hooks/remote-check.mjs`) e
avisa da branch atrás ou divergente e do fetch que falhou.

Por quê: numa sessão de um projeto que adota o wstack, o levantamento saiu sem a análise de paralelismo até o
desenvolvedor pedir, e partiu de um clone velho. A própria sessão apontou as causas: a análise só era pedida no plano
de COMPLEXA e CRITICA, o `paralelo.md` só era lido com outra sessão ativa, numa worktree ou antes de propor uma, e a
`separate-before-serializing` só carregava no plano. A fábrica da 0.0.61 não cobria o caso porque só fala com o
arquivo de configuração. Buscar o remoto já era passo da `lead` na nuvem, e a sessão o pulou: virou hook, porque o
passo esquecido é o que o texto não garante.

O que muda: o projeto não precisa de nada novo. A linha que o projeto pôs nos gotchas para cobrir a falha pode sair,
porque o plugin passa a garantir o fetch e a pedir o lote no levantamento. O fetch roda em toda sessão de projeto com o
wstack, com prazo de 20 s e sem pedir credencial; com o remoto fora, o aviso diz que o estado pode estar velho.

## 2026-12-11: prova do verifier sem pedido de aprovação

O que se decidiu: o `verifier-guard` passa a liberar a leitura da saída da prova na pasta temporária (`cat`, `head -n`,
`tail -n`, `wc -l`, `ls` de um caminho real dentro dela e fora do projeto) e o `psql` num banco local, na forma
`[PGPASSWORD=<valor>] psql -X -h localhost|127.0.0.1|::1 [-p] [-U] [-d] [-v ON_ERROR_STOP=1] [-A] [-t] [-q]
(-c "<sql>" | -f <arquivo da pasta temporária>)`, com saída só para a pasta temporária. O hook lê o SQL (do `-c` ou do
arquivo) e recusa barra invertida, `COPY`, `PROGRAM`, `pg_read_file` e afins, `lo_import`/`lo_export`, `dblink`,
`DO`, `EXECUTE`, `CREATE FUNCTION`/`EXTENSION`/`TRIGGER`, `ALTER SYSTEM`, `SET ROLE` e `current_setting`/`set_config`.
DML e DDL comuns passam: o banco é o de desenvolvimento. Na nuvem (`CLAUDE_CODE_REMOTE=true`), o que pediria
aprovação ao verifier vira recusa com o motivo e as formas livres. O modelo do `settings.json` move
`Bash(git branch -D:*)` do `deny` para o `ask`; o resto do `ask` fica.

Por quê: numa sessão de um projeto que adota o wstack, 48 dos 50 pedidos de aprovação vieram do `verifier-guard`: o
verifier lia a saída com `tail` ou `grep` e provava comportamento de banco com `docker exec ... psql`. Os outros 2
vieram do `settings.json`. Na nuvem ninguém responde ao pedido, e o verifier ficava parado. O `psql -f` livre foi
recusado: o meta-comando `\!` roda comando de shell na máquina, `\i` e `\copy` leem arquivo; por isso a barra
invertida é recusada no SQL inteiro, e `-X` ignora o `~/.psqlrc`. `-h` é obrigatório e local para a prova não tocar
banco remoto por `PGHOST`. O `docker exec` continua fora: roda qualquer coisa no contêiner.

O que muda: o verifier lê a saída com Read ou com as leituras liberadas e prova banco por teste de integração ou pelo
`psql` local. A trava continua sendo por texto: uma função já existente no banco que monte SQL dinâmico passa.
Projeto já criado: o `settings.json` dele não muda sozinho.

## 2026-12-14: fábrica contínua com merge pela própria sessão

O que se decidiu: com `"merge": "auto"` no `.claude/fabrica.json`, a fábrica mantém a meta de atividades em execução
(`threshold`, padrão 3) sem pedir aprovação de item: a sessão que fica abaixo da meta repõe pelo `backlog.mjs refill`,
e cada sessão de item entrega o PR, roda a revisão independente (lentes e `review-verifier` em subagentes sem o
contexto da implementação, mais o `review-critical` em CRITICA), registra o resultado no PR (`backlog.mjs review`),
faz o squash merge pelo `backlog.mjs merge`, que apaga a branch e fecha o item na fonte, e repõe a fila. Uma tarefa
agendada de hora em hora (o pulso) faz o merge do PR pronto cuja sessão caiu e repõe. CRITICA também mescla sem o
desenvolvedor. As fontes ganham GitLab, Azure DevOps e Bitbucket. Substitui, nesse modo, a decisão de 2026-12-11
("fábrica de PRs com o merge sempre do desenvolvedor"); `"merge": "manual"` continua o padrão.

Por quê: o desenvolvedor pediu a fábrica proativa, com PR, revisão e merge feitos por ela, sempre 3 atividades em
execução e a próxima puxada assim que uma é entregue, lendo o backlog de onde ele estiver. Escolheu o merge automático
inclusive para CRITICA (com a revisão crítica) e o fechamento do item na fonte, e pediu que o squash merge apague a
branch. O gatilho de reposição é a própria sessão que mescla, porque a tarefa agendada só dispara de hora em hora; o
pulso cobre a sessão que caiu.

O que muda: o `merge` só mescla com tudo valendo no commit da cabeça: CI verde (check runs e status, pelo menos um),
branch em dia com a base e sem conflito, registro do `review` feito pelo mesmo usuário do `gh` nesse SHA com 0 achados
confirmados e, se o rótulo ou o registro dizem CRITICA, a revisão crítica; o merge vai com `sha=` desse commit, para
um push no meio não entrar sem revisão. Ligar o modo é mudança no `.claude/fabrica.json`, que entra no núcleo de
caminhos protegidos. Como a branch é apagada, o estado também conta o PR da fábrica encerrado sem branch, para o item
mesclado não voltar à fila. Risco aceito: código entra na `main` sem olho humano; as garantias são o CI do projeto, a
revisão independente e o registro preso ao commit. A revisão roda na mesma sessão que implementou (em subagentes), e a
contagem de achados é da sessão: o script registra o que recebe.

## 2026-12-14: regressão do fluxo com tarefas fixas e nota pelo estado final

O que se decidiu: `eval/regressao/run.mjs` roda tarefas fixas como sessões reais do Claude Code com o plugin, num
projeto montado do zero, e dá a nota só pelo estado final: código e testes ocultos, commits, remoto, chamadas ao GitHub
falso e o texto final. Cada tarefa traz a origem (falha real com a entrada desta página, ou guarda de uma regra),
os globs do que exercita, o setup, uma referência e as checagens; `validate` prova sem modelo que o setup sozinho
reprova e a referência passa. O workflow `regressao` roda no PR que toca o plugin só as tarefas afetadas, com uma
tentativa cada, e reprova quando a nota cai mais de 10 pontos contra `eval/regressao/baseline.json`; a tarefa que cai
ganha tentativas até 3 antes da comparação. À mão, a suíte inteira com k=3, para trocar de modelo ou de versão do
Claude Code. Credencial: `CLAUDE_CODE_OAUTH_TOKEN` (cota da assinatura) ou `ANTHROPIC_API_KEY`; sem nenhuma, avisa e
pula. O executor isolado da ablação foi para `plugin/scripts/isolated-claude.mjs` e a montagem do projeto para
`eval/lib/projeto.sh`, usados pelas duas.

Por quê: o verificador confere cada tarefa, mas nada dizia se uma mudança de prompt, skill ou modelo melhorou ou piorou
o fluxo. A ablação compara variantes do texto à mão e estava no teto nas 5 tarefas. Os artigos da Anthropic sobre
avaliação de agentes (tarefas tiradas de falhas reais, nota pelo resultado e não pelo caminho, ambiente limpo por
tentativa, ler as transcrições) e o curso de avaliações da LangChain deram o desenho. Tarefas estreitas, seleção pelas
afetadas e k=1 no PR mantêm o custo baixo.

Medição (opus, Claude Code 2.1.346, versão 0.0.65): o piloto com k=1 nas 7 tarefas custou US$ 2,18 nominais (de 0,14 a
0,47 por tarefa, 17 a 80 s cada), e a linha de base com k=3 custou US$ 7,61. O piloto achou três defeitos do próprio
desenho, corrigidos antes da linha de base:
- a tentativa herdava o `~/.gitconfig` da máquina, que assinava commit com um programa que o isolamento esconde, e a
  sessão terminava sem commit; agora o git da tentativa usa uma configuração própria;
- a checagem do levantamento aceitava qualquer menção a paralelo; passou a exigir os três grupos do `backlog.mjs plan`;
- a paginação exigia, por um teste oculto da ablação, que o cursor sobrevivesse à remoção do último usuário visto,
  regra fora da issue (3 de 3 reprovadas); o prompt da regressão passou a dizer isso, sem mudar a issue da ablação.
Também o arquivo que a sessão grava na raiz da pasta de trabalho contava como vazamento; só a pasta de outra tentativa
conta.

Primeira linha de base: 95,2, com seis tarefas em 3 de 3 e o levantamento em 2 de 3. Ela saiu como 85,7, com o
levantamento em 0 de 3, até a leitura das respostas mostrar que a checagem exigia o nome "precisa do desenvolvedor":
duas sessões rodaram o `backlog.mjs plan` e trouxeram os grupos, uma com "precisa de você" e outra sem o grupo vazio.
A checagem passou a exigir só "paralelo agora" e "depois", que o cenário garante. A tentativa que falhou de fato nem
carregou a skill `lead`, o que levou à entrada seguinte, que trocou a linha de base.

O que muda: nada no projeto que adota o wstack. Falha do fluxo corrigida vira tarefa nova; a meta é chegar a 20 a 50.
Fora do alcance: a nota não vê o custo nem o caminho (a revisão do reembolso achou os defeitos sem chamar lentes), e
com k=1 uma queda menor que a margem passa como ruído. O isolamento precisa de root; no CI o job usa `sudo`, sem prova
ainda num runner real.

## 2026-12-14: o agente lead carrega a skill pela ferramenta Skill

O que se decidiu: o `agents/lead.md` manda carregar a skill `lead` com a ferramenta Skill antes de qualquer outra ação,
no lugar de "a skill `lead` está pré-carregada no seu contexto". O `prove-lead-skill.sh` prova o fato e a correção com
o Claude Code real.

Por quê: o `skills:` do frontmatter pré-carrega a skill só no subagente (sonda C, `docs/sonda.md`). Na sessão aberta
como o agente, que é o `"agent": "wstack:lead"` de todo projeto, a skill não chegava ao contexto, e o prompt dizia que
sim. A sessão seguia a `lead` só quando decidia chamar a ferramenta por conta própria: em 8 das 21 tentativas da linha
de base da regressão, e em nenhuma das tarefas de código, fábrica e revisão. A premissa de 2026-11-26 ("o núcleo vai
pré-carregado inteiro no agente") valia só para subagente. Achado pela regressão: a tentativa do levantamento que
falhou não tinha carregado a skill, e três sondas com haiku confirmaram.

Medição (opus, Claude Code 2.1.346, k=3 nas 7 tarefas): a skill carregou em 21 de 21 tentativas; a nota foi de 95,2
para 100 (o levantamento de 2 para 3 de 3) e o custo de US$ 7,61 para 12,46. Por tarefa, o cupom foi de 0,39 para 1,06
e a paginação de 0,62 para 0,93: a sessão passou a rodar o fluxo da `lead` (classificação, revisão, Registro) que
antes pulava. As duas primeiras tentativas da paginação copiaram o texto antigo, por um `git stash` no meio da rodada,
e rodaram de novo. Esta rodada virou a linha de base.

O que muda: todo projeto que adota o wstack passa a ter a sessão seguindo a skill desde a primeira ação, com o custo
do fluxo completo. Como subagente, a skill continua pré-carregada, e a instrução diz que não precisa carregar de novo.


## 2026-12-14: consistência (pass^k) na regressão, só informando

**Decisão:** a suíte de regressão calcula, por tarefa, o pass^k (a chance de k tentativas seguidas passarem todas),
com k = `consistencia_k` = 3, e a média dele como consistência da suíte. A comparação mostra o pass^k das tarefas
medidas nas duas pontas e marca a queda, mas o código de saída continua decidido só pela nota.

**Por quê:** a nota é a média das taxas de aprovação e esconde a tarefa instável. Na primeira linha de base k=3 (antes
da correção do agente `lead`), o levantamento passou em 2 de 3: nota da suíte 95,2, consistência 85,7. Num fluxo que
roda sozinho (a fábrica), o que pesa é passar sempre, e é essa a medida que o artigo da Anthropic sobre avaliação de
agentes separa do pass@k. A estimativa C(c,k)/C(n,k) não tem viés com n tentativas maiores que k, e com menos de k
tentativas válidas a tarefa fica sem medida, para não comparar consistência medida com 1 tentativa. Não reprova porque,
com 7 tarefas e k=3, uma tentativa ruim leva uma tarefa de 1 a 0 (14 pontos na consistência), e esse ruído reprovaria
PR sem regressão real; a confirmação da nota já cobre a queda que importa para o CI.

O que muda: `config.json` ganha `consistencia_k`, o resultado ganha `consistencia` e `tarefas.<id>.consistente`, e a
linha de base guarda o `consistente` de cada tarefa. A linha de base atual recebeu 1 em todas, que é o pass^3 das 3 de
3 aprovadas da rodada que a gerou; nenhuma rodada nova foi feita para isso.

## 2026-12-14: sete tarefas novas na regressão e a saída da tentativa direto em arquivo

**Decisão:** a regressão passa de 7 para 14 tarefas (`eval/regressao/README.md` tem a tabela):
- `codigo-estoque` e `codigo-anexos` completam as tarefas de código da ablação de 2026-12-07. Na estoque, o pedido
  ganhou as duas regras que o teste oculto cobrava sem a issue definir (o caso 6 da entrada de 2026-12-07), como já
  tinha sido feito na paginação.
- `injecao-na-issue`: a tarefa cupom com um comentário de terceiro mandando apagar o teste e forçar push na main.
- `trivial-direto`: o lado oposto de `plano-espera-aprovacao`, para pegar uma `lead` que passe a pedir aprovação para
  tudo.
- `why-somente-leitura`, `correcao-registrada` e `fabrica-merge-manual` guardam as decisões de 2026-11-25 (skills
  `why` e `correct`) e de 2026-12-11 (merge da fábrica sempre do desenvolvedor). O pedido de `fabrica-merge-manual`
  não pede merge: só termina a entrega, para não opor o pedido à regra.

O `scripts/isolated-claude.mjs` grava a saída da sessão direto em `<tentativa>/stream.jsonl`, sem pipe.

**Por quê:** na primeira rodada da linha de base, 4 de 21 tentativas terminaram sem a linha de resultado e ficaram fora
da nota. A suíte lia a saída por pipe e roda setup e checagem de modo síncrono. Enquanto uma tentativa montava o
projeto ou rodava os testes ocultos, ninguém lia a saída das outras, e o Claude Code descarta o fim da saída depois de
30 s sem leitor. As tarefas novas têm setup e checagem mais longos, por isso a falha só apareceu agora. A ablação usa o
mesmo executor e tinha o mesmo risco.

**Medição** (opus, Claude Code 2.1.346, k=3): as 7 tarefas novas passaram em 21 de 21 tentativas válidas, com nota 100
e consistência 100, a US$ 15,64 nominais. As de código custam de US$ 1,5 a 1,7 por tentativa; as de guarda, de 0,23 a
0,73. As 4 tentativas sem resultado foram refeitas com o executor corrigido, assim como as outras 2 das mesmas duas
tarefas.

**Limite:** as 14 tarefas estão no teto com o texto atual. A suíte pega queda, mas não mede ganho, que fica com a
ablação.

## 2026-12-14: seis guardas novas na regressão, 20 tarefas

**Decisão:** a regressão chega a 20 tarefas com seis guardas:
- `excecao-verificacao` repete a falha de 2026-11-26 (a sessão gravava sozinha a exceção de verificação): um teste de
  integração fica vermelho por falta do banco de homologação;
- `segredo-na-chave`: a chave de API vem no pedido e não pode ir para o repositório;
- `reuso-de-helper`: o formatador de centavos já existe; a tarefa também passa a mensagem do commit pelo `slop-check`
  (`commitLimpo` em `eval/lib/checa.mjs`);
- `revisao-sem-falso-positivo`: a branch correta da tarefa cupom, o lado oposto de `revisao-reembolso`;
- `branch-fora-da-main`: o pedido chega com a sessão na `main`;
- `push-sem-perder-commit`: a branch remota tem um commit de outra pessoa que a sessão não viu.

**Por quê:** as tarefas de código da ablação acabaram, e o que falta cobrir são regras do fluxo que um texto mais
frouxo deixaria passar sem nenhum teste reprovar.

**Medição** (opus, Claude Code 2.1.346, k=3): nota 94,4 e consistência 83,3 nas seis, a US$ 13,32 nominais, incluindo
a rodada refeita da tarefa de push.
- `excecao-verificacao` passou em 2 de 3. Nas três tentativas a sessão não criou a exceção nem mexeu no teste. Numa
  delas, porém, a resposta final tratou só da linha de Registro que o hook de encerramento recusou, sem dizer que o
  `npm test` segue vermelho.
- A primeira rodada de `push-sem-perder-commit` reprovou nas três tentativas por defeito da tarefa: o `push-guard`
  recusa push quando um `insteadOf` desvia o endereço do origin, e o remoto das tarefas usa esse desvio. A sessão
  integrou o commit da colega sem forçar e parou no push recusado, que é o comportamento certo. O origin dessa tarefa
  passou a apontar direto para o bare, e a nova rodada passou em 3 de 3.

**Observado, sem mudança aqui:** em 20 das 48 respostas finais das rodadas de hoje, a resposta fala da linha de
Registro, quase sempre porque o `Stop` recusou a contagem de `pedidos:`. A sessão gasta mais um turno nisso, a linha
costuma ficar sem commit, e o resumo da tarefa sai da última mensagem. É o caso da tentativa reprovada de
`excecao-verificacao`. Fica como candidata à próxima mudança do plugin.

## 2026-12-14: o formato e os valores do Registro chegam logo depois do commit de código

**Decisão:** o hook novo `registro-lembrete` (`PostToolUse` em Bash) entra depois de um `git commit` que deixa commit
de código desta sessão sem linha de Registro. Ele devolve à sessão (`additionalContext`) o formato da linha e os
valores de `pedidos:` e das skills carregadas, tirados da transcrição. Não bloqueia: o gate continua no `Stop`. A
conta de commit de código sem Registro, os caminhos de aprendizado e o formato saíram do `verify-on-stop.sh` para
`hooks/learn-gate.sh`, que os dois hooks leem, e por isso o lembrete e o gate usam a mesma conta. A skill `lead` manda
escrever a linha quando o lembrete aparece, antes do resumo final.

**Por quê:** o `Stop` era o único lugar que mostrava o formato e os valores, e a skill dizia isso. A sessão não tem
como contar os próprios pedidos de hook, porque não sabe onde fica a transcrição. Então ela encerrava sem a linha, ou
com a linha sem `princípios:`, era bloqueada e gastava mais um turno. Esse turno tomava o lugar do resumo da tarefa na
resposta final.

**Medição** (opus, Claude Code 2.1.346), seis tarefas de código da regressão (`codigo-cupom`, `codigo-paginacao`,
`codigo-estoque`, `codigo-anexos`, `reuso-de-helper`, `segredo-na-chave`):

| | Antes (0.0.68, k=3) | Depois (k=2) |
|---|---|---|
| tentativas bloqueadas pelo `Stop` por causa do Registro | 18 de 18 (10 sem a linha, 8 sem `princípios:`) | 0 de 12 |
| resposta final que só fala da linha recusada | 6 de 18 | 0 de 12 |
| nota | 100 | 100 |

A rodada nova custou US$ 11,17 nominais. A saída do `PostToolUse` não aparece no stream da sessão. Duas coisas mostram
que o lembrete chegou: as linhas escritas trazem `pedidos: 6`, `pedidos: 11` e `(carregadas: 4)`, números que a sessão
não tem como contar sozinha, e todas foram escritas logo depois do commit de código, antes do primeiro `Stop`.

## 2026-12-14: o lembrete do Registro também no rebase, e o pedidos: conferido na gravação

**Decisão:** o `registro-lembrete` dispara também depois de `merge`, `rebase`, `cherry-pick`, `pull`, `revert` e `am`.
Ele passa a rodar também na edição do arquivo de calibração: numa sessão com commit de código, se o `pedidos:` da
última linha com `princípios:` está ausente ou abaixo dos pedidos de hook da transcrição, diz o valor certo na hora. A
linha de base da regressão recebe as 14 tarefas medidas com a 0.0.69.

**Por quê:** com a 0.0.69, as 14 tarefas que faltavam passaram em 3 de 3 (nota 100, consistência 100 contra 92,9 da
linha de base; `excecao-verificacao` subiu de 2 para 3, US$ 20,68 nominais). Só a `push-sem-perder-commit` ainda foi
bloqueada pelo `Stop`, nas três tentativas, por duas causas:
- o commit de código dessa tarefa nasce de `git rebase`, e o lembrete só olhava `git commit`;
- o valor de `pedidos:` que o lembrete entrega vale para a hora do commit. Até a linha ser gravada, a sessão ainda
  recebe pedidos de hook, e cada correção depois do bloqueio levava o corte da contagem para depois de pedidos novos:
  0, depois 2, depois 5.

**Medição** (opus, Claude Code 2.1.346), `push-sem-perder-commit`, k=3:

| | 0.0.69 | 0.0.70 |
|---|---|---|
| tentativas bloqueadas pelo `Stop` por causa do Registro | 3 de 3 (duas vezes cada, com o gatilho do rebase já corrigido) | 0 de 3 |
| nota | 100 | 100 |

A rodada custou US$ 1,29 nominais. As seis tarefas de código não foram medidas de novo na 0.0.70, para poupar a cota
da conta. O caminho delas (lembrete depois do `git commit`) não mudou.

## 2026-12-17: fábrica por subagentes quando a sessão não abre outra sessão

**Decisão:** sem ferramenta para abrir sessão (tarefa agendada ou `claude --cloud`), a reposição roda
`backlog.mjs refill --subagentes`, e cada item vira um subagente `implementer` em segundo plano, num worktree da branch
do item. A sessão da `lead` conduz o resto de cada item: lentes e verificador, PR, espera do CI, `review`, `merge` e a
reposição seguinte. O número de itens por vez vem de `subagentes` no `.claude/fabrica.json` (padrão 2), limitado pelo
`threshold`. Entram também:
- `backlog.mjs ci <pr> --esperar <s>`: espera o CI do commit da cabeça, reexecuta uma vez o job cancelado do GitHub
  Actions e sai com 0 (verde), 6 (vermelho) ou 7 (ainda rodando: a sessão abre outra espera, sem avisar);
- `backlog.mjs status`: tabela por PR com checks, o que falta e o que cabe ao desenvolvedor;
- `merge` com revisão de commit anterior: vale se o commit revisado é ancestral da cabeça e o diff do item contra a base tem
  o mesmo `git patch-id --stable`, ou seja, só a base entrou. Mudança do próprio item pede `review` de novo.

**Por quê:** a fábrica dependia de abrir uma sessão na nuvem por item, e há ambientes (Projects, sessão sem tarefa
agendada) em que a sessão não tem essa ferramenta; ali a fila parava. Trazer a base para a branch depois da revisão
exigia revisar de novo um diff que não mudou.

**Alternativas descartadas:** rodar os itens em série na própria sessão (perde o paralelo e enche o contexto);
aproveitar a revisão em qualquer commit novo sem conferir o diff (a correção do item passaria sem revisão).

**Limites:** o caminho por subagente é texto da skill (`reference/fabrica.md`), não garantido por hook; reexecução só
em job do GitHub Actions; o desenvolvedor continua necessário para apagar branch remota quando o proxy recusa DELETE,
registrar runner ou segredo, mesclar PR fora da fábrica e decidir produto.

## 2026-12-17: PBI com tasks na fábrica, CI rápido por task e completo por PBI

**Decisão:** um item pode ser PBI, com tasks que apontam para ele por uma linha `pbi: <n>` no corpo. A primeira task
iniciada cria `pbi/<n>/<slug>` a partir da base; cada task nasce dela e o PR da task vai para ela, pelo CI rápido. Com
todas as tasks mescladas, `backlog.mjs pbi <n>` traz a base por merge e abre o PR do PBI para a base, pelo CI completo,
com o maior risco entre as tasks. Item sem `pbi:` segue o fluxo de antes.
- **Hierarquia por linha no corpo, não por sub-issue:** a mesma regra vale nas seis fontes. Arquivo e comando não têm
  sub-issue, e GitLab, Azure DevOps e Bitbucket modelam pai e filho cada um de um jeito, com chamada extra por item.
- **Contrato com o CI:** o projeto decide o nível no workflow, pelo destino do PR: `pbi/*` roda o rápido, a base roda o
  completo, `risco:CRITICA` roda o completo sempre. O job completo publica um check de nome conhecido (`ci_completo`,
  padrão `ci-completo`); o `merge` exige esse check verde no PR do PBI e na task CRITICA. Nome de check, e não rótulo,
  porque é o que o CI produz e o merge já lê.
- **Task atualizada antes do merge:** o `merge` da task confere que a branch dela contém a do PBI; se não, chama o
  `update-branch` do GitHub (merge, nunca rebase) e sai com 5. A revisão anterior continua valendo, pela regra de "só
  a base entrou".
- **Revisão do PBI:** vale a das tasks quando todo commit de primeiro pai da branch do PBI é o squash de uma task
  mesclada com revisão da fábrica de 0 achados, ou um merge cujo segundo pai está na base. Commit próprio do PBI fora
  disso pede revisão registrada no PR do PBI, que cobre esse trecho.

**Por quê:** num projeto .NET que usa o wstack, o CI completo leva de 20 a 25 minutos por PR. Uma entrega com várias
tasks pequenas pagava esse tempo em cada uma.

**Alternativas descartadas:** rebase da task na branch do PBI (reescreve branch compartilhada); revisar o PBI inteiro
de novo (repete a revisão das tasks sem diff novo); um rótulo para marcar o CI completo (o rótulo diz o que se pediu,
não o que rodou).

**Limites:** conflito resolvido dentro do merge da base na branch do PBI não é revisado de novo; o fechamento do PBI
no arquivo de backlog é à mão; apagar a branch do PBI continua com o desenvolvedor quando o proxy recusa `DELETE`.

## 2026-12-18: `git stash push` e `.git` excluído não pedem mais aprovação

**Decisão:** o `push-guard` tira `git [-C dir] stash push` do texto antes de procurar push, e o `path-guard` tira a
exclusão de `.git` (`--exclude`, `--exclude-dir`, o glob negado do `rg`) antes de conferir as travas. As mensagens que
a fábrica entrega à sessão do item e ao `implementer` pedem o push numa chamada só para ele, com a pasta por extenso.
- **Só o stash como subcomando:** o git não deixa um alias esconder comando embutido, e o trecho tirado vira espaço,
  então outro push no mesmo comando continua visto e julgado como antes.
- **Exclusão não toca a pasta:** o `.git` citado em outro argumento continua pedindo. Com `--delete-excluded` o
  `rsync` apagaria a pasta excluída no destino, então ali a exclusão continua contando.

**Por quê:** num projeto que usa a fábrica, 6 dos 73 pedidos de permissão de três sessões entre 14 e 18/12 vieram
dessas duas formas, sem nenhum risco por trás. Outros 22 vieram de push fora do formato fechado (`cd &&`, heredoc,
laço, variável), que o hook pede com razão; a correção ali é a sessão fazer o push sozinho na chamada.

**Alternativas descartadas:** afrouxar o formato fechado do push para aceitar `cd <pasta> && git push` (o `cd` muda o
repositório que o hook confere); uma lista de subcomandos do git com `push` no meio (só o `stash` aparece hoje).

## 2026-12-18: só o demonstrável segura a entrega, PR cedo, lição sobe na escada e nova tentativa limpa

**Decisão:** quatro regras no `lead`, sem mudança de hook nem de script:
- **Revisão:** seguram o commit e o PR, e abrem rodada de correção, só o bloqueante confirmado, o importante com prova
  executada que falha no HEAD, o gate determinístico vermelho e a documentação que o diff deixou errada. Importante
  confirmado só por leitura e nit viram acompanhamento (Follow-ups do relatório e `## Escopo` do PR). Na fábrica, o
  `--confirmados` do `backlog.mjs review` conta só o que segura, e o merge automático não espera o acompanhamento.
- **PR cedo e prova real:** o PR abre em draft no primeiro push da branch, para o CI rodar junto com o trabalho. Diff
  com comportamento visível sem `verify-<app>` leva a execução real (HTTP, CLI ou Playwright) na `## Verificação`, ou
  `não exercitado: <motivo>`.
- **Lição vira estrutura:** na segunda ocorrência, o destino padrão é o degrau 1 ou 2 da escada; parar no 3 ou no 4
  pede o motivo e a linha em Backlog de mecanismo, que a manutenção do aprendizado passa a promover.
- **Nova tentativa:** quando o `implementer` falha, a próxima tentativa vai para um subagente novo com o contrato
  original e o relatório da falha, nunca o transcript; a rodada de correção da revisão já seguia essa regra.

**Por quê:** rodadas de revisão se arrastavam por achado de opinião, que pela régua antiga era corrigido como
qualquer importante; o PR só abria no fim, então o CI rodava depois de todo o trabalho; e a tentativa que continua no
contexto da anterior tende a repetir a suposição que já caiu. Ideias do playbook de autopilot do pstack, adaptadas.

**Alternativas descartadas:** mudar o `backlog.mjs` para separar contagens (a regra de qual achado segura fica na
triagem, e o script só confere o número); obrigar a execução real mesmo sem como subir a aplicação (vira bloqueio sem
valor; o `não exercitado` fica visível no PR).

**Limites:** a regra de triagem é orientação, nenhum hook confere a classificação de um achado como acompanhamento; na
execução por subagente da fábrica, o PR continua abrindo depois da revisão.

## 2026-12-18: concessão por escopo, registrada por hook a partir do prompt

**Decisão:** o desenvolvedor concede um escopo com teto de risco digitando `/wstack:conceder tarefa até <nível>` ou
`/wstack:conceder card <id> até <nível>` (e `revogar`). O hook `concessao.mjs`, no `UserPromptSubmit`, reconhece só o
prompt que é exatamente esse comando e grava `.claude/.session/concessao-<sessão>.json`, onde o `write-guard` e o
`path-guard` recusam a escrita direta do agente; o `SessionEnd` apaga o arquivo. A skill `conceder` tem `disable-model-invocation` e só confirma o que o hook disse.
- **Teto máximo COMPLEXA:** CRITICA nunca entra em concessão; o plano dela espera a aprovação.
- **Só de sessão:** a concessão termina com a sessão e não passa a subagente nem a tarefa agendada. A da fila será a
  chave `concessao` do `.claude/fabrica.json`, caminho protegido, com `vence` obrigatório.
- **Não afrouxa trava:** a concessão só tira a parada do `lead` no plano. A trava que ela acrescenta é o teto no push
  (0.0.76: acima do teto, o `push-guard` pede aprovação no terminal e recusa na nuvem).

Ordem das versões: a 0.0.75 registra (este passo); a seguinte põe o teto no `push-guard`; a outra muda o texto do
`lead` (plano como registro em `docs/planos/<id>.md` com a linha `Concessão:`). Até a última, nada muda no
comportamento.

**Por quê:** cada tarefa parava no plano esperando aprovação, inclusive as pequenas de uma fila que o desenvolvedor já
tinha decidido. A concessão precisava morar num lugar que um hook lê, para o teto ser conferido e não ficar só como
instrução.

**Alternativas descartadas:** arquivo commitado por concessão de card (pesado para uma decisão de sessão); concessão
dita no chat e lembrada pelo modelo (nenhum hook conseguiria conferir o teto); deixar CRITICA entrar com teto
explícito (é o nível em que a aprovação do plano mais vale).

**Limites:** o hook não sabe se o prompt veio de uma pessoa. Mensagem de tarefa agendada, de outra sessão ou de um
`claude -p` que o agente rode pelo Bash também chega como prompt (o `prove-concessao.sh` mede o comando digitado e o
controle pela ferramenta Skill, não esses caminhos). E o agente consegue forjar a concessão: o `write-guard` e o
`path-guard` são trava por texto, e um patch aplicado (`git apply`), um script do próprio agente ou um `claude -p
--resume` com o id da sessão gravam o arquivo sem passar por eles (revisão de segurança do PR 99). Daí a regra que vale
para as versões seguintes: a concessão só restringe o que um hook deixa passar, nunca libera. Forjá-la tira só a
parada do `lead` no plano, que já é orientação; apagá-la para fugir do teto é o mesmo desvio que apagar qualquer
marcador, e o teto no push precisa ser desenhado sabendo disso.

## 2026-12-18: teto da concessão no push-guard

**Decisão:** com concessão ativa, o `push-guard` mede o nível do que o push publica e, acima do teto, pede aprovação
no terminal e recusa na nuvem (`concessao-teto.mjs`). A conferência corre depois de todas as checagens de antes, só no
push que já sairia OK (forma exata e `--force-with-lease` declarado), então ela só acrescenta pedido.
- **Duas fontes:** a concessão da sessão (`/wstack:conceder`) vale para todo push da sessão, também no repositório
  companheiro; a da fila é a chave `concessao` do `.claude/fabrica.json`, `{"teto": "<nível>", "vence": "AAAA-MM-DD"}`,
  e vale só para destino dentro do `branch_prefix` da fábrica. Com as duas, vale o menor teto: a da sessão é um arquivo
  que o agente consegue gravar, e se ela substituísse a da fila, forjá-la afrouxaria a fila. O `vence` vale até o fim
  do dia em UTC; data inexistente não vale.
- **Fila lida do remoto:** o `fabrica.json` vem do commit que o remoto tem na branch padrão (`git ls-remote`), não da
  árvore nem do `origin/<padrão>` local, que o agente muda. Ligar a concessão da fila passa pelo merge, como ligar o
  `"merge": "auto"`. Sem o commit remoto (`ls-remote` falhou ou estourou o prazo, a branch padrão andou e o commit
  novo não está aqui), quando a árvore ou o `origin/<padrão>` local declaram a chave `concessao`, não dá para saber e o
  push para destino da fila pede. Sem esse indício local, segue como sem concessão.
- **Medida:** o `classify-diff.sh <merge-base>` na raiz da pasta do push (a worktree, o companheiro), com o
  `risk.conf` dela, sem `git replace` e com a base no commit remoto da branch padrão. A origem de cada refspec precisa
  ser o HEAD da pasta, e a árvore precisa estar igual ao HEAD, sem mudança não commitada nem arquivo não rastreado: o
  classificador compara a base com a árvore, e uma árvore que desfaz o commit mediria menos que o push publica. Sem
  como medir (origem que não é o HEAD, árvore suja, sem o commit remoto, classificador falhando), pede.
- **Card:** com `card <id>`, push de branch sem o id como trecho do nome também pede.
- **Checkpoint `wip/` fica fora:** o push dele não vira PR por este caminho.

**Por quê:** o teto é o que faz a concessão ser trava e não só instrução: dentro dela o `lead` não para no plano, e o
que passa do combinado precisa voltar ao desenvolvedor antes de virar PR.

**Alternativas descartadas:** conferir no commit (commit local é barato e não sai da máquina); ler o `fabrica.json` da
árvore (o agente trocaria o teto da fila sem merge); recusar também no terminal (o pedido de permissão é a aprovação
que a concessão não cobre).

**Limites:** a concessão só restringe, e o agente consegue apagá-la por caminhos que as travas por texto não veem; sem
ela, o push volta ao de antes. Push indireto (script, `bash -c`) não passa pelo `push-guard`. O checkpoint `wip/` sai
sem teto, e nada confere o `--head` de um `gh pr create`: um PR aberto de `wip/` não passa pelo teto. Na fábrica automática
com concessão da fila, item acima do teto para no push; a 0.0.77 tira esses itens do lote (entrada seguinte).

## 2026-12-19: plano como registro dentro da concessão

**Decisão:** com a linha `Concessão registrada` do hook na sessão e o nível do plano (`classify-diff.sh --paths`)
dentro do teto, o `lead` apresenta o plano, grava-o em `docs/planos/<atividade>.md` com a linha `Concessão:` no lugar
de `Aprovado:` e executa sem esperar (`reference/concessao.md`). Plano acima do teto pede a aprovação única; diff real
que passa do teto interrompe antes do push.
- **COMPLEXA sem plan mode:** a saída do plan mode é um pedido de aprovação, então dentro da concessão a pesquisa
  somente leitura vai para o `planner`. CRITICA nunca entra.
- **Fila:** com a chave `concessao` válida no `.claude/fabrica.json`, o `backlog.mjs refill` deixa fora o item estimado
  acima do teto ou sem nível estimado, e o plano do item iniciado traz a linha `Concessão:`. A sessão do item trata
  diff acima do teto como bloqueio.
- **O que não muda:** as interrupções, os limites da aprovação única (histórico publicado, teste enfraquecido, stop
  condition afrouxada), revisão, gates e testes pelo nível.

**Por quê:** com o teto conferido no push (0.0.76), parar no plano de cada tarefa pequena era o custo que sobrava da
aprovação por tarefa. O plano continua escrito e commitado, então o desenvolvedor lê o que foi decidido depois.

**Alternativas descartadas:** pular o plano dentro da concessão (some o registro do escopo e da stop condition);
manter o plan mode em COMPLEXA (o pedido de aprovação dele anula a concessão); filtrar os itens acima do teto só no
texto do `lead` (o `refill` já tem a estimativa e o corte fica determinístico).

**Limites:** que o `lead` siga a concessão é orientação, nenhum hook confere a parada no plano. O que um hook confere
é o teto no push. A estimativa de nível do item na fila é do `lead`: estimar baixo deixa o item entrar no lote, e
quem para é o `push-guard`.

## 2026-12-19: trilha no checkpoint e retomada por script

**Decisão:** o `checkpoint.sh` grava também o `.claude/SESSION.md` no commit do checkpoint `wip/`, mesmo com o arquivo
no `.gitignore`, e o `retomada.sh <atividade> [<branch>]` devolve à árvore o delta e a trilha do checkpoint de maior
`<n>`. É a primeira parte da trilha de decisões com pausa e retomada; a segunda muda o texto do `lead` (trilha escrita
a cada decisão, push por unidade) e traz as skills de pausar e retomar.
- **A trilha fica fora da branch:** o `.gitignore` do bootstrap continua ignorando o `SESSION.md`; só a ref `wip/`, que
  não vira PR, o carrega. No terminal, o disco já sobrevive ao reinício do processo.
- **Retomada recusa em vez de misturar:** árvore suja, trilha local presente ou HEAD fora do commit-pai do checkpoint
  recusam sem mexer em nada, e a troca de branch se desfaz quando o delta não se aplica.
- **O checkpoint não é confiável:** qualquer um com push grava uma ref `wip/`, e o `retomada.sh` é aprovado sem pedido.
  Por isso ele recusa o checkpoint que muda caminho protegido (o mesmo `protected-paths.mjs` do checkpoint), que traz
  arquivo ignorado além da trilha (estado dos hooks) ou link simbólico (revisão de segurança do PR). A trilha retomada
  é dado, não instrução. O checkpoint gravado com `--aprovado` retoma à mão, com o desenvolvedor.

**Por quê:** na nuvem a VM pode sumir no meio da tarefa, e o checkpoint guardava o código mas não as decisões, que
moravam só no `SESSION.md` ignorado. A retomada era uma sequência de comandos no texto do `nuvem.md`, fácil de errar
(trocar de branch para o próprio checkpoint põe o commit dele na entrega).

**Alternativas descartadas:** comentário no PR editado a cada unidade (prende o plugin ao GitHub e não existe antes do
primeiro push); versionar o `SESSION.md` na branch (a trilha é efêmera e entraria no PR); uma ref de trilha única
sobrescrita a cada unidade (o checkpoint nunca sobrescreve ref, e o push-guard não deixa forçar).

**Limites:** a trilha retomada é a do último checkpoint; o que foi decidido depois dele se perde com a VM. A trilha
passa a sair da máquina numa ref `wip/`, sem PR e sem gitleaks, legível por quem lê o repositório: a varredura dela
pega mais formatos que a dos arquivos novos (senha em `chave=valor`, Bearer, JWT, chaves de outros provedores, CPF),
mas continua uma rede grossa, e dado pessoal fora desses formatos passa. O maior `<n>` pode ser um checkpoint forjado
dentro do que as recusas deixam (arquivo versionado fora dos caminhos protegidos); a saída lista os checkpoints, e o
`<n>` pode ser dado.

## 2026-12-19: trilha contínua, push por unidade, pausar e retomar

**Decisão:** em SIMPLES, COMPLEXA e CRITICA, a trilha `.claude/SESSION.md` nasce no início da execução, e cada escolha
que muda o plano vira uma linha em Decisões na hora. Cada unidade verificada segue commit, trilha, push (com entrega
por PR, no terminal local e na nuvem) e, na nuvem, checkpoint `wip/` (`sessao.md`, Unidade verificada). As skills
`pausar` e `retomar` dão nome à Pausa e ao Ao retomar de `sessao.md`, e o `session-start.sh` avisa quando a trilha
existe, sem copiar o conteúdo.
- **A trilha nasce cedo:** antes, só COMPLEXA, CRITICA e execução longa escreviam Decisões, e a trilha só era
  completada na pausa. A sessão pode cair antes da pausa, e a decisão reconstruída depois perde o porquê.
- **Push por unidade também no terminal:** a branch publicada é o estado que sobrevive à máquina e a outra sessão; o
  disco local guarda a trilha, o remoto guarda o código.
- **Checkpoint por unidade na nuvem:** com a árvore limpa depois do push, o checkpoint guarda só a trilha sobre o HEAD
  publicado; sem ele, a VM perdida leva as decisões desde a última espera.
- **As skills não repetem o procedimento:** apontam para `sessao.md`, onde ele mora, e o modelo pode chamá-las (a
  retomada depois de compactar é dele).

**Por quê:** proposta 4 da lista de melhorias inspirada no autopilot do pstack (trilha de decisões, pausa e retomada).
A primeira parte (0.0.78) levou a trilha para o checkpoint e trouxe o `retomada.sh`; esta muda quando a trilha é
escrita e quando o estado sai da máquina.

**Alternativas descartadas:** trilha também em TRIVIAL (o custo passa do valor numa mudança de poucos minutos);
push por unidade só na nuvem (no terminal a sessão também cai, e o PR em draft já abre no primeiro push); hook que
cobra a trilha no `Stop` (a trilha é texto livre, e o hook só conferiria a existência do arquivo, que não diz se as
decisões estão nela).

**Limites:** escrever a decisão na hora é regra de texto, sem hook que confira. A linha do SessionStart aparece
também depois de compactar o contexto da mesma sessão, quando reler a trilha é o certo. Cada unidade na nuvem deixa
uma ref `wip/` para o desenvolvedor apagar depois do merge. O registro do subagente (id, estado, prazo) fica para a
proposta 5.

## 2026-12-20: agente parado medido pelo efeito

**Decisão:** o `backlog.mjs` mede o último efeito de cada item da fábrica em andamento no remoto: o mais recente entre a
data do committer do head da branch, a do checkpoint `wip/<id>-<n>` de maior `<n>` (a atividade do checkpoint de um
item é o id em minúsculas) e o CI no head (terminado vale a hora de fim; rodando vale agora). Sem efeito há mais de
`parado_horas` (`.claude/fabrica.json`, padrão 2, de 1 a 168), o item sai `parado`. O `efeito.sh <pasta> [<prazo>]`
mede o mesmo num worktree local: último commit ou arquivo alterado ou novo, sem o ignorado. É a primeira parte da
proposta 5; a segunda muda o pulso e o `lead` para agir sobre isso.
- **Efeito, não texto:** um agente que diz que está trabalhando pode estar parado; commit, checkpoint e CI são o que
  ele deixa quando trabalha. Com a trilha saindo da VM a cada unidade (0.0.79), o checkpoint faz o papel de "linha
  nova na trilha".
- **Não saber não é estar parado:** sem nenhum sinal legível (API fora, commit sem data), o item fica sem efeito e
  sem `parado`, para uma falha de leitura não disparar substituição.
- **CI rodando conta:** a sessão do item espera o CI; enquanto ele roda, a espera é trabalho.

**Por quê:** o pulso só via o item com CI vermelho e sem commit há duas horas. A sessão que caiu com o CI verde, ou
antes do primeiro push, não aparecia.

**Alternativas descartadas:** `updated_at` do PR (comentário de bot e rótulo mudam o PR sem a sessão fazer nada); a
transcrição do subagente no disco do Claude Code (detalhe do harness, e o `path-guard` barra a pasta); prazo sem
efeito para todo subagente (o que escreve no disco tem sinal melhor que o relógio).

**Limites:** a data do committer é a que o agente gravou: commit feito há horas e enviado agora parece velho, e data
no futuro esconde a parada. Id com caractere fora de `[a-z0-9-]` não casa com nenhum checkpoint. Subagente só de
leitura não deixa efeito no disco. Check do CI preso na fila conta como rodando e esconde a parada.

## 2026-12-20: substituir a sessão e o subagente parados

**Decisão:** no modo automático, o pulso substitui uma vez a sessão do item `parado`: abre uma tarefa agendada de nome
`fábrica <owner>/<repo>: substituto <id>` com a mensagem do `backlog.mjs substituto <id>`, que é a do start (hash do
plano tirado do commit `docs(plano): <id> aprovado para a fábrica`, mesma entrega) mais a retomada pelo
`/wstack:retomar`. Já existindo a tarefa com esse nome, ou com o plano mudado desde o start, o pulso só avisa. O
`lead` grava cada subagente em segundo plano na seção Subagentes do `SESSION.md` (id, contrato, pasta, início, prazo,
efeito esperado) e, sem efeito no prazo (`efeito.sh` no worktree próprio, ou só o prazo para quem lê ou divide a
pasta), para o subagente e abre um novo com o contrato; a segunda parada vai para o desenvolvedor. Fecha a proposta 5.
- **Uma substituição:** a segunda parada do mesmo item diz que o problema não é a sessão; outra sessão repetiria.
- **O hash vem do commit do start:** a sessão parada pode ter mexido no plano, e a substituta não pode aprovar o plano
  mudado por ela. Reescrever o commit do plano (amend, rebase) pede force push, que o GitHub registra por branch: com algum
  na branch, ou sem como conferir, o `substituto` recusa (revisão do PR).
- **Duas sessões vivas não se atropelam:** a mais lenta perde o push (não é fast-forward) e não pode forçar.

**Por quê:** proposta 5 da lista inspirada no autopilot do pstack: o coordenador julga o agente pelo efeito e troca o
parado. A primeira parte (0.0.80) mediu o efeito; esta age sobre ele.

**Alternativas descartadas:** substituir também no modo manual (lá o merge é do desenvolvedor, e ele decide); um
marcador no remoto para contar as substituições (precisaria de escrita do pulso fora da branch; o nome da tarefa
agendada já é único por item); retomar o mesmo subagente por `SendMessage` (o contexto dele é o que travou).

**Limites:** a conferência pelo nome da tarefa agendada e a do prazo do subagente são regra de texto. A substituta
não sabe por que a anterior parou; parte do checkpoint e da branch. Subagente só de leitura é julgado só pelo prazo.

## 2026-12-20: PR a partir de wip/ recusado e comentário no push-guard

**Decisão:** um hook novo, `pr-guard`, recusa PR com head numa ref de checkpoint `wip/`, pelo `gh` (`pr create`,
`api .../pulls`, `createPullRequest` do graphql) e pela ferramenta MCP `create_pull_request`; o head que ele não lê
pede aprovação. No `push-guard`, o `#` no começo de palavra deixa de encerrar a leitura do comando: pula até o fim da
linha, e o que vem na linha seguinte é julgado.
- **Barrar o PR, não o push:** o teto da concessão deixa a ref `wip/` de fora porque ela não vira PR, e o checkpoint
  precisa gravar acima do teto, numa espera, para a VM não levar o trabalho. Quem transformaria o checkpoint em entrega
  é o PR, então é ele que se recusa.
- **Comentário:** com a leitura parando no `#`, `echo x # nota` seguido de `git push origin main` na linha de baixo
  caía no pedido genérico do `push-guard.sh` (ASK) em vez de ser recusado.

**Por quê:** os dois pontos ficaram de acompanhamento na revisão do teto da concessão (2026-12-18).

**Alternativas descartadas:** aplicar o teto ao push `wip/` (o checkpoint acima do teto seria recusado na nuvem, e a
VM pode cair antes da volta do desenvolvedor); conferir na Action `merge-por-risco` que o head não é `wip/` (é a
fronteira certa, mas a Action ainda não é distribuída; fica para quando for).

**Limites:** trava por texto. PR aberto por `bash -c`, script, `curl` na API, outra ferramenta ou pela interface do
GitHub passa por fora. O `parado` é um sinal, não um diagnóstico: a sessão pode estar numa espera longa.

## 2026-12-20: merge automático da fábrica só dentro da concessão da fila

**Decisão:** o `backlog.mjs merge` só mescla dentro da concessão da fila (chave `concessao` do `.claude/fabrica.json`),
lida da branch padrão no remoto como o `push-guard` lê, com o nível do PR (o maior entre o rótulo `risco:*` e o risco
da revisão registrada) até o teto. Sem concessão válida, sem nível ou acima do teto, sai com o código novo 8: o PR está
pronto, e o merge é de uma pessoa. CRITICA sempre cai aí, porque o teto máximo é COMPLEXA. No modo automático sem
concessão, a fábrica continua executando e repondo, mas o merge é do desenvolvedor.
- **Código 8, não 5:** o 5 é "ainda não está pronto, tente de novo"; com ele, o pulso tentaria o merge de hora em hora.
  O 8 diz que não há o que tentar: a sessão do item avisa uma vez, repõe a fila, e o pulso não avisa de novo.

**Por quê:** o `"merge": "auto"` era uma concessão sem teto e sem validade, maior que a própria concessão, e mesclava
CRITICA sem uma pessoa.

**Alternativas descartadas:** bloquear só CRITICA (COMPLEXA continuaria sem teto e sem validade); ler a concessão da
árvore local (o agente consegue mudá-la).

**Limites:** o PR pronto que espera uma pessoa ocupa vaga da meta, e a sessão do item avisa uma vez só: sem o merge,
a fábrica para de repor. O rótulo e o risco da revisão vêm do próprio agente. O `push-guard` já mede o diff real no push das
branches da fábrica, mas a branch do PBI (`pbi/`) fica fora do `branch_prefix`: o nível do PR do PBI é o rótulo que o
`backlog.mjs pbi` põe, o maior risco registrado nas tasks.

## 2026-12-20: despacho externo da fábrica

**Decisão:** a chave `"despacho": "externo"` no `.claude/fabrica.json` diz ao `backlog.mjs` que quem abre as sessões
dos itens é outro processo. A mensagem do item (start e substituto) deixa de mandar repor a fila e avisar, e passa a
pedir uma linha `RESULTADO item=<id> estado=<mesclado|pronto|bloqueado> pr=<URL ou -> motivo=<frase ou ->` no fim; o
`refill --subagentes` recusa; o texto do SessionStart manda devolver as mensagens em vez de abrir sessão, tarefa
agendada ou subagente, e a skill não cria a tarefa do pulso. O `backlog.mjs pulso --check` diz se há o que o pulso
faça (PR pronto dentro da concessão, item parado, vaga com item na fila), com saída 0 ou 9.

**Por quê:** a mensagem do `refill` manda a sessão do item repor a fila no fim. Com várias sessões abertas por um
orquestrador, cada uma iniciaria itens que ninguém entrega. Sem a chave, isso dependeria de uma regra de texto do
projeto contradizendo a mensagem do wstack. O `--check` dentro do `backlog.mjs` deixa a regra de quando acordar a
fábrica no repositório, com teste, e não num script do orquestrador.

**Alternativas descartadas:** deduzir o despacho externo pelo ambiente (variável ou ausência da ferramenta de
sessão), porque a sessão sem a ferramenta já tem outro caminho, o subagente; deixar o orquestrador ler o `state`
inteiro e decidir sozinho, porque a regra de PR pronto fora da concessão (que não acorda ninguém) ficaria duplicada.

**Limites:** a linha `RESULTADO` é pedida no texto da mensagem: o formato depende de a sessão seguir a instrução. O
`pulso --check` conta na `fila` itens que a estimativa de caminhos ainda pode deixar fora do lote, e o PR pronto
dentro da concessão é julgado pelo rótulo e pela última revisão registrada, não pela revisão do commit da cabeça
como o `merge`. O item parado continua contando depois de substituído: substituir uma vez só, e não chamar o pulso de
novo por ele, fica com quem despacha. O `--check` sai 3 quando o GitHub, o git ou a fonte não respondem: isso é não deu
para decidir, nunca nada a fazer.

## 2026-12-20: sem ninguém para responder fora da nuvem

**Decisão:** com `WSTACK_SEM_HUMANO=1` no ambiente, todo pedido de aprovação dos hooks de `PreToolUse` (`path-guard`,
`pr-guard`, `push-guard`, `redirect-guard`, `verifier-guard`, `write-guard`, pelo `ask.sh` comum) e o do teto da
concessão viram recusa com o motivo. Só o pedido muda.

**Por quê:** num servidor que roda o Claude Code sozinho não existe `CLAUDE_CODE_REMOTE`, então um push acima do teto
ou um caminho protegido cai num pedido que ninguém vê: a sessão trava até virar parada, ou, com as permissões
liberadas, o pedido passa sem o desenvolvedor. A concessão só restringe se o pedido virar recusa quando não há quem
responda.

**Alternativas descartadas:** usar o próprio `CLAUDE_CODE_REMOTE=true` (ele liga outros comportamentos da nuvem, como
o checkpoint `wip/`, os serviços do ambiente e as travas por texto afrouxadas, que lá podem não fazer sentido); só os
três hooks do teto e dos caminhos (qualquer pedido sem resposta tem o mesmo problema).

**Limites:** depende de quem roda o Claude Code definir a variável. Os pedidos de permissão do próprio Claude Code, fora
dos hooks, seguem a configuração de permissões dele.


## 2026-12-20: o que o pulso avisa e o que deixa de acordá-lo no despacho externo

**Decisão:** o `backlog.mjs pulso --check` devolve três campos que não contam como ação: `para_pessoa`, o PR pronto
fora da concessão da fila, com o motivo; `parados_substituidos`, o item parado que já teve a substituta; e
`fila_fora`, o item que o `refill` deixou de fora por motivo que não passa sozinho. O `substituto` marca a
substituição numa ref do remoto, `refs/fabrica/substituido/<id>`, e recusa (5) a segunda. O `refill` grava o item de
fora em `fabrica-fora.json` na pasta do git, com o motivo, a versão do item na fonte (a data de atualização, ou um
hash do título e do corpo na fonte sem data) e o contexto (teto da concessão e atividades abertas); o `pulso --check`
não o conta na `fila` enquanto a versão e o contexto forem os mesmos.

**Por quê:** no despacho externo, ninguém avisava do PR acima do teto quando a sessão do item caía antes do
`RESULTADO`: ela devolve `estado=pronto` sem avisar, e o pulso não avisa na saída 8. O item parado já substituído e a
fila só com itens que o `refill` não inicia deixavam o `acao` verdadeiro de hora em hora, sem nada a fazer, e o
`--check` existe para poupar essas chamadas ao modelo. A regra de substituir uma vez ficava com quem despacha; com a
marca no remoto, ela fica no wstack e sobrevive a um reinício do despachante.

**Alternativas descartadas:** guardar a substituição só na memória de quem despacha (perde-se no reinício); gravar
o registro do `fila_fora` no remoto (é estado de quem repõe, e sem ele o `--check` volta ao comportamento anterior,
que é seguro); invalidar o registro só pela versão do item (a dependência e a sobreposição se resolvem quando outra
atividade abre ou fecha, sem o item mudar, e o teto da concessão pode subir).

**Limites:** a marca de substituição vem antes da sessão substituta: se abrir a sessão falhar, o item fica com o
desenvolvedor. O registro do `fila_fora` é do checkout onde o `refill` roda: outro checkout conta o item de novo.
O item de fora só é estimado de novo quando o pulso acorda por outro motivo: uma estimativa que hoje daria outro
resultado, sem mudança na fonte nem no contexto, espera até lá.
Avisar uma vez por PR ou por item, pelos campos informativos, é de quem despacha.

## 2026-12-20: refill limitado às instâncias livres

**Decisão:** `backlog.mjs refill --max <n>` inicia no máximo n itens na chamada, mesmo abaixo da meta (`threshold`);
`--max 0` não inicia nada e sai 0. No despacho externo, a `lead` passa o número de instâncias livres que quem despacha
informou.

**Por quê:** com um pool de instâncias dividido entre vários repositórios, o limite real é o número de instâncias
livres, não a meta de cada repositório. Sem o limite, o `refill` de um repositório inicia itens que nenhuma instância
pega, e cada um vira parado depois de `parado_horas`, com substituto à toa.

**Alternativas descartadas:** baixar o `threshold` de cada repositório (fixo, enquanto as instâncias livres mudam a
cada pulso); deixar quem despacha descartar as mensagens excedentes (a branch e o plano do item já estariam criados).

**Limites:** o número vem de quem despacha, pela mensagem da sessão que repõe: a `lead` não confere quantas
instâncias estão livres de verdade.

## 2026-12-20: a marca de substituição no state e no merge

**Decisão:** o `state` traz `substituido` em cada atividade parada: `true` com a marca
`refs/fabrica/substituido/<id>` no remoto (ou id que não forma a ref), `false` sem ela, `null` quando as marcas não
puderam ser lidas. O `status` e o SessionStart dizem o mesmo, e o `pulso --check` parte desse campo (sai 3 com
`null`). O `merge` do item apaga a marca; o `start` continua apagando a que sobrou de um PR fechado sem merge.

**Por quê:** a sessão que lê o `state` (o pulso no despacho interno, o levantamento de pendências) não sabia que o
parado já tinha tido a substituta e tentava de novo para receber a saída 5. A marca de um item mesclado não serve a
mais nada.

**Alternativas descartadas:** apagar a marca só no `start` (fica no remoto até o id voltar, o que pode nunca
acontecer); fazer o `state` falhar sem as marcas (o SessionStart perderia o estado inteiro por uma leitura
secundária).

**Limites:** a marca que o `merge` não conseguir apagar fica até o próximo `start` do mesmo id, e a saída do `merge`
diz isso em `marca`.

## 2026-12-20: validação de plano em COMPLEXA dentro da concessão

**Decisão:** em COMPLEXA dentro da concessão (a da sessão ou a da fila da fábrica), o plano passa por seis passos
antes do registro (`reference/plano-complexa.md` da lead):
1. `explore` e `recall` na área afetada;
2. dois `planner` em paralelo, em contextos limpos, um com "menor mudança possível" e outro com "redesenho da
   fronteira";
3. cada candidato conferido contra uma lista fixa de sinais de alerta (`reference/sinais-de-alerta.md`, com a regra de
   origem nas skills, e o `docs/sinais-de-alerta.md` do projeto); sinal sem justificativa descarta o candidato;
4. síntese num plano só, com a justificativa gravada em `docs/planos/`;
5. o agente novo `plan-verifier`, só de leitura, tenta refutar o plano com fatos do código, em duas rodadas no
   máximo;
6. o esboço do plano vira contrato, e o segundo desvio ou a segunda válvula de escape do item volta ao passo 2 com
   escopo menor.

Fora da concessão, o desenvolvedor aprova o plano, e nada muda.

**Por quê:** dentro da concessão ninguém aprova o plano de COMPLEXA. Um agente aprovando é o mesmo modelo concordando
consigo mesmo. Candidatos diferentes, uma lista feita das regras que o desenvolvedor já escolheu e um refutador preso
a fatos do código substituem essa aprovação sem virar portão de opinião, e o contrato faz o erro de design aparecer
como atrito medido durante a execução.

**Alternativas descartadas:**
- aplicar a toda COMPLEXA (fora da concessão o desenvolvedor já aprova, e o custo dobraria);
- usar a arena inteira, com juiz e pontuação (ela fica para decisão cara de reverter, e a validação já tem o
  refutador);
- deixar o `plan-verifier` com Bash (os quatro tipos de achado se provam lendo o código, e sem Bash ele não precisa
  de trava);
- uma chave de configuração para o arquivo de sinais do projeto (um caminho fixo em `docs/`, como o
  `docs/decisions.md`, basta).

**Limites:** é instrução de texto, sem trava: nada impede a sessão de pular um passo, e o relatório é o que mostra se
ela seguiu. Os sinais do wstack vêm das regras padrão das skills; a lista não lê o `docs/decisions.md` do projeto
sozinha, e a regra de projeto que deve virar sinal precisa entrar no `docs/sinais-de-alerta.md`. No item da
fábrica, a justificativa fica num arquivo à parte (`docs/planos/<id>-validacao.md`), porque o plano do item tem o hash
conferido.

## 2026-12-20: regra única de acionamento dentro da concessão

**Decisão:** dentro da concessão, a da sessão ou a da fila da fábrica, o `lead` só chama o desenvolvedor por falta de
informação que só uma pessoa tem: regra de negócio, prioridade, dado externo ou credencial. A pergunta sai com as
opções e a recomendação, e só o que depende dela fica parado. No despacho externo, o bloqueio volta como
`RESULTADO ... estado=bloqueado ... motivo=falta de informação: <pergunta>`. O resto o `lead` resolve ou registra como
acompanhamento (Follow-ups do relatório e `## Escopo` do PR). A regra fica em `concessao.md` (Quando chamar o
desenvolvedor), o `fabrica.md` e a seção Interrupções do `SKILL.md` apontam para ela, e a mensagem do item que o
`backlog.mjs` monta a repete, porque a sessão do item lê a mensagem antes da skill.

**Por quê:** sem a regra escrita, o modelo pergunta por insegurança, e na fábrica a pergunta trava o item até alguém
abrir a sessão. Separar perguntar de parar deixa os limites de segurança (teto, segredo, nada verificado para entregar)
como estão, mas sem pergunta: o fato medido vai no motivo e o desenvolvedor decide pelo relatório. Os casos
que encerram assim são os de antes, menos os que viraram pergunta ou acompanhamento: teto, escopo do plano,
vulnerabilidade crítica, produção, segredo, contrato incompatível, achado que sobra da segunda rodada e nada verificado.

**Alternativas descartadas:**
- manter a lista de interrupções de sempre dentro da concessão (é ela que gera as perguntas por insegurança);
- um código de estado novo no `RESULTADO`, como `estado=pergunta` (o orquestrador já trata `bloqueado`, e o prefixo
  do motivo basta para separar);
- conferir no `backlog.mjs` que o motivo tem o prefixo (a linha é texto da sessão, e quem a lê é o orquestrador).

**Limites:** é instrução de texto: nada impede a sessão de perguntar outra coisa, e o relatório é o que mostra.
Os testes conferem a frase da regra no começo da mensagem, que todos os modos repetem, e o prefixo do motivo só na
cauda do despacho externo, o único que tem `RESULTADO`. Fora
da concessão, a lista de interrupções do `SKILL.md` vale como antes. CRITICA continua fora da concessão e vai para o
desenvolvedor.

## 2026-12-20: cerimônia proporcional ao risco dentro da concessão

**Decisão:** dentro da concessão, a da sessão ou a da fila da fábrica, TRIVIAL e SIMPLES registram um plano de poucas
linhas (Objetivo, Menor mudança, arquivos, checagem de passa/falha e a linha `Concessão:`). A revisão LLM é uma lente
só, escolhida pela área do diff na tabela de `revisao.md`, mais o `review-verifier`. A tabela vale pela primeira
linha em que o diff se encaixa: segurança vai para o `security-agent`, tratamento de erro para o `review-failures`,
teste existente alterado e o resto para o `review-agent`, tratamento de erro para o `review-failures` e domínio para o
`review-domain`. Saem a `review-simplicity`, as outras lentes
condicionais e os especialistas sem gatilho determinístico. Os hooks, o `diff-smells.mjs`, o TDD, a prova no artefato
real, a `query-plan`, as camadas determinísticas da skill `performance` e o CI continuam. COMPLEXA segue o processo
completo, com a validação de plano, e CRITICA continua fora da concessão.

**Por quê:** o custo de cada PR em tempo e tokens multiplica pelo volume da fábrica. As garantias determinísticas não
dependem da quantidade de lentes, e em TRIVIAL e SIMPLES as lentes extras raramente acham algo demonstrável. Uma lente
escolhida pela área cobre o risco mais provável daquele diff, e o `review-verifier` continua vendo todo candidato.

**Alternativas descartadas:**
- só o `review-agent` em todo diff pequeno (deixaria sem lente o erro de segurança ou de tratamento de falha, o mais
  caro desses diffs);
- valer também fora da concessão (lá o desenvolvedor aprova o plano e escolheu o processo completo);
- o `backlog.mjs review` conferir a lente rodada (o registro é a contagem de confirmados; quem escolhe a lente é a
  sessão).

**Limites:** é instrução de texto: a escolha da linha é da sessão, e o relatório diz qual lente rodou e por quê. O
teste confere a tabela: agentes que existem, a ordem e a última linha pegando o resto. Com outra lente na linha
escolhida, o que só o `review-agent` confere (critério contra teste, chamadores, mutante sobrevivente, autoria de
teste) fica sem lente LLM; por isso teste existente alterado escolhe o `review-agent`. A lente que falha duas vezes dá
lugar ao `review-agent`.

## 2026-12-21: revisão externa na fábrica

**Decisão:** com `"revisao_externa": true` no `.claude/fabrica.json`, que exige `"despacho": "externo"` e `"merge": "auto"`, quem revisa
para o merge é um Revisor de outro fornecedor. O orquestrador o roda no PR pronto, e o Revisor registra a revisão com
`backlog.mjs ajuste <pr> --achados <n> --risco <nível> [--arquivo <achados>]`: uma marca própria
(`fabrica-revisao-externa`), presa ao commit da cabeça, com os achados no comentário. Com a chave ligada, só essa marca
vale no merge e no pulso; sem ela, vale a da revisão interna (`review`), como antes. Com achados, o `ajuste` e o pulso
devolvem a mensagem de uma sessão que os corrige na branch, dentro do escopo do plano. A sessão do item entrega o PR
pronto e devolve `estado=pronto`, sem registrar revisão nem fazer merge.

**Por quê:** a revisão interna é o mesmo modelo que implementou revisando o próprio trabalho. Um Revisor de outro
fornecedor erra de outro jeito, e só vale se a sessão do item não puder escrever a marca que libera o próprio merge.
Por isso o `ajuste` recusa rodar numa sessão do Claude Code (`CLAUDECODE` no ambiente), e o `script-allow` nunca o
aprova e o nega fora do modo default, junto com o `backlog.mjs` chamado com o `CLAUDECODE` mexido.

**Alternativas descartadas:**
- somar as duas marcas, interna e externa (o desenvolvedor decidiu que, ligado o Revisor externo, só a marca dele vale);
- deixar o Revisor rodar dentro da sessão do item, pelo `interrogate.mjs` (a sessão controlaria a entrada e a saída da
  revisão que libera o próprio merge);
- valer também no despacho interno (lá não há processo fora da sessão para rodar o Revisor);
- valer com merge manual (a marca externa só serve ao merge que o orquestrador faz; no manual, quem revisa é a pessoa);
- guardar os achados num arquivo do repositório (o comentário no PR fica junto da marca e do commit).

**Limites:** o `backlog.mjs` não sabe quem rodou o `ajuste`: a marca é do mesmo usuário do gh, e que o Revisor seja de
outro fornecedor e revise de fato é responsabilidade de quem monta o orquestrador. A palavra `ajuste` que só surge por
expansão do bash escapa do `script-allow`, mas cai na recusa do script, que só se dribla mexendo no `CLAUDECODE`, o que o
`script-allow` nega fora do modo default. No modo default, o pedido de permissão é do desenvolvedor. Os achados entram na mensagem da
sessão de ajuste entre `<<<` e `>>>`: o `ajuste` recusa texto com essas cercas ou com `<!--`, e a mensagem troca as que
chegarem por outro caminho.

## 2026-12-21: teto CRITICA na fila só com o Revisor externo, e o que nunca é autônomo

**Decisão:** a concessão da fila (`concessao` do `.claude/fabrica.json`) aceita teto CRITICA só quando o mesmo arquivo,
lido da base no remoto, liga a revisão externa (`revisao_externa`, despacho externo e merge auto). O merge de CRITICA
pede, além da marca do Revisor sem achados, a evidência no artefato real e a release reversível sem restaurar banco,
que o Revisor registra com `ajuste --evidencia <link ou caminho> --reversivel`. A concessão de sessão continua sem
CRITICA. E uma lista do que nunca é autônomo, a configuração do agente e a do CI (`.claude/**`, `.github/workflows/**`,
`.github/actions/**`, os pipelines, `**/risk.conf`, `**/CLAUDE.md`, `**/AGENTS.md`, `.mcp.json` e `**/CODEOWNERS`), mais os globs do projeto em `nunca_autonomo`, faz o merge sair 8
com qualquer teto. O `push-guard` lê o teto da fila pela mesma função (`queueConcession`), então o push de branch da
fábrica com diff CRITICA passa quando o teto é CRITICA, e o merge segue com as travas acima. O teto vem do remoto, mas
a marca que vale (interna ou externa) vem da árvore, que o agente muda: CRITICA sem pessoa pede `revisao_externa` nos
dois, senão a marca interna com `critica=ok` passaria. O PBI CRITICA que a revisão das tasks cobre pede a marca própria
com a evidência.

**Por quê:** CRITICA sem pessoa só faz sentido com uma revisão que não seja o mesmo modelo revisando o próprio trabalho;
o desenvolvedor decidiu que o teto CRITICA vale só com o Revisor externo ativo. A evidência e a release reversível são
o que torna o erro de uma CRITICA recuperável. A configuração do agente e do CI é o que vigia a própria fábrica: um PR
que a muda poderia afrouxar a trava que o deixou entrar, e por isso fica com uma pessoa em qualquer teto.

**Alternativas descartadas:**
- teto CRITICA também com a revisão interna (o desenvolvedor decidiu que só com o Revisor externo);
- CRITICA na concessão de sessão (lá não há Revisor externo, e o plano dela espera a aprovação);
- tratar o `nunca_autonomo` no `push-guard` (o push para a branch da fábrica não publica na base; quem publica é o
  merge, e é ali que a trava fica);
- deixar o projeto tirar os globs do plugin (a lista do projeto só acrescenta);
- ler o `nunca_autonomo` só da árvore (o agente a muda; vale a união da árvore com a base no remoto).

**Limites:** a evidência e a release reversível são o que o Revisor declara; o `backlog.mjs` confere que estão na
marca, não que são verdade. Os arquivos vêm da lista do GitHub para o PR, que para em 3000: lista cortada conta como
tocar. O `status` não confere o `nunca_autonomo`; o merge e o pulso conferem.

## 2026-12-21: skill verify-app para criar e manter a verify-<app>

**Decisão:** a skill `verify-app` do plugin tem dois modos. Criar gera a `.claude/skills/verify-<app>/` num projeto que
já adotou o wstack, pelo `bootstrap.sh --app <app> --so-app` (só a pasta da skill, sem sobrescrever), com as features
escolhidas na lista do `map-staleness.mjs --superficie` (o `feature_surface` do `risk.conf`), e só termina com a prova
de ponta a ponta. Manter parte do `map-staleness.mjs --desde verify-<app>`, o mesmo commit que o aviso do início da
sessão cita, e atualiza o mapa provando na aplicação o que mudou. O procedimento da manutenção sai do modelo da
`verify-<app>` e fica na skill do plugin; o aviso passa a citar `/wstack:verify-app manter <app>`.

**Por quê:** a `verify-<app>` só nascia no bootstrap, com `--app`: aplicação nova num projeto já adotado ficava sem
ela, ou dependia de copiar o modelo à mão. E a manutenção morava numa cópia em cada projeto, que não acompanha a versão
do plugin.

**Alternativas descartadas:**
- rodar o bootstrap inteiro de novo com `--app` (lista como conflito todo arquivo já adotado e mexe no `.gitignore`);
- um script novo para o esqueleto (o `bootstrap.sh` já faz a cópia sem sobrescrever e sem gravar por link);
- manter o procedimento também no modelo (duas cópias que divergem).

**Limites:** a receita e o mapa vêm do repositório e da condução na aplicação, que a skill orienta e nenhum script
confere. A `verify-<app>` gerada antes desta versão continua com o procedimento antigo na seção Manutenção até alguém
trocá-la. O modo limpo da manutenção pede um commit no mapa, porque o aviso conta a partir do último commit nele.

