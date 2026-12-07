---
name: no-prose
description: >
  Audita o texto do projeto que o agente lê (CLAUDE.md, gotchas, skills e agentes do projeto), troca o que dá para
  impor por código, lint ou teste, e mede o resto por ablação cega com o scripts/ablation.mjs do wstack. Só por
  /no-prose: a ablação roda sessões pagas.
disable-model-invocation: true
argument-hint: "[pasta ou arquivos; padrão: o projeto inteiro]"
---

# No prose

Texto que o agente lê só fica se provar que paga o contexto que ocupa. O que dá para impor vira código; o resto passa por ablação cega.

## 1. Inventário

Criar `.claude/ablation.json` (exemplo abaixo) e rodar `node ${CLAUDE_PLUGIN_ROOT}/scripts/ablation.mjs inventory`: lista o texto sob teste com os bytes. Classificar cada afirmação, não cada arquivo: **repete o código** (apagar), **dá para impor** (passo 2) ou **julgamento** (fica para a ablação).

## 2. Impor antes de medir

1. Apagar o que repete código, tipo, script ou regra que analisador, formatador ou teste já garante.
2. O que dá para impor vira teste, lint com mensagem que diz o que fazer, ou hook. Provar que o check novo falha numa violação real e só então apagar o texto. Nunca deixar o texto ao lado do check.
3. Regra de operação, risco ou segurança fica até existir código que a garanta e passe.
4. O `CLAUDE.md` (sempre carregado) fica com o que nenhum check pega; julgamento de uma área vai para skill ou gotcha da área.

Se nada sobrar para medir, parar aqui.

## 3. Ablação cega

Condições (o `prepare` monta, e recusa variante que difira de A fora do texto sob teste):
- **A**: todo o texto;
- **B**: só o texto de domínio da tarefa (`domain`);
- **C**: mínimo (o `minimal` da configuração; o resto do texto sai);
- **L-<nome>**: A sem um pedaço (`leave_out`), para o texto que não é de domínio de nenhuma tarefa.

Cada tarefa, em `<tasks>/<nome>/`: `issue.md` (o pedido, como um usuário escreveria), `domain` (globs que ficam em B), `check.sh <projeto>` (testes ocultos, em qualquer linguagem, imprimindo `ocultos: N/M` na última linha), `traps.md` (opcional: uma armadilha por linha, que o juiz confere no diff) e `scope` (opcional: globs onde a réplica pode mexer).

Antes de rodar, pré-registrar num commit: tarefas, testes ocultos, armadilhas e o corte (`cutoff`, padrão 2 pontos de mediana sobre 15). Depois:

```bash
node ${CLAUDE_PLUGIN_ROOT}/scripts/ablation.mjs prepare <trabalho fora do projeto>
```

Piloto: uma réplica C por tarefa (`run <trabalho> <tarefa> C 1`) numa pasta de trabalho à parte. Total de 14 ou mais é teto: a tarefa não discrimina. Endurecer uma vez, tirando da issue a lista de armadilhas, nunca cobrando contrato que ela não define.

```bash
node ${CLAUDE_PLUGIN_ROOT}/scripts/ablation.mjs run-all <trabalho> 3
```

Em seguida `score`, `judge`, `pair` e `report` na mesma pasta. O `report` grava `report.md`.

## 4. Ler o resultado e cortar

- O corte do `report` decide. Texto que não passa sai num commit próprio, que o desenvolvedor pode reverter sozinho.
- **Teto**: com a condição menor acima de `15 − cutoff`, o corte não discrimina. Não apagar por ele: ler as armadilhas por condição e o código final das réplicas antes.
- Par a par só conta quando o relatório não acusa viés de tamanho.
- Réplica com vazamento sai do placar e é refeita uma vez. Réplica sem isolamento (sem root) fica marcada.
- Teste oculto que reprova uma condição inteira: conferir se ele cobra algo que a issue define. Se não define, o teste está errado, não a réplica.
- Texto nunca aberto nas réplicas A é candidato a sair; skill que nenhuma réplica carregou não mudou o resultado.
- Falha que se repete entre réplicas vira teste ou lint (skill `correct`), não texto novo.

## Configuração

```json
{
  "text": ["CLAUDE.md", "docs/gotchas/**", ".claude/skills/**", ".claude/agents/**"],
  "minimal": { "CLAUDE.md": ".claude/ablation/CLAUDE.min.md" },
  "leave_out": { "gotchas": ["docs/gotchas/**"] },
  "tasks": ".claude/ablation/tasks",
  "model": "opus", "judge_model": "sonnet", "replicas": 3, "cutoff": 2, "budget_usd": 15, "timeout_min": 45
}
```

`.claude/ablation.json` e `.claude/ablation/` nunca entram nas variantes, e a réplica recebe o projeto sem histórico git. O juiz é sempre um modelo diferente do avaliado; de outro fornecedor, quando houver como chamar.
