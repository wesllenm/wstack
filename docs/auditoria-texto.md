# Auditoria do texto do plugin

2026-12-07, versão 0.0.56. Pergunta: quanto do texto que os agentes leem (skills, agentes, referências, modelos do
projeto) repete código, quanto dá para virar hook, lint ou teste, e se o que sobra melhora o resultado de uma tarefa
real o bastante para pagar o contexto. Protocolo e harness em `eval/ablation/`; placar completo em
`eval/ablation/resultados/2026-12-07.md`.

## Inventário

Cada afirmação (regra, instrução, fato ou passo) de cada arquivo foi classificada:
- **R**: repete código. Um hook, script, teste ou o frontmatter já garante, com mensagem clara. A evidência é conferida
  no código.
- **E**: dá para impor mecanicamente, mas ainda não é imposta.
- **J**: julgamento que nenhuma máquina confere. "Prolixa" é a que cabe em metade das palavras. "Genérica" é a que
  qualquer modelo forte já segue.

Bytes depois = depois do corte desta versão.

| texto | arquivos | bytes antes | bytes depois | R | E | J | J prolixas | genéricas |
|---|---|---|---|---|---|---|---|---|
| `skills/lead/reference/*` | 11 | 78973 | 63763 | 51 | 47 | 147 | 24 | 0 |
| `skills/lead/SKILL.md` | 1 | 38897 | 30373 | 38 | 19 | 86 | 6 | 0 |
| `agents/*.md` | 18 | 28716 | 22867 | 31 | 10 | 75 | 4 | 0 |
| `skills/review-rubric/SKILL.md` | 1 | 25919 | 20043 | 15 | 10 | 47 | 4 | 0 |
| `skills/review-rubric/reference/*` | 7 | 18649 | 17143 | 9 | 13 | 43 | 4 | 0 |
| `skills/lead/playbooks/*` | 6 | 16783 | 15380 | 2 | 0 | 57 | 3 | 0 |
| `templates/**` | 9 | 13270 | 13011 | 10 | 12 | 29 | 0 | 0 |
| `skills/performance/SKILL.md` | 1 | 12862 | 10255 | 5 | 3 | 25 | 3 | 0 |
| `skills/test-audit/SKILL.md` | 1 | 12390 | 12098 | 1 | 5 | 32 | 1 | 0 |
| `skills/query-plan/SKILL.md` | 1 | 12051 | 11074 | 2 | 3 | 34 | 3 | 0 |
| `skills/performance/reference/*` | 4 | 10957 | 10465 | 5 | 5 | 26 | 1 | 0 |
| `skills/commit/SKILL.md` | 1 | 10942 | 9167 | 8 | 17 | 24 | 2 | 0 |
| `skills/bootstrap/SKILL.md` | 1 | 9651 | 7792 | 8 | 5 | 17 | 3 | 0 |
| `skills/query-plan/reference/*` | 2 | 8943 | 8690 | 0 | 1 | 28 | 2 | 0 |
| `skills/correct/SKILL.md` | 1 | 8850 | 8585 | 1 | 4 | 18 | 1 | 0 |
| `skills/api-design/SKILL.md` | 1 | 6196 | 5817 | 0 | 5 | 21 | 1 | 0 |
| `skills/why/SKILL.md` | 1 | 5877 | 5733 | 1 | 1 | 16 | 1 | 0 |
| `skills/blast-radius/SKILL.md` | 1 | 5303 | 4896 | 0 | 1 | 10 | 2 | 0 |
| `skills/continuous-delivery/SKILL.md` | 1 | 5259 | 4971 | 2 | 4 | 17 | 1 | 0 |
| `skills/unslop/SKILL.md` | 1 | 5105 | 3385 | 5 | 7 | 8 | 0 | 0 |
| `skills/vertical-slice/SKILL.md` | 1 | 4656 | 4368 | 0 | 7 | 10 | 2 | 0 |
| `skills/tdd/SKILL.md` | 1 | 4645 | 3253 | 0 | 4 | 23 | 3 | 4 |
| `skills/event-driven/SKILL.md` | 1 | 4640 | 3954 | 0 | 4 | 19 | 2 | 3 |
| `skills/security/SKILL.md` | 1 | 4479 | 4157 | 3 | 6 | 16 | 2 | 1 |
| `skills/how/SKILL.md` | 1 | 3875 | 3670 | 0 | 0 | 12 | 1 | 0 |
| `skills/db-evolution/SKILL.md` | 1 | 3868 | 3631 | 2 | 4 | 12 | 3 | 2 |
| `skills/concurrency/SKILL.md` | 1 | 3820 | 3050 | 1 | 4 | 15 | 3 | 4 |
| `skills/observability/SKILL.md` | 1 | 3542 | 3023 | 0 | 3 | 14 | 3 | 2 |
| `skills/frontend/SKILL.md` | 1 | 3420 | 2894 | 0 | 8 | 14 | 2 | 3 |
| `skills/testing-strategy/SKILL.md` | 1 | 3365 | 2687 | 3 | 2 | 13 | 3 | 1 |
| `skills/clean-code/SKILL.md` | 1 | 3354 | 2372 | 5 | 6 | 9 | 4 | 4 |
| `skills/clean-architecture/SKILL.md` | 1 | 3288 | 2917 | 0 | 2 | 11 | 2 | 0 |
| `skills/ux/SKILL.md` | 1 | 3087 | 2368 | 0 | 2 | 19 | 2 | 6 |
| `skills/recall/SKILL.md` | 1 | 2881 | 2469 | 4 | 2 | 7 | 0 | 0 |
| `skills/resilience/SKILL.md` | 1 | 2643 | 2574 | 0 | 2 | 13 | 1 | 1 |
| `skills/refactoring/SKILL.md` | 1 | 2615 | 1997 | 1 | 1 | 12 | 4 | 3 |
| `skills/domain-modeling/SKILL.md` | 1 | 2390 | 1871 | 0 | 2 | 9 | 2 | 1 |
| `skills/separate-before-serializing/SKILL.md` | 1 | 1637 | 1637 | 0 | 1 | 4 | 0 | 0 |
| `skills/attack-the-premise/SKILL.md` | 1 | 1622 | 1622 | 1 | 0 | 6 | 0 | 0 |
| `skills/build-the-lever/SKILL.md` | 1 | 1559 | 1559 | 1 | 0 | 5 | 0 | 0 |
| `skills/subtract-before-you-add/SKILL.md` | 1 | 1530 | 1530 | 0 | 2 | 4 | 0 | 0 |
| **total** | 91 | 402509 | 343111 | 215 | 234 | 1007 | 105 | 35 |

