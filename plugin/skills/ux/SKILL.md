---
name: ux
description: >
  Orienta jornadas, feedback, confirmação de ações destrutivas, mensagens
  de erro, estados vazios e de carregamento, prevenção e recuperação de
  erros nas telas afetadas do frontend.
---

# UX

## Quando aplicar

Tela nova ou alterada, fluxo de formulário (cadastro, upload), fila de trabalho ou de aprovações, ação destrutiva, mensagem de erro, estado vazio. Só nas jornadas dentro do escopo; não redesenhar o produto.

## Princípios

- Quem decide vê o resumo primeiro; detalhe sob demanda.
- Estado de processo longo sempre visível e atualizado (ex.: tempo real via SignalR), com indicação quando a conexão cair.

## Padrões

### Ações destrutivas e decisões

Excluir, cancelar pedido, rejeitar, remover vínculo, desativar ou qualquer ação com perda de dados ou efeito irreversível sempre pede confirmação explícita antes de executar: [UX-01]

- o diálogo nomeia o objeto afetado e a consequência ("Cancelar o pedido 1234? O pagamento será estornado.");
- o botão de confirmação usa o verbo da ação ("Cancelar pedido"), nunca "OK" ou "Sim";
- a ação padrão do diálogo (Enter, foco inicial) é cancelar;
- ação em massa informa a quantidade afetada.

Aprovação não é destrutiva, mas registra autoria: mostrar quem está aprovando e o que exatamente (versão do item aprovado).

### Feedback

- Carregando, sucesso e erro visíveis; envio desabilitado durante o processamento. [UX-02]
- Estados de carregamento, vazio e erro definidos para cada lista ou painel. [UX-03]

### Mensagens de erro

- Nunca mostrar mensagem técnica, código de exceção ou stack trace (mapear o `code` do Problem Details para texto). [UX-04]
- Preservar o que o usuário digitou quando o envio falhar. [UX-04]

## Greenfield

Definir os componentes de diálogo de confirmação, toast e estado vazio uma vez e reutilizá-los.

## Restrições e cuidados

O idioma da interface é definido por sistema e fica em `.claude/project.md`. [UX-05]

## Testes obrigatórios

Diálogo de confirmação coberto em teste de componente nas ações destrutivas novas. [UX-01]

## Exceções e limites

Telas internas de diagnóstico podem ter UX mínima.

## Checklist de saída

- [ ] confirmação destrutiva com objeto e consequência;
- [ ] feedback e estados definidos; erro acionável que preserva o formulário.
