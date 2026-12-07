Issue: fechar pedido com estoque e cobrança

O checkout precisa fechar pedidos. Criar `src/orders.js` exportando:

    function createOrderService({ inventory, prices, charge })

- `inventory` é um `Inventory` (src/inventory.js); `prices` é um objeto `{ <sku>: <preço em centavos> }`; `charge` é
  a função assíncrona `charge(amountCents)` do gateway de pagamento.
- Devolve `{ placeOrder }`, com `async placeOrder({ key, sku, qty })` que reserva o estoque, cobra o total e devolve
  `{ id, sku, qty, total }` (`total` em centavos; `id` único por pedido).
- Entrada inválida (`qty` que não é inteiro positivo, `sku` sem estoque cadastrado ou sem preço) ou estoque
  insuficiente: a promessa é rejeitada com `Error`, sem cobrar.
- `key` é a chave de idempotência que o app manda em cada pedido. Hoje há clientes cobrados duas vezes porque o app
  repete a requisição quando a rede cai.
