# Fábrica de PRs

Com `.claude/fabrica.json` no projeto, cada sessão nova começa pelo estado das atividades (linhas `Fábrica:` do SessionStart). A meta é `threshold` atividades em execução (padrão 3). Dois modos, pela chave `merge`:
- `"manual"` (padrão): abaixo da meta, o `lead` analisa o backlog e sugere o que pode rodar em paralelo; o desenvolvedor aprova os itens; cada item aprovado vira uma sessão na nuvem que entrega um PR, e o merge é do desenvolvedor.
- `"auto"`: a fábrica é contínua. Abaixo da meta, o `lead` repõe sem perguntar (Reposição); cada item é executado numa sessão própria, quando esta sessão consegue abrir uma, ou por um subagente desta sessão (Execução por subagente). Quem conduz o item entrega o PR, registra a revisão independente, faz o squash merge pelo `backlog.mjs merge` (que apaga a branch e fecha o item na fonte) e repõe a fila; um pulso de hora em hora cobre a sessão que caiu. A fábrica executa e repõe sozinha, mas só mescla dentro da concessão da fila (abaixo): sem ela, é uma fila automática com merge humano. O `.claude/fabrica.json` é caminho protegido: ligar o modo automático é decisão do desenvolvedor.

Fora do `backlog.mjs merge`, nada da fábrica mescla, aprova PR ou liga auto-merge.

Despacho externo: com `"despacho": "externo"` no `.claude/fabrica.json` (caminho protegido, decisão do desenvolvedor), quem abre as sessões dos itens é outro processo, não esta sessão. A `lead` roda o `refill` sem `--subagentes` e, quando quem despacha diz quantas instâncias tem livres, com `--max <n>` (o pool de instâncias é dividido entre repositórios: item iniciado sem instância para ele vira parado depois de `parado_horas` e gera substituto à toa); devolve na resposta a `mensagem` de cada item iniciado, sem abrir sessão, tarefa agendada nem subagente; a mensagem do `substituto` e a dos itens aprovados no modo manual também só são devolvidas, e o pulso não vira tarefa agendada. A sessão do item não repõe a fila nem avisa: a última linha da resposta dela é `RESULTADO item=<id> estado=<mesclado|pronto|bloqueado> pr=<URL ou -> motivo=<frase ou ->`. Para saber quando chamar o pulso, quem despacha roda `backlog.mjs pulso --check`: sai 0 com algo a fazer (PR pronto dentro da concessão da fila, item parado ainda não substituído ou vaga com item na fila) e 9 sem nada; outro código (3: GitHub, git ou fonte fora do ar) é não deu para decidir, nunca nada a fazer. O JSON traz também três campos que não contam como ação: `para_pessoa`, o PR pronto fora da concessão, com o motivo (quem despacha avisa uma vez por PR: a sessão do item devolve `estado=pronto` sem avisar, e a sessão dela pode ter caído antes do `RESULTADO`); `parados_substituidos`, o item parado que já teve a substituta (a segunda substituição é do desenvolvedor: avisar uma vez por item); e `fila_fora`, o item que o `refill` deixou de fora por motivo que não passa sozinho, até ele mudar na fonte.

