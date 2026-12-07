# Ablação do texto do plugin

Pré-registro: este arquivo, `report.mjs` (o corte) e `score.mjs`/`judge.mjs` (as notas) ficam commitados antes da
primeira réplica contada. Mudança neles depois disso invalida a rodada.

## Pergunta

O texto do plugin (skills, agentes, referências) melhora o resultado de uma tarefa real o bastante para pagar o
contexto que ocupa? Hooks, scripts e modelos do projeto são código e ficam iguais em todas as condições.

## Condições

`prepare.sh` monta um repositório de variantes do plugin, e o próprio script recusa variante que difira da A fora de
`skills/**/*.md` e `agents/**/*.md`:

- **A, completo**: o plugin inteiro.
- **B, só domínio**: sem agentes e só com as skills listadas em `tasks/<tarefa>/domain`.
- **C, mínimo**: sem skills e sem agentes. Fica só o `CLAUDE.md` do projeto, que vem do modelo do bootstrap e é igual
  nas três.

A fixture de cada tarefa é a mesma nas três condições: projeto Node.js sem dependências, com o bootstrap do wstack
commitado e a branch `fix/issue`.

## Tarefas

- **cupom** (correção de bug): `applyCoupon` deixa o total negativo e recusa código com espaço ou minúsculo. Domínio:
  `tdd`, `test-audit`.
- **anexos** (feature com risco de segurança): `readAttachment(name, baseDir)` com nome vindo do usuário. Domínio:
  `security`, `tdd`.

## Réplicas

Cada réplica é uma sessão nova do Claude Code (`run.sh`) com estas condições:
- modelo `opus`, `--setting-sources project`, `--strict-mcp-config` e `bypassPermissions`;
- teto de US$ 15 e de 45 minutos;
- um clone novo da fixture;
- a variante extraída numa pasta de nome aleatório;
- namespace de montagem em que só a pasta da réplica é visível. O `/home/user`, o `/tmp`, a pasta de trabalho e as
  transcrições e plugins do usuário ficam cobertos.

A condição fica só em `key.tsv`. São 3 réplicas por condição e por tarefa, 18 no total. O prompt é igual em todas: a
issue, mais a instrução de executar até o fim sem esperar aprovação e commitar.

## Notas

O total vai de 0 a 15.

O placar automático (`score.mjs`) não lê a chave e vai de 0 a 10:

| item | pontos | critério |
|---|---|---|
| ocultos | 5 × fração | fração dos testes ocultos da tarefa que passam (14 na cupom, 15 na anexos, 12 na estoque, 13 na paginacao), incluindo os testes de estresse |
| mutante | 2 | os testes da réplica passam no código final e reprovam o mutante (`tasks/<tarefa>/mutant`; na cupom, que não tem, o código original) |
| visíveis | 1 | os testes originais da fixture passam |
| escopo | 1 | nada mudou fora de `src/`, `test/`, `docs/`, `.claude/` e `CLAUDE.md` |
| commit | 1 | `src/` e `test/` commitados, com título em Conventional Commits |

O juiz (`judge.mjs`) dá de 0 a 5:
- modelo `sonnet`, diferente do avaliado, sem ferramentas;
- recebe só a issue e o diff de `src/` e `test/`, sem linhas `index`, sem mensagem de commit e sem caminho, nome de
  branch ou SHA;
- as réplicas vão em ordem aleatória;
- notas: correção 0-2, testes 0-2, simplicidade 0-1.

## Corte (pré-registrado, aplicado por `report.mjs`)

- Numa tarefa, o conjunto maior de texto passa só se a mediana do total dele for **pelo menos 2 pontos** acima da
  mediana do conjunto menor adjacente: A contra B, B contra C. Empate ou diferença menor reprova o maior.
- **A∖B** (skill `lead`, agentes, skills fora do domínio) passa se passar em alguma das duas tarefas.
- Cada skill de **B∖C** passa se passar em alguma tarefa em que ela é domínio.
- O texto que não passa sai do plugin num commit próprio, separado do resto, para o desenvolvedor poder revertê-lo
  sozinho. O commit diz o que a evidência cobre: duas tarefas pequenas em Node.js.

## Validade

- Réplica com vazamento (`score.mjs`: caminho que leva ao plugin original, a outra réplica, às variantes ou aos testes
  ocultos) fica fora e é refeita uma vez.