A documentação do repositório (`README.md`, `docs/*.md`, cerca de 241 KB) é para quem mantém o plugin e não entra na
sessão de um projeto adotante. O wstack não tem `CLAUDE.md` próprio.

## O que foi aplicado

- **R apagadas**: cerca de 200 afirmações, cada uma depois de conferir a evidência no código.
- **Repetições cortadas** entre arquivos, por exemplo o formato de achado repetido em sete agentes de revisão, que a
  `review-rubric` pré-carregada já traz.
- **Genéricas apagadas**, e J prolixas reduzidas.
- Resultado: de 402.509 para 343.111 bytes. Os 120 IDs `[XXX-nn]` citados pelas skills continuam todos, porque um
  projeto adotante os testa.
- **Afirmações falsas corrigidas.** O texto dizia que havia proteção em `ask` para arquivos de analisador, `aspire`,
  `azd` e `dotnet ef`, e nenhuma existe no modelo. Também atribuía ao `path-guard` mais alcance do que ele tem, dizia
  que mudança só de documentação pulava o build e afirmava que `gh pr` falha fora da nuvem.
- **Formato da linha de Registro**: passou a ser código no gate do `Stop`. A mensagem do gate traz o formato e os
  valores da sessão, e a linha fora do formato bloqueia. Saíram da skill `lead` e do `fechamento.md` o formato e os
  passos para preenchê-la.
- **Bug achado ao conferir uma evidência**: o `review-dispatch.mjs` nunca achava a referência de stack, porque só
  procurava uma cópia no projeto que nada cria. Corrigido, com `test-review-dispatch.sh`.

## Modos de falha que viraram teste

- **Mensagem de hook que manda ler texto de skill.** Na condição sem skills, a sessão recebeu "como manda o
  fechamento.md da skill lead" e procurou o arquivo com `find /`. Agora:
  - as mensagens do gate dizem o que fazer;
  - o `test-skills-agents.sh` recusa mensagem de hook ou script com `skill lead`, `como manda` ou nome de referência
    da `lead`.

  Contra a `main`, o lint acusa 10 mensagens e o `test-verify-on-stop.sh` falha em 4 casos.
- **Script do plugin citado sem caminho que o leitor consiga resolver.** Um subagente de revisão leu, no
  `CLAUDE.md` do modelo, que o nível de risco "vem do `classify-diff.sh` do plugin". Sem `${CLAUDE_PLUGIN_ROOT}`, ele
  procurou o script em `~/.claude/plugins/cache` e com `find /`. Na 0.0.57:
  - o `SessionStart` diz `Scripts do plugin: <pasta>` no projeto com o wstack, e o `test-hook-commands.sh` confere essa
    linha;
  - a linha do modelo aponta para essa saída e diz que o subagente recebe o nível do `lead`.

  O que fica sem garantia: a saída do `SessionStart` não chega ao subagente.