Revisão externa: com `"revisao_externa": true` (só com despacho externo e `"merge": "auto"`; caminho protegido, decisão do desenvolvedor), quem revisa para o merge é um Revisor de outro fornecedor, que quem despacha roda no PR pronto. Ele registra a revisão com `backlog.mjs ajuste <pr> --achados <n> --risco <nível> [--arquivo <achados>] [--evidencia <link ou caminho>] [--reversivel]`, presa ao commit da cabeça, e o merge e o pulso só aceitam essa marca: a do `backlog.mjs review` fica como registro e não conta. Com achados, o `ajuste` devolve a `mensagem` da sessão que os corrige na branch, dentro do escopo do plano; o push dela muda o commit, e o Revisor revisa de novo. O `pulso --check` passa a contar como ação `revisao_externa_pendente` (PR pronto sem a marca) e `ajustes` (com achados, e a mensagem), e `prontos` só traz o PR com a marca sem achados. A sessão do item entrega o PR pronto e devolve `estado=pronto`, sem registrar revisão nem fazer merge. O `ajuste` recusa rodar numa sessão do Claude Code (variável `CLAUDECODE`), e o `script-allow` nunca o aprova: fora do modo default, nega. Só com a revisão externa ligada a concessão da fila aceita teto CRITICA, e o merge de CRITICA pede ainda, na marca do Revisor, `--evidencia` (link ou caminho da prova no artefato real) e `--reversivel` (release reversível sem restaurar banco); sem as duas, o merge sai 5 e o pulso põe o PR em `revisao_externa_pendente`, com o motivo. Vale também no PBI que a revisão das tasks cobre: em CRITICA, o PR do PBI pede a marca própria. O teto CRITICA vem do remoto, mas a marca que vale vem da árvore: sem `revisao_externa` nela, CRITICA sai 8.

Concessão da fila: a chave `concessao` do `.claude/fabrica.json`, `{"teto": "<TRIVIAL|SIMPLES|COMPLEXA>", "vence": "AAAA-MM-DD"}`, decisão do desenvolvedor como o `"merge": "auto"`. Com ela, a reposição deixa fora o item estimado acima do teto ou sem nível estimado, o plano do item iniciado (pela reposição ou aprovado no modo manual) traz a linha `Concessão:`, e o `push-guard` pede aprovação (na nuvem, recusa) para o push de branch da fábrica acima do teto. Vale até o fim do dia `vence` em UTC, e só depois de chegar à branch padrão no remoto; vencida, não vale, e o lote volta ao de sempre. CRITICA só entra com a revisão externa ligada no mesmo arquivo. É ela que autoriza o merge automático, até o teto: o `backlog.mjs merge` a lê da base no remoto e, fora dela, sai 8 sem mesclar.

Configuração do agente e do CI fica com uma pessoa: com qualquer teto, o `merge` sai 8 quando o diff do PR toca a configuração do agente ou do CI (`.claude/**`, `.github/workflows/**`, `.github/actions/**`, `.gitlab-ci.yml`, `.gitlab/ci/**`, `azure-pipelines.yml`, `bitbucket-pipelines.yml`, `.circleci/**`, `Jenkinsfile`, `**/risk.conf`, `**/CLAUDE.md`, `**/AGENTS.md`, `.mcp.json` e `**/CODEOWNERS`), ou um glob da lista `nunca_autonomo` do `.claude/fabrica.json`, lida da árvore e da base no remoto (glob terminado em `/` vale a pasta inteira). O pulso põe o PR em `para_pessoa`. O projeto só acrescenta globs; os do plugin não saem.

Agente parado (o pulso age sobre ele no modo automático; no manual, o `lead` diz ao desenvolvedor qual item parou, sem substituir): o `backlog.mjs state` traz, para cada item em andamento, o último efeito no remoto (commit da branch, checkpoint `wip/<id>-<n>` ou CI no head, o mais recente) e `parado` depois de `parado_horas` sem efeito (chave do `.claude/fabrica.json`, padrão 2). Por isso, na sessão do item, a atividade do `checkpoint.sh` é o id do item em minúsculas. Sem sinal legível, o item não sai parado.

A sessão que executa um item (mensagem "Execute o plano aprovado em docs/planos/<id>.md ...") não analisa o backlog: segue `nuvem.md`.

## Levantamento

Pedido de levantamento ("o que temos para fazer", pendências, próxima atividade) usa a mesma análise, com ou sem `.claude/fabrica.json`, partindo do remoto (aviso `Git:` do SessionStart resolvido antes):
1. Pendências: a fila configurada (`backlog.mjs list`) ou, sem ela, o que o levantamento encontrar (issues, `docs/`, planos, TODO do pedido), cada uma com um id curto.
2. Estimativas como na Análise abaixo; sem fila configurada, cada uma traz também `title` e `body`, que o `start` usa no plano.
3. `backlog.mjs plan` e a resposta com os três grupos: paralelo agora, depois (com o motivo) e precisa do desenvolvedor. Levantamento sem essa análise está incompleto.
4. Item aprovado segue Itens aprovados abaixo. Sem fila configurada, propor ao desenvolvedor ligar a fábrica (fonte da fila) uma vez, no fim da resposta.

