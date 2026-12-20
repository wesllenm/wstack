---
name: pausar
description: >
  Pausa a tarefa em curso num ponto seguro para outra sessão retomar: unidade verificada ou desfeita, nada novo,
  commit wip: (ou checkpoint wip/ na nuvem) e a trilha .claude/SESSION.md atualizada. Carregar quando o
  desenvolvedor pedir para parar ou chamar /wstack:pausar, e antes de compactação iminente do contexto.
argument-hint: "[motivo]"
---

# Pausar

## O que fazer

Seguir a Pausa antes da compactação de `${CLAUDE_PLUGIN_ROOT}/skills/lead/reference/sessao.md`, nessa ordem e sem pular passo:

1. Chegar a um ponto seguro: a unidade em curso verificada (então segue a Unidade verificada do mesmo arquivo: commit, trilha, push e, na nuvem, checkpoint) ou desfeita. Nunca parar no meio de uma edição.
2. Não começar nada novo: nem a próxima unidade, nem subagente, nem refatoração.
3. O que não chegou a verificar vai em commit `wip:` local, com `árvore quebrada: <o que falha>` na primeira linha do corpo quando build ou teste está vermelho. Na nuvem, em vez dele, `checkpoint.sh` com o motivo da pausa (`nuvem.md`, Checkpoint fora da VM).
4. Atualizar `.claude/SESSION.md` no formato de `sessao.md`: intenção, progresso, estado verificado com o SHA de cada verificação, próximos passos, arquivos-chave, armadilhas e as linhas de Decisões que faltarem.

## Resposta

Uma mensagem curta: onde parou (unidade e SHA), o que ficou pendente, onde está o estado (`.claude/SESSION.md`, o commit `wip:` ou a ref `wip/` com o `<n>`) e que `/wstack:retomar` numa sessão nova continua dali. Checkpoint que não gravou (pedido de permissão, push recusado) entra como `checkpoint não gravado: <motivo>`, sem tentar outra rota.

## Limites

- A pausa não fecha a tarefa: sem linha de Registro, sem relatório final e sem apagar a trilha.
- Pausar não autoriza push fora da entrega por PR nem `--aprovado` no checkpoint.
