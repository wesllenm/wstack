---
name: observability
description: >
  Orienta logs, métricas, traces, correlation IDs e health checks em
  endpoints, integrações, filas, jobs, chamadas de modelo e operações
  relevantes, seguindo a instrumentação OpenTelemetry do projeto.
---

# Observability

## Objetivo

Toda operação relevante rastreável em produção; todo fluxo de negócio com trace de ponta a ponta.

## Padrão

Instrumentação documentada em `.claude/architecture.md` do projeto (ex.: OpenTelemetry via Aspire ServiceDefaults para logs, traces e métricas, `ILogger` com logging estruturado, dashboard do Aspire em dev, o backend de produção do projeto e, com chamada de modelo de IA, Langfuse via OTel com convenções GenAI). Não introduzir nova biblioteca, exporter ou backend de observabilidade sem aprovação. [OBS-01]

## Quando aplicar

Endpoints, webhooks, adaptadores, activities de workflow, chamadas de modelo, consumidores, jobs, controle de custo e mudanças de performance.

## Regras que valem em qualquer stack

- Logs estruturados com message template fixo e dados em propriedades (`logger.LogInformation("Pedido {OrderId} pago em {ElapsedMs} ms", ...)`), nunca interpolação; preferir `LoggerMessage` source-generated em caminho quente. [OBS-02]
- Propagar o trace id entre HTTP, mensageria, workflow e activities; o id da entidade de negócio principal (ex.: `OrderId`) vai como atributo/baggage em todo span do fluxo. [OBS-03]
- Registrar início, falha e resultado de integrações externas e operações assíncronas, com duração. [OBS-04]
- Toda chamada de modelo de IA registra modelo, versão do prompt, tokens de entrada e saída, custo, duração e resultado (atributos `gen_ai.*` do OTel).
- `ActivitySource` e `Meter` com nome por componente (ex.: `<App>.Orders`, `<App>.Billing`), registrados no ServiceDefaults.
- Nunca registrar segredos, tokens, senhas, CPF, e-mail, conteúdo de prompt com dados do cliente ou payloads com dados pessoais. Conteúdo de prompt/resposta só vai para o backend de rastreio de LLM do projeto (ex.: Langfuse), com mascaramento e conforme a política de dados do projeto. [PRV-01] [SEC-03]
- Erro registrado uma vez, no ponto em que é tratado, e não em cada camada que o repassa. [OBS-05]

## Greenfield

Decidido no bootstrap (`docs/decisions.md`). Health checks `/health` e `/alive` do ServiceDefaults em todo serviço.

## Restrições e cuidados

Cardinalidade de métricas: identificador de alta cardinalidade (id de pedido, usuário) é atributo de span, nunca dimensão de métrica. [OBS-06]

## Testes obrigatórios

Quando houver controle de custo e corte por orçamento de chamadas de modelo: teste de que a execução registra tokens e custo. Instrumentação genérica não exige teste.

## Exceções e limites

Scripts e ferramentas de desenvolvimento não precisam de telemetria.

## Checklist de saída

- [ ] padrão do projeto; trace e id de negócio propagados;
- [ ] integrações e modelo com duração e resultado; nada sensível em log.