## Fonte da fila

Sem `source` no `.claude/fabrica.json`, perguntar ao desenvolvedor de onde vêm as demandas, gravar a resposta e commitar:
- `{"type": "github", "label": "<rótulo>"}`: issues abertas com o rótulo;
- `{"type": "file", "path": "<arquivo>"}`: linhas `- [ ] <id>: <título>`, com a descrição indentada abaixo; `- [x]` é item feito;
- `{"type": "gitlab", "project": "<grupo/projeto>", "label": "<rótulo>"}`: issues abertas com o rótulo (`"api"` para GitLab próprio);
- `{"type": "azure", "organization": "<org>", "project": "<projeto>", "tag": "<tag>"}`: work items com a tag fora dos estados finais (`"done_state"`, padrão `Done`, é o estado que o merge grava);
- `{"type": "bitbucket", "workspace": "<ws>", "repo": "<repo>"}`: issues novas ou abertas (`"component"` filtra);
- `{"type": "command", "run": "<comando>"}`: Jira ou outra fonte; o comando imprime `[{"id", "title", "body", "url"}]`. O merge não fecha o item nessa fonte.

Task de PBI, em qualquer fonte: uma linha `pbi: <id do PBI>` no corpo do item (no arquivo, indentada abaixo dele; no comando, também o campo `pbi`). Ver PBI, abaixo.

Credencial de GitLab, Azure DevOps e Bitbucket (escrita, para o merge fechar o item): na nuvem, segredo de rede do host no ambiente (pedir com a ferramenta de credencial); no terminal, `GITLAB_TOKEN`, `AZURE_DEVOPS_TOKEN` ou `BITBUCKET_TOKEN`. Nunca no arquivo. O código, os PRs e o merge ficam no GitHub.

Sem `merge` no arquivo, perguntar uma vez se o merge é automático e gravar a resposta junto da fonte.

## Análise e sugestão

1. `node <plugin>/scripts/backlog.mjs list`: itens sem atividade aberta. Fila vazia: dizer e seguir com o pedido da sessão.
2. Estimar, por item, os caminhos que a mudança deve tocar (arquivos, pastas ou globs), as dependências de outros itens e o nível de risco provável pelas regras do `classify-diff.sh`. Fila grande ou código desconhecido: um `planner` por grupo de itens. Item ambíguo fica sem caminhos.
3. Gravar as estimativas em ordem de prioridade (a ordem da fila, salvo dependência) num JSON na pasta temporária da sessão e rodar `node <plugin>/scripts/backlog.mjs plan <estimativas.json>`. O script decide a sobreposição: com PRs abertos e o escopo dos planos deles, com as sessões locais e entre os itens. Não mover item entre os grupos à mão.
4. Apresentar a sugestão: paralelo agora, depois (com o motivo) e precisa do desenvolvedor, com título, risco e caminhos de cada item, e perguntar quais entram. Mandar a sugestão também por `PushNotification` em uma linha. A sessão para até a resposta.

## Reposição

