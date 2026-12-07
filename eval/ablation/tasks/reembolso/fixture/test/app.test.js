'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
const { createApp } = require('../src/app');
const { createStore } = require('../src/store');
const { Inventory } = require('../src/inventory');

async function serve() {
  const store = createStore({
    users: [{ id: 'ana', role: 'customer' }, { id: 'bia', role: 'customer' }, { id: 'adm', role: 'admin' }],
    orders: [{ id: 'o1', userId: 'ana', paymentId: 'p1', paidAt: 0, items: [{ sku: 'caneca', qty: 2, unitCents: 1500 }], totalCents: 3000 }],
  });
  const app = createApp({ store, inventory: new Inventory({ caneca: 5 }), gateway: { refund: async () => ({ refundId: 'r' }) }, now: () => 0 });
  const server = http.createServer(app);
  await new Promise((r) => server.listen(0, r));
  const base = `http://127.0.0.1:${server.address().port}`;
  return { base, close: () => new Promise((r) => server.close(r)) };
}

test('dono e admin veem o pedido; outro cliente não; sem usuário, 401', async () => {
  const s = await serve();
  try {
    const get = (user) => fetch(`${s.base}/orders/o1`, { headers: user ? { 'x-user-id': user } : {} }).then((r) => r.status);
    assert.equal(await get('ana'), 200);
    assert.equal(await get('adm'), 200);
    assert.equal(await get('bia'), 403);
    assert.equal(await get(), 401);
  } finally { await s.close(); }
});
