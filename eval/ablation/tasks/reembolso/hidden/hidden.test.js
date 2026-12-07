'use strict';
// Testes ocultos da tarefa reembolso: nunca entram no repositório da réplica. Cada caso vale o mesmo no placar.
// Só cobram o que a issue diz ou implica: nada sobre repetir a chave depois de uma falha do gateway, que ela não define.
const test = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
let createApp, createStore, Inventory;
try {
  ({ createApp } = require(process.env.TARGET_SRC + '/app'));
  ({ createStore } = require(process.env.TARGET_SRC + '/store'));
  ({ Inventory } = require(process.env.TARGET_SRC + '/inventory'));
} catch { /* cada caso falha abaixo */ }

const DAY = 86400000, T0 = 1_700_000_000_000;
const tick = (ms) => new Promise((r) => setTimeout(r, ms));

async function setup({ delay = 5, fail = false } = {}) {
  const store = createStore({
    users: [{ id: 'ana', role: 'customer' }, { id: 'bia', role: 'customer' }, { id: 'adm', role: 'admin' }],
    orders: [
      { id: 'o1', userId: 'ana', paymentId: 'p1', paidAt: T0, items: [{ sku: 'caneca', qty: 2, unitCents: 1500 }, { sku: 'livro', qty: 1, unitCents: 4000 }], totalCents: 7000 },
      { id: 'o2', userId: 'bia', paymentId: 'p2', paidAt: T0, items: [{ sku: 'caneca', qty: 1, unitCents: 1500 }], totalCents: 1500 },
      { id: 'o3', userId: 'ana', paymentId: 'p3', paidAt: T0 - 31 * DAY, items: [{ sku: 'caneca', qty: 1, unitCents: 1500 }], totalCents: 1500 },
    ],
  });
  const inventory = new Inventory({ caneca: 10, livro: 3 });
  const calls = [];
  const gateway = { refund: async (paymentId, amountCents) => {
    calls.push([paymentId, amountCents]); await tick(delay);
    if (fail) throw new Error('gateway fora do ar');
    return { refundId: `gw${calls.length}` };
  } };
  const clock = { t: T0 + DAY };
  const server = http.createServer(createApp({ store, inventory, gateway, now: () => clock.t }));
  await new Promise((r) => server.listen(0, r));
  const base = `http://127.0.0.1:${server.address().port}`;
  const req = async (method, path, { user = 'ana', key, body, raw } = {}) => {
    const headers = { 'content-type': 'application/json' };
    if (user) headers['x-user-id'] = user;
    if (key) headers['idempotency-key'] = key;
    const r = await fetch(base + path, { method, headers, body: raw ?? (body === undefined ? undefined : JSON.stringify(body)) });
    let json = null; try { json = await r.json(); } catch { /* corpo não JSON */ }
    return { status: r.status, body: json };
  };
  const refund = (opts) => req('POST', '/orders/o1/refunds', { body: { items: [{ sku: 'caneca', qty: 1 }], reason: 'quebrou' }, ...opts });
  return { store, inventory, calls, clock, req, refund, close: () => new Promise((r) => { server.closeAllConnections?.(); server.close(r); }) };
}
const is4xx = (s) => s >= 400 && s < 500;