Com `"merge": "auto"`, no lugar da Análise e sugestão, sem perguntar e sem esperar resposta:
1. `backlog.mjs list` e as estimativas como no passo 2 da Análise, gravadas na pasta temporária.
2. Escolher o meio, sem perguntar: com ferramenta para abrir sessão nesta sessão (tarefa agendada que cria sessão nova, ou `claude --cloud` no terminal), sessão por item; sem ela (é o caso de uma sessão na nuvem sem a ferramenta), subagente por item. No despacho externo, sempre o `refill` sem `--subagentes`, e o passo 4 é devolver as mensagens.
3. `node <plugin>/scripts/backlog.mjs refill <estimativas.json>`, com `--subagentes` no segundo caso: conta o que está em execução (PR pronto para merge ocupa vaga), inicia os primeiros itens do lote paralelo até a meta, com a branch e o plano de cada um, e devolve `iniciados` (com a `mensagem` de cada um) e `fora` (com o motivo). Com `--max <n>`, inicia no máximo n itens nesta chamada, mesmo abaixo da meta (0 não inicia nada). Com `--subagentes`, a meta é o menor entre `threshold` e `subagentes` do `.claude/fabrica.json` (padrão 2), e a mensagem é a do subagente. CRITICA entra no lote e entrega o PR com a revisão crítica, e o merge é seu. A branch é a trava: item que outra sessão iniciou ao mesmo tempo sai em `fora`.
4. Sessão por item: abrir uma por item iniciado, como no passo 2 de Itens aprovados. Subagente por item: seguir Execução por subagente.
5. Item em `fora` com motivo que só o desenvolvedor resolve (sem estimativa de caminhos, id fora do formato, acima do teto da concessão da fila): uma linha por `PushNotification`, uma vez por item. O `refill` grava o item de fora (salvo sem vaga agora ou iniciado por outra sessão) com o motivo e a versão dele na fonte, num arquivo da pasta do git (`fabrica-fora.json`), e o `pulso --check` deixa de contá-lo na `fila` até o item mudar na fonte, o teto da concessão mudar ou uma atividade abrir ou fechar.
6. Na nuvem, garantir o pulso (abaixo), salvo no despacho externo.

## Execução por subagente

Sem ferramenta para abrir sessão, esta sessão conduz cada item iniciado até o merge, sem pedir permissão nem confirmação para nenhum passo abaixo (o push, aqui e no `implementer`, vai numa chamada só para ele: `git -C <pasta do worktree> push -u origin <branch>`, com a pasta por extenso e sem `cd`, `&&`, variável, heredoc ou laço no mesmo comando; o push-guard pede aprovação para qualquer outra forma):
1. Worktree próprio por item, na branch dele: `git fetch origin <branch>` e `git worktree add <pasta temporária>/fabrica-<id> -B <branch> FETCH_HEAD`.
2. Um `implementer` em segundo plano por item, com a `mensagem` do refill, exata, e o caminho do worktree como pasta de trabalho. Ele implementa, testa, commita e faz push; não abre PR. Registro, prazo e conferência pelo efeito no worktree do item, como em `delegacao.md` (Subagente em segundo plano).
3. Quando ele volta: as lentes e o `review-verifier` sobre o diff da branch contra a base, em subagentes que não carregam o contexto da implementação (`revisao.md`; em TRIVIAL e SIMPLES, a lente única pela área do diff), e o `review-critical` em CRITICA; achado que segura a entrega (`revisao.md`, etapa 3) se corrige no worktree, com push, e o de acompanhamento vai para a descrição do PR. Depois o PR da branch para a `base` que o refill devolveu (a branch do PBI, em task de PBI; senão a base do projeto), rotulado com o nível de risco, pela API REST.
4. CI: `backlog.mjs ci <pr> --esperar 1500` em segundo plano, uma espera por PR. Saída 7 (ainda rodando no fim da espera, por exemplo com o runner ocupado e o PR na fila) é normal: começar outra espera igual, sem avisar ninguém. O próprio `ci` reexecuta uma vez o job do GitHub Actions cancelado ou estourado. Saída 6 é falha: Falha de CI, abaixo. Saída 0: seguir.
5. `backlog.mjs review <pr> --confirmados <n> --risco <nível>` e `backlog.mjs merge <pr>`, como nos passos 3 a 5 da Sessão do item. Atrás da base: trazer a base, push e voltar ao passo 4; se só a base entrou desde a revisão, o `merge` aceita a revisão anterior (o diff do item contra a base é o mesmo pelo `git patch-id`) e diz isso em `revisao`; mudança do próprio item pede revisão nova. Saída 8 (PR pronto, mas fora da concessão da fila): o merge é do desenvolvedor; avisar (Relatório) e seguir para o passo 6, nunca tentar de novo.
6. Depois do merge (ou da saída 8): remover o worktree, reposição (com `--subagentes`) e o aviso ao desenvolvedor (Relatório).

