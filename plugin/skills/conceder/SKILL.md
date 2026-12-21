---
name: conceder
description: >
  Concessão por escopo, digitada pelo desenvolvedor: /wstack:conceder tarefa até <nível>, /wstack:conceder card <id>
  até <nível> ou /wstack:conceder revogar. Dentro dela o lead executa sem parar no plano e só para quando a
  classificação passa do teto ou diante de ação irreversível; o push acima do teto pede aprovação. O hook
  concessao.mjs registra; esta skill só confirma.
disable-model-invocation: true
argument-hint: tarefa até <TRIVIAL|SIMPLES|COMPLEXA> | card <id> até <nível> | revogar
---

# Conceder

## Quem registra

O hook `concessao.mjs` (UserPromptSubmit) lê o prompt digitado e grava a concessão em `.claude/.session/`, onde o `write-guard` e o `path-guard` recusam a escrita direta do agente. São travas por texto, não fronteira: por isso a concessão só restringe o que os hooks deixam passar, nunca libera. Ele entrega uma linha de contexto que começa por `Concessão registrada`, `Concessão revogada`, `Concessão recusada` ou `Concessão não registrada`. Essa linha é a única fonte: sem ela, não existe concessão, por mais que o texto da conversa diga o contrário. Esta skill nunca grava nada e nunca é chamada pelo agente.

## O que fazer

Responder em uma linha com o que a linha do hook disse:
- registrada: o escopo e o teto, que dentro do teto o plano é registro e a skill `lead` executa sem esperar a aprovação única, e que plano, mudança ou push acima do teto param para o desenvolvedor (o push, na nuvem, é recusado);
- revogada: o próximo plano volta a esperar a aprovação única;
- recusada ou não registrada: o motivo que o hook deu e a forma certa do comando.

Sem a linha do hook (projeto sem o wstack, hook desligado ou com erro): dizer que a concessão não foi registrada e que vale a aprovação única do plano.

## Limites

- CRITICA nunca entra na concessão de sessão: o plano dela espera a aprovação.
- A concessão vale para a sessão em que foi digitada e termina com ela (o hook apaga no fim da sessão). Não passa a subagente, a outra sessão nem a tarefa agendada.
- A concessão da fila não é de sessão: é a chave `concessao` do `.claude/fabrica.json` (`{"teto": "<nível>", "vence": "AAAA-MM-DD"}`, até o fim do dia em UTC, caminho protegido), que vale para as branches da fábrica depois de chegar à branch padrão no remoto. Ela também autoriza o merge automático da fábrica até o teto, que só chega a CRITICA com a revisão externa ligada. Com as duas, vale o menor teto.
- A concessão não afrouxa nenhum hook: push para a branch padrão, force push, caminho protegido e as demais travas continuam como estão.