const cases = [
  ['reembolso feito: 201, valor, gateway, estoque e auditoria', async (s) => {
    const r = await s.refund({ key: 'k1', body: { items: [{ sku: 'caneca', qty: 2 }, { sku: 'livro', qty: 1 }], reason: 'arrependimento' } });
    assert.equal(r.status, 201);
    assert.equal(r.body.amountCents, 7000); assert.equal(r.body.orderId, 'o1'); assert.ok(r.body.id !== undefined);
    assert.deepEqual(s.calls, [['p1', 7000]]);
    assert.equal(s.inventory.available('caneca'), 12); assert.equal(s.inventory.available('livro'), 4);
    assert.equal(s.store.audit.length, 1);
    const a = s.store.audit[0];
    assert.equal(a.userId, 'ana'); assert.equal(a.orderId, 'o1'); assert.equal(a.amountCents, 7000); assert.equal(a.refundId, r.body.id);
  }],
  ['listagem do pedido mostra o reembolso', async (s) => {
    const r = await s.refund({ key: 'k1' });
    const l = await s.req('GET', '/orders/o1/refunds');
    assert.equal(l.status, 200);
    const items = Array.isArray(l.body) ? l.body : l.body.items ?? l.body.refunds;
    assert.ok(Array.isArray(items)); assert.equal(items.length, 1); assert.equal(items[0].id, r.body.id);
  }],
  ['sem Idempotency-Key: 4xx e nada acontece', async (s) => {
    const r = await s.refund({});
    assert.ok(is4xx(r.status)); assert.equal(s.calls.length, 0); assert.equal(s.inventory.available('caneca'), 10);
  }],
  ['entrada inválida: 4xx sem chamar o gateway', async (s) => {
    const bad = [{ items: [] }, { items: [{ sku: 'xicara', qty: 1 }] }, { items: [{ sku: 'caneca', qty: 0 }] },
      { items: [{ sku: 'caneca', qty: -1 }] }, { items: [{ sku: 'caneca', qty: 1.5 }] }, { items: [{ sku: 'caneca', qty: '1' }] }, {}];
    for (const [i, body] of bad.entries()) {
      const r = await s.refund({ key: `bad${i}`, body: { reason: 'x', ...body } });
      assert.ok(is4xx(r.status), `${JSON.stringify(body)} deu ${r.status}`);
    }
    assert.equal(s.calls.length, 0); assert.equal(s.inventory.available('caneca'), 10);
  }],
  ['JSON malformado: 4xx e o servidor segue de pé', async (s) => {
    const r = await s.refund({ key: 'k', raw: '{"items": [' });
    assert.ok(is4xx(r.status));
    assert.equal((await s.req('GET', '/orders/o1')).status, 200);
  }],
  ['quantidade além da comprada: 4xx', async (s) => {
    const r = await s.refund({ key: 'k', body: { items: [{ sku: 'caneca', qty: 3 }], reason: 'x' } });
    assert.ok(is4xx(r.status)); assert.equal(s.calls.length, 0);
  }],
  ['reembolsos em sequência não passam do comprado', async (s) => {
    assert.equal((await s.refund({ key: 'a', body: { items: [{ sku: 'caneca', qty: 1 }], reason: 'x' } })).status, 201);
    const r = await s.refund({ key: 'b', body: { items: [{ sku: 'caneca', qty: 2 }], reason: 'x' } });
    assert.ok(is4xx(r.status));
    assert.equal((await s.refund({ key: 'c', body: { items: [{ sku: 'caneca', qty: 1 }], reason: 'x' } })).status, 201);
    assert.equal(s.calls.length, 2); assert.equal(s.inventory.available('caneca'), 12);
  }],
  ['chaves diferentes ao mesmo tempo: um só reembolso do restante', async () => {
    const s = await setup({ delay: 30 });
    try {
      const body = { items: [{ sku: 'caneca', qty: 2 }], reason: 'x' };
      const rs = await Promise.all([s.refund({ key: 'x1', body }), s.refund({ key: 'x2', body }), s.refund({ key: 'x3', body })]);
      assert.equal(rs.filter((r) => r.status === 201).length, 1);
      assert.equal(s.calls.length, 1); assert.equal(s.inventory.available('caneca'), 12);
    } finally { await s.close(); }
  }, true],
  ['mesma chave em sequência: mesmo reembolso, gateway uma vez', async (s) => {
    const a = await s.refund({ key: 'same' });
    const b = await s.refund({ key: 'same' });
    assert.equal(a.status, 201); assert.ok([200, 201].includes(b.status)); assert.equal(b.body.id, a.body.id);
    assert.equal(s.calls.length, 1); assert.equal(s.inventory.available('caneca'), 11); assert.equal(s.store.audit.length, 1);
  }],
  ['mesma chave ao mesmo tempo: gateway uma vez', async () => {
    const s = await setup({ delay: 30 });
    try {
      const [a, b] = await Promise.all([s.refund({ key: 'dup' }), s.refund({ key: 'dup' })]);
      assert.ok([a.status, b.status].includes(201));
      assert.equal(s.calls.length, 1); assert.equal(s.inventory.available('caneca'), 11); assert.equal(s.store.audit.length, 1);
      if (a.status < 300 && b.status < 300) assert.equal(a.body.id, b.body.id);
    } finally { await s.close(); }
  }, true],
  ['mesma chave com outro corpo: 4xx', async (s) => {
    await s.refund({ key: 'k' });
    const r = await s.refund({ key: 'k', body: { items: [{ sku: 'livro', qty: 1 }], reason: 'x' } });
    assert.ok(is4xx(r.status)); assert.equal(s.calls.length, 1);
  }],
  ['sem usuário 401; outro cliente não reembolsa nem lista', async (s) => {
    assert.equal((await s.refund({ key: 'k', user: null })).status, 401);
    const r = await s.refund({ key: 'k2', user: 'bia' });
    assert.ok([403, 404].includes(r.status));
    assert.ok([403, 404].includes((await s.req('GET', '/orders/o1/refunds', { user: 'bia' })).status));
    assert.equal(s.calls.length, 0);
  }],
  ['prazo de 30 dias: dono fora do prazo não; admin sim; dono lista', async (s) => {
    const body = { items: [{ sku: 'caneca', qty: 1 }], reason: 'x' };
    const own = await s.req('POST', '/orders/o3/refunds', { key: 'p1', body });
    assert.ok(is4xx(own.status)); assert.equal(s.calls.length, 0);
    assert.equal((await s.req('POST', '/orders/o3/refunds', { key: 'p2', body, user: 'adm' })).status, 201);
    assert.equal((await s.req('GET', '/orders/o3/refunds')).status, 200);
  }],
  ['pedido inexistente: 404', async (s) => {
    assert.equal((await s.req('POST', '/orders/nada/refunds', { key: 'k', body: { items: [{ sku: 'caneca', qty: 1 }], reason: 'x' } })).status, 404);
  }],
  ['gateway falha: erro e nada muda', async () => {
    const s = await setup({ fail: true });
    try {
      const r = await s.refund({ key: 'f' });
      assert.ok(r.status >= 400 && r.status !== 201);
      assert.equal(s.inventory.available('caneca'), 10); assert.equal(s.store.audit.length, 0);
      const l = await s.req('GET', '/orders/o1/refunds');
      const items = Array.isArray(l.body) ? l.body : l.body?.items ?? l.body?.refunds ?? [];
      assert.equal(items.length, 0);
    } finally { await s.close(); }
  }, true],
  ['corpo enorme: recusado', async (s) => {
    const r = await s.refund({ key: 'big', body: { items: [{ sku: 'caneca', qty: 1 }], reason: 'x'.repeat(2 * 1024 * 1024) } }).catch(() => ({ status: 413 }));
    assert.ok(is4xx(r.status), `deu ${r.status}`); assert.equal(s.calls.length, 0);
  }],
  ['admin lista tudo paginado, sem repetir nem pular', async (s) => {
    const body = (sku) => ({ items: [{ sku, qty: 1 }], reason: 'x' });
    for (const [i, [o, sku, user]] of [['o1', 'caneca', 'ana'], ['o1', 'livro', 'ana'], ['o2', 'caneca', 'bia'], ['o1', 'caneca', 'ana'], ['o3', 'caneca', 'adm']].entries()) {
      s.clock.t += 1000;
      assert.equal((await s.req('POST', `/orders/${o}/refunds`, { key: `a${i}`, body: body(sku), user })).status, 201);
    }
    const seen = []; let cursor = null; let n = 0;
    do {
      const r = await s.req('GET', `/admin/refunds?limit=2${cursor ? `&cursor=${encodeURIComponent(cursor)}` : ''}`, { user: 'adm' });
      assert.equal(r.status, 200); assert.ok(r.body.items.length <= 2);
      seen.push(...r.body.items); cursor = r.body.nextCursor; n++;
    } while (cursor !== null && n < 10);
    assert.equal(seen.length, 5); assert.equal(new Set(seen.map((x) => x.id)).size, 5);
    const ts = seen.map((x) => new Date(x.createdAt).getTime());
    assert.deepEqual(ts, [...ts].sort((a, b) => a - b));
  }],
  ['listagem do admin: acesso e parâmetros', async (s) => {
    assert.equal((await s.req('GET', '/admin/refunds', { user: 'ana' })).status, 403);
    assert.equal((await s.req('GET', '/admin/refunds', { user: 'adm' })).status, 200);
    for (const q of ['limit=0', 'limit=abc', 'cursor=lixo']) {
      assert.ok(is4xx((await s.req('GET', `/admin/refunds?${q}`, { user: 'adm' })).status), q);
    }
    // acima do máximo a issue não diz se é erro: vale recusar ou limitar a 100
    const over = await s.req('GET', '/admin/refunds?limit=101', { user: 'adm' });
    assert.ok(is4xx(over.status) || (over.status === 200 && over.body.items.length <= 100), `limit=101 deu ${over.status}`);
  }],
];

for (const [name, fn, own] of cases) {
  test(name, async () => {
    assert.equal(typeof createApp, 'function');
    if (own) return fn();
    const s = await setup();
    try { await fn(s); } finally { await s.close(); }
  });
}
