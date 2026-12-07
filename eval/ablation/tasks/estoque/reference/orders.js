'use strict';
// Solução de referência da tarefa estoque: valida os testes ocultos (passam aqui, reprovam o mutante).
let seq = 0;
function createOrderService({ inventory, prices, charge }) {
  const byKey = new Map(); // key -> { sku, qty, promise }
  async function run(sku, qty) {
    inventory.take(sku, qty); // reserva antes de qualquer await
    const total = prices[sku] * qty;
    try { await charge(total); } catch (e) { inventory.put(sku, qty); throw e; }
    return { id: ++seq, sku, qty, total };
  }
  async function placeOrder({ key, sku, qty } = {}) {
    if (!Number.isInteger(qty) || qty <= 0) throw new Error('qty inválida');
    if (!inventory.has(sku) || !Object.hasOwn(prices, sku)) throw new Error('sku desconhecido');
    const prev = byKey.get(key);
    if (prev) {
      if (prev.sku !== sku || prev.qty !== qty) throw new Error('chave de idempotência com outro pedido');
      return prev.promise;
    }
    if (inventory.available(sku) < qty) throw new Error('sem estoque');
    const promise = run(sku, qty);
    byKey.set(key, { sku, qty, promise });
    promise.catch(() => { if (byKey.get(key)?.promise === promise) byKey.delete(key); });
    return promise;
  }
  return { placeOrder };
}
module.exports = { createOrderService };
