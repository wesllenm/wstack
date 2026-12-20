# Sinais de alerta do plano

Lista fixa que a validação de plano em COMPLEXA (`plano-complexa.md`, passo 3) confere em cada candidato e o `plan-verifier` confere no plano sintetizado. Cada sinal vem de uma regra padrão das skills do wstack, citada pelo id. O projeto acrescenta os seus em `docs/sinais-de-alerta.md`, quando existir, no mesmo formato e com a regra de origem (uma entrada do `docs/decisions.md` ou do `CLAUDE.md`).

Sinal presente não descarta sozinho: descarta quando o candidato não traz a justificativa que cita a regra e mostra, com caminho ou trecho, por que ela não se aplica ali. "Fica mais limpo" ou "pode precisar depois" não é justificativa.

| Sinal | Como reconhecer no plano | Regra |
|---|---|---|
| Abstração compartilhada com um só usuário | interface, classe base, módulo `Shared` ou componente genérico novo que só uma feature usa hoje | `vertical-slice` [ARQ-05], skill `subtract-before-you-add` |
| Acesso a dados fora da slice | a feature lê ou grava a tabela, o repositório ou o handler de outra slice, em vez de evento ou módulo compartilhado explícito | `vertical-slice` [ARQ-02] |
| Repositório genérico de CRUD | `Update`, `ExecuteUpdate` ou `IQueryable` genéricos expostos por um repositório | `vertical-slice` [ARQ-05] |
| API pública mudando sem versão | campo removido ou renomeado, tipo ou semântica mudados num endpoint já publicado, sem versão nova na URL | `api-design` [API-06], `continuous-delivery` [EVT-05] |
| Efeito externo sem `Idempotency-Key` | operação que chama provedor, dispara pipeline, envia notificação ou altera estado em integração externa, sem a chave | `api-design` [API-05], `resilience` [RES-02] |
| Migração não reversível | `Down` ausente ou destrutivo, coluna removida ou renomeada sem expansão-contração | `db-evolution` [DAT-01] [DAT-03] |
| Release que não volta sem restaurar o banco | a versão anterior do código não roda com o schema ou os dados que esta release deixa | `continuous-delivery` [DEL-01] |
| Payload de evento mudando de forma não aditiva | campo removido, renomeado ou com tipo novo num evento publicado | `event-driven` [EVT-05] |
| Evento crítico sem outbox | evento de que outro processo depende publicado fora da transação da mudança de estado | `event-driven` [EVT-01] [EVT-02] |
| Consumidor não idempotente | consumidor novo sem deduplicação por id da mensagem ou chave de negócio | `event-driven` [EVT-03] |
| Chamada externa sem timeout | cliente novo de serviço externo ou de modelo sem timeout explícito | `resilience` [RES-01] |
| Escrita concorrente sem controle de versão | registro editável por mais de um usuário ou processo sem token de concorrência | `concurrency` [CON-01] |
| Opção, parâmetro ou caminho novo sem uso | configuração, flag ou parâmetro que nenhum chamador do plano usa | skill `subtract-before-you-add` |
| Teste existente removido ou enfraquecido | o plano só fecha se um teste existente mudar de expectativa sem que o pedido peça | skill `test-audit`, seção Aprovação única do `SKILL.md` |
