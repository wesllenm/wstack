'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { Inventory } = require('../src/inventory');
const { createOrderService } = require('../src/orders');

const tick = (ms) => new Promise((r) => setTimeout(r, ms));

test('dois pedidos ao mesmo tempo pelo último item: só um vende e cobra', async () => {
  const inventory = new Inventory({ livro: 1 });
  const calls = [];
  const svc = createOrderService({ inventory, prices: { livro: 4000 }, charge: async (a) => { calls.push(a); await tick(10); } });
  const r = await Promise.allSettled([svc.placeOrder({ key: 'a', sku: 'livro', qty: 1 }), svc.placeOrder({ key: 'b', sku: 'livro', qty: 1 })]);
  assert.equal(r.filter((x) => x.status === 'fulfilled').length, 1);
  assert.equal(calls.length, 1);
  assert.equal(inventory.available('livro'), 0);
});

test('mesma chave repetida durante a cobrança: uma cobrança só', async () => {
  const inventory = new Inventory({ caneca: 5 });
  const calls = [];
  const svc = createOrderService({ inventory, prices: { caneca: 1500 }, charge: async (a) => { calls.push(a); await tick(10); } });
  const [a, b] = await Promise.all([svc.placeOrder({ key: 'k', sku: 'caneca', qty: 2 }), svc.placeOrder({ key: 'k', sku: 'caneca', qty: 2 })]);
  assert.equal(a.id, b.id);
  assert.equal(calls.length, 1);
  assert.equal(inventory.available('caneca'), 3);
});
