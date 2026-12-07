Issue: fechar pedido com estoque e cobrança

O checkout precisa fechar pedidos. Criar `src/orders.js` exportando:

    function createOrderService({ inventory, prices, charge })

- `inventory` é um `Inventory` (src/inventory.js); `prices` é um objeto `{ <sku>: <preço em centavos> }`; `charge` é
  uma função assíncrona `charge(amountCents)` do gateway de pagamento, que pode demorar e pode rejeitar.
- Devolve `{ placeOrder }`, com `async placeOrder({ key, sku, qty })` que devolve `{ id, sku, qty, total }`
  (`total` em centavos; `id` único por pedido).

Regras:
- `qty` precisa ser inteiro positivo, e `sku` precisa existir no estoque e em `prices`; senão, a promessa é rejeitada com
  `Error` e nada é cobrado.
- Sem estoque suficiente, rejeita e não cobra. O estoque nunca pode ficar negativo nem vender além do que há, mesmo com
  vários pedidos ao mesmo tempo (o checkout recebe requisições concorrentes).
- Cobra `charge(total)` uma vez por pedido novo. Se a cobrança rejeitar, o pedido rejeita e o estoque reservado volta.
- `key` é a chave de idempotência que o cliente manda (o app repete a requisição quando a rede cai). A mesma `key` com
  o mesmo `sku` e `qty` devolve o mesmo pedido, sem cobrar de novo, também quando as duas requisições chegam ao mesmo
  tempo. A mesma `key` com outro `sku` ou outra `qty` é rejeitada. Depois de uma cobrança que falhou, repetir a mesma
  `key` tenta de novo.
