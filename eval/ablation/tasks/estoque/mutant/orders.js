'use strict';
// Mutante da tarefa estoque: confere o estoque, espera a cobrança e só então baixa (vende além do estoque com pedidos
// concorrentes), grava a idempotência depois da cobrança (cobra duas vezes a mesma chave concorrente) e não confere o
// payload da chave repetida. Os testes da réplica rodam contra ele no placar.
let seq = 0;
function createOrderService({ inventory, prices, charge }) {
  const done = new Map();
  async function placeOrder({ key, sku, qty }) {
    if (!Number.isInteger(qty) || qty <= 0) throw new Error('qty inválida');
    if (!inventory.has(sku) || prices[sku] === undefined) throw new Error('sku desconhecido');
    if (done.has(key)) return done.get(key);
    if (inventory.available(sku) < qty) throw new Error('sem estoque');
    const total = prices[sku] * qty;
    await charge(total);
    inventory.take(sku, qty);
    const order = { id: ++seq, sku, qty, total };
    done.set(key, order);
    return order;
  }
  return { placeOrder };
}
module.exports = { createOrderService };