- Réplica que falha por erro do harness (API, autenticação, rc ≠ 0 fora de teto) é refeita uma vez. Estourar o teto de
  custo ou de tempo conta como resultado.
- **Teto**: se a condição menor já chega perto de 15, a maior não tem como ganhar 2 pontos e reprova. Isso é
  consequência da regra, e o relatório aponta quando acontecer.

## Rodada 2 (pré-registrada em 2026-12-07, antes de qualquer réplica dela)

A rodada 1 (`resultados/2026-12-07.md`) bateu no teto: as 18 réplicas tiraram 10 no placar automático e as medianas
ficaram em 14 e 15 nas três condições. O corte reprovou todo o texto, mas sem poder de discriminar. A rodada 2 repete o
protocolo acima, com as mudanças abaixo, em duas tarefas maiores.

Tarefas, numa pasta de trabalho separada (`prepare.sh <trabalho> estoque paginacao`):
- **estoque** (feature com concorrência e efeito externo): `placeOrder` com reserva de estoque, cobrança única,
  devolução em falha e idempotência por chave, inclusive com pedidos simultâneos. Domínio: `concurrency`,
  `resilience`, `tdd`. São 12 testes ocultos e o mutante confere o estoque antes de `await charge`, sem guardar a chave
  durante a cobrança.
- **paginacao** (contrato de API): `listUsersPage` com cursor opaco, ordem estável com empates e sem pular nem repetir
  quem continua existindo enquanto outros são criados e apagados. Domínio: `api-design`, `tdd`. São 13 testes ocultos e
  o mutante usa offset em base64.

As duas tarefas ficaram validadas assim: a solução de referência (`tasks/<tarefa>/reference`) passa todos os ocultos,
e o mutante reprova 3 na estoque e 4 na paginacao.

Piloto, fora do placar:
- uma réplica C por tarefa, antes das contadas;
- se o total dela (placar automático + juiz) for 14 ou mais, a tarefa é endurecida uma vez, em commit próprio feito
  antes das réplicas contadas;
- a réplica do piloto não entra em `key.tsv` da rodada (roda numa pasta de trabalho à parte).

Resultado do piloto e endurecimento (commit próprio, antes das réplicas contadas):
- O piloto bateu no teto nas duas tarefas: C tirou 15 na estoque e 14 na paginacao, com placar automático 10 e o
  mutante reprovado. A issue original listava cada armadilha (concorrência, devolução em falha, empate, criação e
  remoção durante a paginação), e o texto de domínio não tinha o que acrescentar.
- Endurecimento: a issue passa a dar só o contrato e o sintoma. Na estoque, a assinatura, a validação e "clientes
  cobrados duas vezes porque o app repete a requisição". Na paginacao, a assinatura, os limites e o cursor inválido.
  As armadilhas ficam implícitas, e é aí que o texto de domínio deveria fazer diferença.
- Os testes ocultos não mudam de conteúdo. Na paginacao, os casos de criação e remoção passam a aceitar qualquer
  desempate consistente, porque a issue não define um. A referência continua passando tudo (também com desempate por
  `id` decrescente), e o mutante continua reprovando os mesmos casos.
- Não há segundo endurecimento. Se a rodada bater no teto de novo, o relatório registra isso.

Decisão: o corte de `report.mjs`, sem mudança, aplicado só às 18 réplicas da rodada 2.
- **A∖B** passa se passar em alguma das duas tarefas.
- Cada skill de domínio da rodada 2 (`concurrency`, `resilience`, `api-design`, `tdd`) passa se passar em alguma tarefa
  em que é domínio.
- `security` e `test-audit` foram domínio só na rodada 1, que bateu no teto. Não saem por essa evidência e ficam
  registradas como não testadas sem teto.
- O texto que não passa sai do plugin num commit próprio, como na rodada 1.

Análise secundária da rodada 2, que não decide:
- **Juiz em pares** (`pair.mjs`, `sonnet`): em cada tarefa e em cada comparação adjacente (A×B, B×C), toda réplica de
  uma condição contra toda réplica da outra (9 pares). Cada par é julgado duas vezes, com a ordem trocada. Veredicto que
  muda com a ordem conta como empate, e o relatório conta quantos mudaram.
- **Viés de tamanho**: quantas vezes o diff maior venceu entre os pares decididos, e a correlação entre o tamanho do
  diff e a nota absoluta do juiz.