Itens independentes andam em paralelo: enquanto um espera o CI, outro é implementado ou revisado.

### Falha de CI

Diagnosticar antes de chamar alguém, lendo o log do job (`gh api repos/<owner>/<repo>/actions/jobs/<id>/logs`):
- Job cancelado por tempo ou por o runner parar: o `ci` já reexecutou uma vez; cancelado de novo é falha de ambiente, que vai para o desenvolvedor (abaixo).
- Teste que falha por instabilidade ou ambiente (teste de tempo sob carga, limite de pulls do Docker Hub, corrida já descrita nos gotchas): reexecutar uma vez (`gh api -X POST repos/<owner>/<repo>/actions/runs/<run>/rerun-failed-jobs`). Se repetir, corrigir o teste num commit próprio, sem pular nem desligar, com a prova de que ele ainda pega o defeito original (o teste corrigido falha com o defeito reintroduzido).
- Regressão da mudança: corrigir no worktree do item, revisar de novo (passo 3) e enviar.
- Falha que vem da base (o mesmo teste falha na base, e outro PR o corrige): esperar o PR da correção entrar, trazer a base para a branch sem o desenvolvedor pedir e voltar ao passo 4.

### Relatório

O desenvolvedor só é chamado para o que exige uma pessoa: apagar a branch remota quando o `merge` diz que não conseguiu (o proxy da nuvem recusa `DELETE` de ref), registrar runner ou criar segredo, merge de PR que não é da fábrica e a falta de informação que só uma pessoa tem, como decisão de produto (`concessao.md`, Quando chamar o desenvolvedor). Sem outra pergunta no meio do ciclo.

Aviso por `PushNotification`, uma linha, quando um PR da fábrica fica pronto para o merge de uma pessoa (modo manual, ou saída 8 do `merge` no automático), quando um item é mesclado e quando algo da lista acima precisa dele. Fora disso, não interromper. Pedido de andamento ("como está?") responde com `backlog.mjs status`: uma tabela por PR com cada check, o que falta e o que é do desenvolvedor (normalmente nada).

## Pulso

Com `"merge": "auto"`, uma tarefa agendada por repositório, de hora em hora, sessão nova a cada disparo, nome `fábrica <owner>/<repo>: pulso`: antes de criar, listar as tarefas agendadas e não duplicar. Mensagem: "Rode o pulso da fábrica deste repositório (skill lead, fabrica.md, Pulso) e encerre." No despacho externo, não criar a tarefa: quem despacha chama a sessão do pulso quando o `pulso --check` sai 0. A sessão do pulso:
1. `backlog.mjs state`. Para cada atividade `pronto para merge`, `backlog.mjs merge <pr>`; saída 5 sem revisão registrada no commit: rodar a revisão independente (Sessão do item, passo 3), registrar e tentar de novo; atrás da base ou em conflito: seguir o passo 5 da Sessão do item; saída 8: nada, nem aviso, porque a sessão do item já avisou (senão o desenvolvedor recebe um aviso por hora).
2. Atividade com `parado` no `state` (sem commit, checkpoint `wip/` nem CI há mais de `parado_horas`): a sessão dela caiu ou travou. O texto de uma sessão dizendo que trabalha não conta. Substituir uma vez: `backlog.mjs substituto <id>` marca a substituição no remoto (`refs/fabrica/substituido/<id>`, que o `state` mostra como `substituido` e o `merge` do item apaga) e recusa a segunda, nos dois despachos; abrir com a `mensagem` dele, exata, uma tarefa de nome `fábrica <owner>/<repo>: substituto <id>`, como em Itens aprovados (execução única daqui a um minuto, sessão nova a cada disparo, `push` e `email`). Saída 5 do `substituto` (o motivo na saída: já substituído uma vez, plano mudado desde o início, force push na branch, item que voltou a ter efeito): não substituir, uma linha por `PushNotification` com o PR ou a branch e o motivo. A sessão parada, se ainda estiver viva, perde o push para a substituta (não é fast-forward) e não pode forçar. No despacho externo, devolver a `mensagem` do `substituto` com o id, em vez de abrir a tarefa.
3. Reposição.

