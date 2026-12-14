# Fábrica de PRs

Com `.claude/fabrica.json` no projeto, cada sessão nova começa pelo estado das atividades (linhas `Fábrica:` do SessionStart). A meta é `threshold` atividades em execução (padrão 3). Dois modos, pela chave `merge`:
- `"manual"` (padrão): abaixo da meta, o `lead` analisa o backlog e sugere o que pode rodar em paralelo; o desenvolvedor aprova os itens; cada item aprovado vira uma sessão na nuvem que entrega um PR, e o merge é do desenvolvedor.
- `"auto"`: a fábrica é contínua. Abaixo da meta, o `lead` repõe sem perguntar (Reposição); cada sessão de item entrega o PR, registra a revisão independente, faz o squash merge pelo `backlog.mjs merge` (que apaga a branch e fecha o item na fonte) e repõe a fila; um pulso de hora em hora cobre a sessão que caiu. O `.claude/fabrica.json` é caminho protegido: ligar o modo automático é decisão do desenvolvedor.

Fora do `backlog.mjs merge`, nada da fábrica mescla, aprova PR ou liga auto-merge.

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
2. `node <plugin>/scripts/backlog.mjs refill <estimativas.json>`: conta o que está em execução (PR pronto para merge ocupa vaga), inicia os primeiros itens do lote paralelo até a meta, com a branch e o plano de cada um, e devolve `iniciados` (com a `mensagem` de cada sessão) e `fora` (com o motivo). CRITICA entra no lote; o merge dela exige a revisão crítica. A branch é a trava: item que outra sessão iniciou ao mesmo tempo sai em `fora`.
3. Abrir uma sessão por item iniciado, como no passo 2 de Itens aprovados.
4. Item em `fora` com motivo que só o desenvolvedor resolve (sem estimativa de caminhos, id fora do formato): uma linha por `PushNotification`, uma vez por item.
5. Na nuvem, garantir o pulso (abaixo).

## Pulso

Com `"merge": "auto"`, uma tarefa agendada por repositório, de hora em hora, sessão nova a cada disparo, nome `fábrica <owner>/<repo>: pulso`: antes de criar, listar as tarefas agendadas e não duplicar. Mensagem: "Rode o pulso da fábrica deste repositório (skill lead, fabrica.md, Pulso) e encerre." A sessão do pulso:
1. `backlog.mjs state`. Para cada atividade `pronto para merge`, `backlog.mjs merge <pr>`; saída 5 sem revisão registrada no commit: rodar a revisão independente (Sessão do item, passo 3), registrar e tentar de novo; atrás da base ou em conflito: seguir o passo 5 da Sessão do item.
2. Atividade com CI vermelho e sem commit novo há mais de duas horas: a sessão dela caiu. Uma linha por `PushNotification` com o PR; o pulso não corrige.
3. Reposição.

## Itens aprovados

A resposta do desenvolvedor com os itens ("1, 3 e 4", "todos do paralelo") é a aprovação única de cada um: o plano de cada item é o pedido da fila mais o escopo estimado. Item fora do grupo paralelo só entra se o desenvolvedor insistir sabendo do motivo.

Para cada item aprovado:
1. `node <plugin>/scripts/backlog.mjs start <estimativas.json> <id> <slug>`: cria a branch `<prefixo><id>/<slug>` a partir da base, com `docs/planos/<id>.md` e a linha de aprovação, faz o push e imprime a mensagem da sessão que vai executar. Código 4: o item já tem atividade; pular.
2. Abrir a sessão com essa mensagem, exata:
   - na nuvem, com a ferramenta de tarefa agendada: execução única (`run_once_at` daqui a um minuto), sessão nova a cada disparo (`create_new_session_on_fire`) e `notifications` com `push` e `email`, para o desenvolvedor receber os dois quando a sessão terminar;
   - no terminal local, `claude --cloud "<mensagem>"`; o aviso vem só pelo app, e o relatório diz isso.
3. Relatório: os itens iniciados com a branch, a sessão aberta e o que ficou de fora.

## Sessão do item

Executa como plano aprovado na nuvem (`nuvem.md`), dentro do escopo do plano: sair dele, ou uma pergunta que só o desenvolvedor responde, é bloqueio dito na primeira linha da resposta, e a sessão termina ali. Entrega por PR da própria branch, rotulado com o nível de risco. Antes de encerrar o turno, acompanhar o CI do PR até terminar e corrigir falha e achado confirmado; com merge manual, o turno só termina com o PR pronto (CI verde, sem achado confirmado) ou com o bloqueio, porque é o fim do turno que dispara o push e o e-mail.

Com `"merge": "auto"`, depois do PR:
1. Acompanhar o CI até verde, corrigindo a falha.
2. Revisão independente sobre o diff do PR contra a base, em subagentes que não carregam o contexto da implementação: as lentes e o `review-verifier` pelo pipeline da revisão (`revisao.md`), e o `review-critical` em CRITICA. Achado confirmado se corrige na branch; novo push volta ao passo 1.
3. `node <plugin>/scripts/backlog.mjs review <pr> --confirmados <n> --risco <nível do classify-diff> [--critica]`: grava no PR o resultado preso ao commit da cabeça. `--confirmados` é a contagem real; `--critica` só depois do `review-critical` sem achado confirmado.
4. `node <plugin>/scripts/backlog.mjs merge <pr>`: confere PR aberto da fábrica, base, CI verde, revisão do mesmo commit sem achado confirmado (e a crítica, se o rótulo ou a revisão dizem CRITICA) e faz o squash merge preso a esse commit; depois apaga a branch e fecha o item na fonte (`fonte` e `branch` da saída dizem o que não deu certo).
5. Saída 5 é o motivo, numa linha: CI rodando, esperar; atrás da base ou em conflito, `git fetch origin <base>`, `git merge --no-edit FETCH_HEAD`, resolver dentro do escopo, push e voltar ao passo 1 (o commit novo pede revisão nova); conflito fora do escopo é bloqueio.
6. Reposição, e só então encerrar o turno, com o relatório: PR mesclado, item fechado na fonte e itens iniciados.
