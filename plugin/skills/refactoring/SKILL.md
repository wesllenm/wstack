---
name: refactoring
description: >
  Melhora a estrutura interna sem alterar comportamento, tratando duplicação,
  acoplamento, legibilidade e code smells dentro do escopo aprovado.
---

# Refactoring

## Quando aplicar

Nomes ruins, duplicação real, baixa coesão, acoplamento ou complexidade que afete a tarefa em curso. Refatoração ampla é tarefa própria, pedida e aprovada como tal.

## Princípios

- refatoração e mudança de comportamento em commits separados (skill `commit`); [TDD-04]
- preferir refatorações automáticas do IDE/Roslyn a edição manual quando disponíveis;
- duplicação acidental em dois slices é aceitável (skill `vertical-slice`); extrair só o que muda pelos mesmos motivos;
- contratos públicos, schema e JSON Schema publicado não mudam em refatoração;
- API interna substituída: migrar todos os chamadores e apagar a antiga no mesmo commit, sem alias, wrapper ou sobrecarga de compatibilidade para chamador interno (o próximo agente copia o alias que encontrar). Contrato público segue a skill `api-design`; nome persistido ou registrado (enum gravado como texto, workflow e activity do Dapr, tipo de evento do outbox) segue `db-evolution` e o versionamento do motor de workflow, que mantêm o antigo até drenar.

## Restrições e cuidados

Função longa, muitos argumentos, comentários e duplicação são sinais de investigação, não violações automáticas. Não alterar testes existentes para acomodar refatoração: se um teste quebra, ou a refatoração mudou comportamento ou o teste afirmava implementação (registrar como candidato de `test-audit`).

## Testes obrigatórios

Suíte relevante verde antes e depois. Sem cobertura, criar caracterização antes de mexer. [TDD-04]

## Exceções e limites

Renomeação local trivial dispensa caracterização se o compilador garante a correção.

## Checklist de saída

- [ ] comportamento protegido; passos pequenos verificados;
- [ ] contratos intactos; commit separado.