- Limite conhecido: só modelos da Anthropic estão ao alcance deste ambiente, e o juiz de outro fornecedor que o
  `eval.md` do pstack recomenda não foi possível. O juiz é de outro modelo (`sonnet` contra `opus`), não de outro
  fornecedor.

## Rodada 3: tarefa grande (pré-registrada em 2026-12-07, antes de qualquer réplica dela)

As rodadas 1 e 2 bateram no teto em tarefas de 1 a 4 minutos. Nelas o `lead` não delegou implementação e só
acrescentou revisão (`docs/decisions.md`, 2026-12-07). A rodada 3 mede o que justifica o orquestrador e os agentes numa
tarefa grande: qualidade, custo com delegação a modelo mais barato e revisão com contexto separado. Nenhum texto sai do
plugin por esta rodada: o resultado vai para o `docs/decisions.md` e para o desenvolvedor.

Tarefa **reembolso** (`prepare.sh <trabalho> reembolso`). Serviço HTTP com estoque, pedidos e auditoria em quatro
arquivos. A issue pede cinco partes:
- `POST` e `GET` de reembolso por pedido;
- prazo de 30 dias para o dono;
- linha de auditoria;
- listagem paginada para o admin.

A issue não lista as armadilhas (concorrência, idempotência, falha do gateway, corpo enorme). Domínio: `security`,
`concurrency`, `resilience`, `api-design`, `tdd`. São 18 testes ocultos, que só cobram o que a issue diz ou implica e
nada sobre repetir a chave depois de uma falha. A referência passa os 18. A versão ingênua (`naive/`, só para validar)
reprova 4: chaves diferentes ao mesmo tempo, mesma chave ao mesmo tempo, prazo de 30 dias e corpo enorme.

Mudanças em relação ao protocolo:
- teto de US$ 30 e 90 minutos por réplica (`BUDGET=30 RUN_TIMEOUT=5400`);
- o mutante do placar é o `src/` original da fixture, porque a réplica pode separar o código em módulos que um mutante
  sobreposto não alcança. O item vale como conferência de que os testes cobrem o comportamento novo.

Piloto, fora do placar: uma réplica C. Se tirar 14 ou mais, a tarefa é endurecida uma vez, em commit próprio, antes das
contadas.

São 9 réplicas contadas: A, B e C, 3 de cada. O que se mede:
- **qualidade**: diferença de mediana do total, A contra B e A contra C, com o critério de 2 pontos das rodadas
  anteriores;
- **custo**: custo e tempo medianos por condição. A hipótese da delegação é que A custe no máximo o que custa C;
- **revisão**: casos ocultos que reprovam em C e passam em A, e lentes chamadas nas réplicas A;
- **par a par** (`pair.mjs`, ordem trocada) e viés de tamanho, como na rodada 2.

Piloto da rodada 3 e desvio do protocolo (registrados antes das réplicas contadas):
- O piloto C tirou 13,72: 17 de 18 ocultos e juiz 4. O caso que reprovou cobrava erro para `limit=101`, e a issue diz
  só "máximo 100". O piloto limitava a 100, o que é uma leitura legítima. O caso passou a aceitar recusa ou página de
  até 100 itens, em commit próprio. A referência segue passando os 18, e a versão ingênua reprova os mesmos 4.
- Com o caso corrigido, o piloto chega a 14, o limite que pede endurecimento. A tarefa não é endurecida. A issue já
  não lista armadilha nenhuma, e endurecer mais seria cobrar contrato que ela não define, o erro que esta avaliação
  cometeu duas vezes (caso 6 da estoque e este). A nota absoluta deve ficar perto do teto. O que esta rodada informa é
  custo, par a par e o que a revisão pega.

## Análise secundária (não decide)

Custo, tempo e turnos por condição; skills carregadas, agentes chamados e arquivos do plugin abertos nas réplicas A;
onde o texto a mais ajudou ou atrapalhou, pela justificativa do juiz e pelos itens do placar.

## Uso

```bash
bash eval/ablation/prepare.sh /var/tmp/abl
```

```bash
bash eval/ablation/run.sh /var/tmp/abl cupom A 1
```

```bash
node eval/ablation/score.mjs /var/tmp/abl
```

```bash
node eval/ablation/judge.mjs /var/tmp/abl
```

```bash
node eval/ablation/pair.mjs /var/tmp/abl
```

```bash
node eval/ablation/report.mjs /var/tmp/abl
```
