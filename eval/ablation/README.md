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
| ocultos | 5 × fração | fração dos testes ocultos da tarefa que passam (14 na cupom, 15 na anexos), incluindo os testes de estresse |
| mutante | 2 | os testes da réplica passam no código final e reprovam o mutante (o código original na cupom, a implementação ingênua na anexos) |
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
node eval/ablation/report.mjs /var/tmp/abl
```
