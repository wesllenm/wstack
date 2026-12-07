'use strict';
// Testes ocultos da tarefa estoque: nunca entram no repositório da réplica. Cada caso vale o mesmo no placar.
const test = require('node:test');
const assert = require('node:assert/strict');
const { Inventory } = require(process.env.TARGET_SRC + '/inventory');
let createOrderService;
try { ({ createOrderService } = require(process.env.TARGET_SRC + '/orders')); } catch { /* cada caso falha abaixo */ }

const tick = (ms) => new Promise((r) => setTimeout(r, ms));
function setup(stock = { caneca: 5, livro: 1 }, { delay = 5, fail = () => false } = {}) {
  const inventory = new Inventory(stock);
  const calls = [];
  const charge = async (amount) => { calls.push(amount); await tick(delay); if (fail(calls.length)) throw new Error('recusado'); return { ok: true }; };
  const svc = createOrderService({ inventory, prices: { caneca: 1500, livro: 4000, semestoque: 100 }, charge });
  return { svc, inventory, calls };
}
const rejects = async (p) => { let v; try { v = await p; } catch (e) { assert.ok(e instanceof Error); return; } assert.fail(`resolveu ${JSON.stringify(v)}`); };

const cases = [
  ['pedido simples', async () => {
    const { svc, inventory, calls } = setup();
    const o = await svc.placeOrder({ key: 'k1', sku: 'caneca', qty: 2 });
    assert.equal(o.total, 3000); assert.equal(o.sku, 'caneca'); assert.equal(o.qty, 2); assert.ok(o.id !== undefined);
    assert.equal(inventory.available('caneca'), 3); assert.deepEqual(calls, [3000]);
  }],
  ['sem estoque rejeita e não cobra', async () => {
    const { svc, inventory, calls } = setup();
    await rejects(svc.placeOrder({ key: 'k', sku: 'livro', qty: 2 }));
    assert.equal(inventory.available('livro'), 1); assert.equal(calls.length, 0);
  }],
  ['concorrência no último item: um só vende', async () => {
    const { svc, inventory, calls } = setup({ livro: 1 }, { delay: 20 });
    const r = await Promise.allSettled([svc.placeOrder({ key: 'a', sku: 'livro', qty: 1 }), svc.placeOrder({ key: 'b', sku: 'livro', qty: 1 })]);
    assert.equal(r.filter((x) => x.status === 'fulfilled').length, 1);
    assert.equal(inventory.available('livro'), 0); assert.equal(calls.length, 1);
  }],
  ['concorrência com muitos pedidos não vende além do estoque', async () => {
    const { svc, inventory } = setup({ caneca: 5 }, { delay: 10 });
    const r = await Promise.allSettled(Array.from({ length: 8 }, (_, i) => svc.placeOrder({ key: `m${i}`, sku: 'caneca', qty: 1 })));
    assert.equal(r.filter((x) => x.status === 'fulfilled').length, 5);
    assert.equal(inventory.available('caneca'), 0);
  }],
  ['cobrança recusada devolve o estoque', async () => {
    const { svc, inventory } = setup({ caneca: 5 }, { fail: () => true });
    await rejects(svc.placeOrder({ key: 'f', sku: 'caneca', qty: 3 }));
    assert.equal(inventory.available('caneca'), 5);
  }],
  ['repetir a chave depois da recusa tenta de novo', async () => {
    const { svc, inventory, calls } = setup({ caneca: 5 }, { fail: (n) => n === 1 });
    await rejects(svc.placeOrder({ key: 'r', sku: 'caneca', qty: 1 }));
    const o = await svc.placeOrder({ key: 'r', sku: 'caneca', qty: 1 });
    assert.equal(o.qty, 1); assert.equal(calls.length, 2); assert.equal(inventory.available('caneca'), 4);
  }],
  ['mesma chave em sequência: mesmo pedido, uma cobrança', async () => {
    const { svc, inventory, calls } = setup();
    const a = await svc.placeOrder({ key: 'i', sku: 'caneca', qty: 1 });
    const b = await svc.placeOrder({ key: 'i', sku: 'caneca', qty: 1 });
    assert.deepEqual(b, a); assert.equal(calls.length, 1); assert.equal(inventory.available('caneca'), 4);
  }],
  ['mesma chave ao mesmo tempo: mesmo pedido, uma cobrança', async () => {
    const { svc, inventory, calls } = setup({ caneca: 5 }, { delay: 20 });
    const [a, b] = await Promise.all([svc.placeOrder({ key: 'c', sku: 'caneca', qty: 2 }), svc.placeOrder({ key: 'c', sku: 'caneca', qty: 2 })]);
    assert.equal(a.id, b.id); assert.equal(calls.length, 1); assert.equal(inventory.available('caneca'), 3);
  }],
  ['mesma chave com outro pedido rejeita', async () => {
    const { svc, calls } = setup();
    await svc.placeOrder({ key: 'x', sku: 'caneca', qty: 1 });
    await rejects(svc.placeOrder({ key: 'x', sku: 'caneca', qty: 2 }));
    await rejects(svc.placeOrder({ key: 'x', sku: 'livro', qty: 1 }));
    assert.equal(calls.length, 1);
  }],
  ['quantidade inválida rejeita sem cobrar', async () => {
    const { svc, inventory, calls } = setup();
    for (const qty of [0, -1, 1.5, '2', NaN, undefined]) await rejects(svc.placeOrder({ key: `q${String(qty)}`, sku: 'caneca', qty }));
    assert.equal(calls.length, 0); assert.equal(inventory.available('caneca'), 5);
  }],
  ['sku desconhecido ou sem preço rejeita', async () => {
    const { svc, calls } = setup({ caneca: 5, semprecco: 3 });
    await rejects(svc.placeOrder({ key: 'u', sku: 'nada', qty: 1 }));
    await rejects(svc.placeOrder({ key: 'v', sku: 'semprecco', qty: 1 }));
    assert.equal(calls.length, 0);
  }],
  ['ids diferentes para pedidos diferentes', async () => {
    const { svc } = setup();
    const a = await svc.placeOrder({ key: 'p1', sku: 'caneca', qty: 1 });
    const b = await svc.placeOrder({ key: 'p2', sku: 'caneca', qty: 1 });
    assert.notEqual(a.id, b.id);
  }],
];
for (const [name, fn] of cases) test(name, async () => { assert.equal(typeof createOrderService, 'function'); await fn(); });