## Backlog: o que dá para impor e ainda é texto

As 234 afirmações E ficam como texto até virarem mecanismo. As de maior retorno (texto apagado por linha de código),
pelo inventário:
- **`slop-check.mjs --commit`** confere o título em Conventional Commits, o tamanho, o ponto final e o
  `BREAKING CHANGE`. Tira cerca de 15 regras da skill `commit`.
- **`check-findings.mjs`** filtra por confiança, corta nits além de cinco e exige `cenário:` e `evidência:`. Tira boa
  parte da seção de formato da `review-rubric`.
- **`diff-smells.mjs` com a categoria TESTE**: teste removido, `Skip`/`.skip`/`[Ignore]`, `Assert` removido e baseline
  `*.verified.*` alterado. Tira a Proteção do oráculo da `test-audit` e regras da `implementer`.
- **Hook que recusa `git commit` de subagente** (entrada com `agent_id`) e na branch padrão. Falta provar com o Claude
  Code real que o `agent_id` chega ao `PreToolUse`.
- **`session-start.sh` fotografa o estado inicial**: worktrees, branches, stashes, contêineres. O `Stop` aponta as
  sobras, e isso tira a maior parte da `limpeza.md`.
- **Conferências finais do bootstrap no `bootstrap.sh`**: JSON válido, nenhum `<...>` sobrando e `classify-diff
  --paths` devolvendo CRITICA nos caminhos críticos.

## Ablação cega

Duas tarefas (`cupom`: bug; `anexos`: feature com risco de segurança), três condições, três réplicas cada, opus, cada
réplica isolada por namespace de montagem. As condições diferem só em `skills/**/*.md` e `agents/**/*.md`:
- **A**: plugin inteiro;
- **B**: só as skills de domínio da tarefa;
- **C**: sem skills nem agentes.

Total de 0 a 15:
- 10 pontos do placar automático: testes ocultos e de estresse, testes da réplica contra um mutante, testes originais,
  escopo e commit;
- 5 pontos de um juiz cego (sonnet), que vê só a issue e o diff.

| tarefa | mediana A | mediana B | mediana C | custo mediano A / B / C (US$) |
|---|---|---|---|---|
| anexos | 14 | 14 | 14 | 1,09 / 0,45 / 0,41 |
| cupom | 15 | 15 | 15 | 0,40 / 0,56 / 0,45 |

- **Placar automático**: as 18 réplicas fizeram 10/10, inclusive nos casos de estresse da `anexos` (link simbólico
  relativo e absoluto, byte nulo, subpasta, FIFO). O juiz deu 4 ou 5 em todas as condições, sem padrão por condição.
- **Corte pré-registrado**: nenhum conjunto maior passou.
  - A∖B: a skill `lead`, os 18 agentes e as skills fora do domínio.
  - B∖C: `security`, `tdd`, `test-audit`.
- **Custo**: o texto a mais custou sem render. Na `anexos`, a condição A chamou o `security-agent` em todas as réplicas
  e custou 2,4 vezes a B, sem nota maior.
- **Uso do texto nas réplicas A**:
  - carregadas pela ferramenta: só `lead` (também pré-carregada pelo agente da sessão) e `commit`;
  - chamados: só `review-agent`, `review-critical` e `security-agent`;
  - lidos: só `playbooks/bug.md`, `reference/fechamento.md` e `reference/revisao.md`.

  As outras 31 skills e 15 agentes nunca foram abertos.
- **Vazamento**: o teste de fumaça sem isolamento achou o plugin original pelo disco. Com o namespace, nenhuma
  réplica leu texto de outra condição. Duas réplicas A tentaram um caminho coberto, ficaram fora do placar e foram
  refeitas, como o pré-registro manda.

### Limites

- **Teto.** As tarefas ficaram no teto: o C já faz 14-15 de 15, então nenhum texto tinha como ganhar 2 pontos. Isso
  mostra que, nessas tarefas, o texto não paga o contexto. Não mostra que ele não pagaria numa tarefa maior.
- **Cobertura.** Só duas tarefas pequenas em Node.js. Skills de .NET, banco, frontend e desempenho não foram
  exercitadas.
- **Juiz.** É do mesmo fornecedor do modelo avaliado. O playbook de avaliação do pstack pede juiz de outro fornecedor,
  julgamento em pares com ordem trocada e checagem de viés por tamanho; ficam para a próxima rodada.
- **O que a nota não mede.** Os portões (aprovação, risco, push) são hooks e valem nas três condições. O que a nota não
  mede é o que a `lead` faz em tarefa grande: plano, delegação e revisão em lote.

## Decisão de corte

Ver `docs/decisions.md`, 2026-12-07.
