# Fábrica de PRs

Com `.claude/fabrica.json` no projeto, cada sessão nova começa pelo estado das atividades (linhas `Fábrica:` do SessionStart). Abaixo do limite (`threshold`, padrão 2 atividades em andamento), o `lead` analisa o backlog e sugere o que pode rodar em paralelo; o desenvolvedor aprova os itens; cada item aprovado vira uma sessão na nuvem que entrega um PR. O merge é sempre do desenvolvedor: nada da fábrica mescla, aprova PR ou liga auto-merge.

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
- `{"type": "command", "run": "<comando>"}`: Jira, Azure Boards ou outra fonte; o comando imprime `[{"id", "title", "body", "url"}]`, e a credencial vem do ambiente, nunca do arquivo.

## Análise e sugestão

1. `node <plugin>/scripts/backlog.mjs list`: itens sem atividade aberta. Fila vazia: dizer e seguir com o pedido da sessão.
2. Estimar, por item, os caminhos que a mudança deve tocar (arquivos, pastas ou globs), as dependências de outros itens e o nível de risco provável pelas regras do `classify-diff.sh`. Fila grande ou código desconhecido: um `planner` por grupo de itens. Item ambíguo fica sem caminhos.
3. Gravar as estimativas em ordem de prioridade (a ordem da fila, salvo dependência) num JSON na pasta temporária da sessão e rodar `node <plugin>/scripts/backlog.mjs plan <estimativas.json>`. O script decide a sobreposição: com PRs abertos e o escopo dos planos deles, com as sessões locais e entre os itens. Não mover item entre os grupos à mão.
4. Apresentar a sugestão: paralelo agora, depois (com o motivo) e precisa do desenvolvedor, com título, risco e caminhos de cada item, e perguntar quais entram. Mandar a sugestão também por `PushNotification` em uma linha. A sessão para até a resposta.

## Itens aprovados

A resposta do desenvolvedor com os itens ("1, 3 e 4", "todos do paralelo") é a aprovação única de cada um: o plano de cada item é o pedido da fila mais o escopo estimado. Item fora do grupo paralelo só entra se o desenvolvedor insistir sabendo do motivo.

Para cada item aprovado:
1. `node <plugin>/scripts/backlog.mjs start <estimativas.json> <id> <slug>`: cria a branch `<prefixo><id>/<slug>` a partir da base, com `docs/planos/<id>.md` e a linha de aprovação, faz o push e imprime a mensagem da sessão que vai executar. Código 4: o item já tem atividade; pular.
2. Abrir a sessão com essa mensagem, exata:
   - na nuvem, com a ferramenta de tarefa agendada: execução única (`run_once_at` daqui a um minuto), sessão nova a cada disparo (`create_new_session_on_fire`) e `notifications` com `push` e `email`, para o desenvolvedor receber os dois quando a sessão terminar;
   - no terminal local, `claude --cloud "<mensagem>"`; o aviso vem só pelo app, e o relatório diz isso.
3. Relatório: os itens iniciados com a branch, a sessão aberta e o que ficou de fora.

## Sessão do item

Executa como plano aprovado na nuvem (`nuvem.md`), dentro do escopo do plano: sair dele, ou uma pergunta que só o desenvolvedor responde, é bloqueio dito na primeira linha da resposta, e a sessão termina ali. Entrega por PR da própria branch, rotulado com o nível de risco. Antes de encerrar o turno, acompanhar o CI do PR até terminar e corrigir falha e achado confirmado; o turno só termina com o PR pronto (CI verde, sem achado confirmado) ou com o bloqueio, porque é o fim do turno que dispara o push e o e-mail.
