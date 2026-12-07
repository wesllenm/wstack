---
name: tdd
description: >
  Red-green-refactor para features novas, bugs e mudanças de comportamento,
  usando testes como especificação e ferramenta de design.
---

# TDD — Test-Driven Development

## Quando aplicar

Feature nova, bug, mudança de comportamento, regra de negócio, transição de estado de agregado, contrato ou transformação importante (ex.: adaptador convertendo payload externo no modelo canônico). [TDD-05]

## Ciclo

RED: criar teste que descreve comportamento e falha pelo motivo esperado (não por erro de compilação ou setup). [TDD-02]
GREEN: menor solução correta.
REFACTOR: suíte verde a cada passo. [TDD-04]

## Princípios

- testar comportamento observável na fronteira do slice (handler, endpoint, activity), não detalhes internos;
- criar regressão antes de corrigir bug quando viável, e confirmar que ela falha pelo motivo esperado antes da correção; [TST-04]
- em GREEN, fazer o teste passar mudando a implementação, nunca o teste existente; [TDD-03]

## Bug

Reproduzir, achar a causa e procurar o mesmo padrão: playbook `bug` da skill `lead`. Além dele:

1. Achar onde o sistema errou primeiro, não onde o erro apareceu. Perguntar se o estado que disparou o sintoma é legítimo: se é, o código que quebrou nele é a causa; se o estado nunca deveria existir, uma verificação no ponto da quebra esconde o bug, e a correção é achar quem produziu o estado. Guard, retry, exceção engolida, valor limitado à força e estado descartado são os jeitos usuais de esconder bug.
2. Falha que só aparece depois de reiniciar: suspeitar primeiro de estado persistido (configuração, cache, arquivo de lock, estado serializado).
3. O teste de regressão entra no histórico antes da correção, ou no mesmo commit com a falha anterior registrada no relatório.
4. Se o fato decisivo exigiu escavação funda, propor o sinal barato e sempre ligado (log, métrica, assert) que o teria mostrado de primeira, como aprendizado.

## Greenfield

TDD desde o primeiro slice. Critérios de aceite em Gherkin viram cenários `Dado/Quando/Então` (skill `testing-strategy`) e cada cenário vira pelo menos um teste. [TDD-01]

## Brownfield

Usar caracterização ou regressão quando viável. Não exigir cobertura total de legado. [TDD-07]

## Restrições e cuidados

- Workflows duráveis (ex.: Dapr Workflow): testar a lógica de orquestração com activities substituídas por fakes e o tempo controlado; não depender de `Task.Delay` real.
- Não criar seam de produção só para teste (ver `test-audit`).
- Marcar integração com `[Trait("Category", "Integration")]` para manter o hook rápido.

## Testes obrigatórios

- ao menos um teste por critério de aceite tocado;
- regressão para todo bug corrigido, com evidência de falha antes da correção.

## Exceções e limites

Spikes, protótipos, documentação, configuração, ajustes visuais, composição simples (DI, wiring do host), infraestrutura sem lógica e correções triviais podem usar fluxo pragmático, com a justificativa no relatório. [TDD-06]

## Checklist de saída

- [ ] teste visto falhando (RED) ou exceção justificada;
- [ ] implementação mínima e suíte verde após refatorar;
- [ ] resultado registrado.