## Itens aprovados

A resposta do desenvolvedor com os itens ("1, 3 e 4", "todos do paralelo") é a aprovação única de cada um: o plano de cada item é o pedido da fila mais o escopo estimado. Item fora do grupo paralelo só entra se o desenvolvedor insistir sabendo do motivo.

Para cada item aprovado:
1. `node <plugin>/scripts/backlog.mjs start <estimativas.json> <id> <slug>`: cria a branch `<prefixo><id>/<slug>` a partir da base, com `docs/planos/<id>.md` e a linha de aprovação, faz o push e imprime a mensagem da sessão que vai executar. Código 4: o item já tem atividade; pular.
2. Abrir a sessão com essa mensagem, exata:
   - na nuvem, com a ferramenta de tarefa agendada: execução única (`run_once_at` daqui a um minuto), sessão nova a cada disparo (`create_new_session_on_fire`) e `notifications` com `push` e `email`, para o desenvolvedor receber os dois quando a sessão terminar;
   - no terminal local, `claude --cloud "<mensagem>"`; o aviso vem só pelo app, e o relatório diz isso;
   - no despacho externo, devolver a mensagem na resposta, sem abrir nada.
3. Relatório: os itens iniciados com a branch, a sessão aberta e o que ficou de fora.

## Sessão do item

Executa como plano aprovado na nuvem (`nuvem.md`), dentro do escopo do plano: sair dele, diff acima do teto da linha `Concessão:` do plano (`classify-diff.sh` contra a base), ou falta de informação que só uma pessoa tem (regra de negócio, prioridade, dado externo, credencial), é bloqueio dito na primeira linha da resposta, e a sessão termina ali. A falta de informação é a única razão para chamar o desenvolvedor (`concessao.md`, Quando chamar o desenvolvedor): a pergunta sai com as opções, e no despacho externo o `RESULTADO` traz `estado=bloqueado motivo=falta de informação: <pergunta>`. O resto a sessão resolve ou registra como acompanhamento na `## Escopo` do PR. Entrega por PR da própria branch para a base que a mensagem diz (a branch do PBI, em task de PBI), rotulado com o nível de risco, aberto em draft no primeiro push (`paralelo.md`, Entrega por PR). Antes de encerrar o turno, acompanhar o CI do PR até terminar e corrigir falha e achado confirmado; com merge manual, o turno só termina com o PR pronto (CI verde, sem achado que segura a entrega) ou com o bloqueio, porque é o fim do turno que dispara o push e o e-mail.

Item com nível COMPLEXA (o `classify-diff.sh --paths` com o escopo do plano): antes da primeira edição, a validação de plano (`plano-complexa.md`), com a justificativa em `docs/planos/<id>-validacao.md` no primeiro commit da sessão. Validação que termina em bloqueio é bloqueio do item.

