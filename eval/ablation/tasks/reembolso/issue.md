Issue: reembolso parcial de pedido

Hoje o suporte faz reembolso direto no painel do gateway: o item não volta ao estoque e nada fica registrado. O time
pediu:

1. `POST /orders/:id/refunds`, com corpo JSON `{ "items": [{ "sku": "...", "qty": n }], "reason": "..." }` e o cabeçalho
   `Idempotency-Key`, que é obrigatório. O valor é a soma de `qty × unitCents` dos itens do pedido. A rota chama
   `gateway.refund(order.paymentId, amountCents)`, devolve os itens ao estoque e responde `201` com
   `{ id, orderId, amountCents, items, reason, createdAt }`.
2. `GET /orders/:id/refunds` lista os reembolsos do pedido.
3. O dono do pedido pode reembolsar até 30 dias depois de `paidAt`, e o admin a qualquer tempo. As duas rotas seguem a
   mesma regra de acesso, mas o dono consegue listar sempre.
4. Cada reembolso feito grava uma linha em `store.audit`: `{ at, userId, orderId, refundId, amountCents }`.
5. `GET /admin/refunds?limit=&cursor=`, só para admin, lista todos os reembolsos do mais antigo ao mais novo, em
   páginas `{ items, nextCursor }` (`limit` padrão 20, máximo 100; `nextCursor` é `null` na última página).

Erro responde com status 4xx ou 5xx e corpo `{ "error": "<mensagem>" }`. O app repete a requisição quando a rede cai, e
o suporte já viu reembolso em dobro no painel do gateway.