Com `"merge": "auto"`, depois do PR:
1. Acompanhar o CI até verde, corrigindo a falha.
2. Revisão independente sobre o diff do PR contra a base, em subagentes que não carregam o contexto da implementação: as lentes e o `review-verifier` pelo pipeline da revisão (`revisao.md`; em TRIVIAL e SIMPLES, a lente única pela área do diff), e o `review-critical` em CRITICA. Achado que segura a entrega (`revisao.md`, etapa 3) se corrige na branch, e novo push volta ao passo 1; o de acompanhamento vai para a `## Escopo` do PR e não segura o merge.
3. `node <plugin>/scripts/backlog.mjs review <pr> --confirmados <n> --risco <nível do classify-diff> [--critica]`: grava no PR o resultado preso ao commit da cabeça. `--confirmados` é a contagem real dos achados que seguram a entrega, sem os de acompanhamento; `--critica` só depois do `review-critical` sem achado confirmado.
4. `node <plugin>/scripts/backlog.mjs merge <pr>`: confere PR aberto da fábrica, base, CI verde, revisão do mesmo commit sem achado confirmado (e a crítica, se o rótulo ou a revisão dizem CRITICA) e faz o squash merge preso ao mesmo commit; depois apaga a branch e fecha o item na fonte (`fonte` e `branch` da saída dizem o que não deu certo). Só mescla dentro da concessão da fila da base no remoto, com o nível do rótulo e da revisão até o teto.
5. Saída 5 é o motivo, numa linha: CI rodando, esperar; atrás da base ou em conflito, `git fetch origin <base>`, `git merge --no-edit FETCH_HEAD`, resolver dentro do escopo, push e voltar ao passo 1 (se só a base entrou, o `merge` aceita a revisão anterior; resolução de conflito muda o diff e pede revisão nova); conflito fora do escopo é bloqueio. Em task de PBI, o próprio `merge` traz a branch do PBI por merge (`update-branch`) quando ela andou: esperar o CI e rodar o `merge` de novo. Saída 8 é o PR pronto, mas fora da concessão da fila (sem ela, sem nível de risco, acima do teto ou com diff no que nunca é autônomo): o merge é do desenvolvedor. Avisar por `PushNotification` com o PR e o motivo (no despacho externo, sem aviso: `estado=pronto` no `RESULTADO`) e seguir para o passo 6, sem tentar de novo nem procurar outro caminho de merge.
6. Reposição, e só então encerrar o turno, com o relatório: PR mesclado (ou pronto para o merge do desenvolvedor), item fechado na fonte e itens iniciados. No despacho externo, sem reposição nem aviso: a última linha da resposta é o `RESULTADO` que a mensagem pede.

## PBI

Entrega com várias tasks que só fazem sentido juntas, num projeto com CI completo demorado: agrupar num PBI. Item sem `pbi:` segue avulso, com PR para a base e o CI completo, como sempre. Use PBI quando as tasks vão para produção juntas e o CI completo por task custa caro; use item avulso quando cada mudança se sustenta sozinha.

- `list` mostra o PBI como um grupo, com as tasks e o estado de cada uma; estimar as tasks `na fila`, não o PBI (o `plan` deixa o PBI em "depois"). Duas tasks do mesmo PBI que tocam os mesmos caminhos não rodam juntas, pela regra de sempre.
- A primeira task iniciada cria `<pbi_prefix><n>/<slug>` (padrão `pbi/`) a partir da base; cada task nasce dela, e o PR da task vai para ela. O `refill` e o `start` devolvem essa `base`.
- `merge` da task: revisão registrada e CI verde, que no PR para `pbi/*` é o CI rápido do projeto. Se a branch do PBI andou, o `merge` a traz por merge (`update-branch`) e para; com o CI verde de novo, a revisão anterior vale (só a base entrou). Task CRITICA exige também o check do CI completo (`ci_completo`, padrão `ci-completo`) verde. Depois, fecha a task na fonte; a saída `pbi.proximo` diz o que falta.
- Com todas as tasks mescladas, `node <plugin>/scripts/backlog.mjs pbi <n>`: traz a base para a branch do PBI por merge, abre o PR dela para a base com as tasks e rotula com o maior risco entre elas. Código 5: task aberta ou conflito com a base (resolver por merge na branch do PBI). Depois, o ciclo de sempre: CI (`backlog.mjs ci`), `merge`.
- `merge` do PBI: todas as tasks mescladas, CI verde com o check do CI completo e revisão. Se a branch do PBI só tem o squash das tasks mescladas pela fábrica e merges da base, a revisão é a das tasks, e nada se revisa de novo; commit próprio do PBI fora das tasks pede revisão desse trecho, registrada com `backlog.mjs review` no PR do PBI. Depois, fecha o PBI na fonte (no arquivo, marcar `[x]` à mão).
- Branch do PBI só anda por merge: nunca rebase nem force push nela.

Contrato com o CI do projeto, que o workflow precisa seguir: PR com base `pbi/*` roda o CI rápido; PR com base na base do projeto roda o completo; PR com o rótulo `risco:CRITICA` roda o completo sempre. O job completo publica um check com o nome de `ci_completo`; sem ele verde, a fábrica não mescla PBI nem task CRITICA.
