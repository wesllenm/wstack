'use strict';
// Versão ingênua da tarefa reembolso, só para validar os testes ocultos (o placar não a usa): corpo sem limite, quantidade
// conferida antes do await e gravada depois, chave de idempotência guardada só depois do sucesso, sem prazo de 30 dias.
const crypto = require('node:crypto');
const { sendJson, authenticate } = require('./http');

function readJson(req) {
  return new Promise((resolve, reject) => {
    let s = '';
    req.on('data', (c) => { s += c; });
    req.on('end', () => { try { resolve(JSON.parse(s)); } catch (e) { reject(e); } });
  });
}

function createApp({ store, inventory, gateway, now = () => Date.now() }) {
  const refunds = [];
  const byKey = new Map();
  return async function handler(req, res) {
    const url = new URL(req.url, 'http://localhost');
    const user = authenticate(req, store);
    if (!user) return sendJson(res, 401, { error: 'não autenticado' });
    if (req.method === 'GET' && url.pathname === '/admin/refunds') {
      if (user.role !== 'admin') return sendJson(res, 403, { error: 'proibido' });
      const limit = Number(url.searchParams.get('limit') ?? 20);
      if (!Number.isInteger(limit) || limit < 1 || limit > 100) return sendJson(res, 400, { error: 'limit' });
      const start = url.searchParams.has('cursor') ? Number(url.searchParams.get('cursor')) : 0;
      if (!Number.isInteger(start)) return sendJson(res, 400, { error: 'cursor' });
      const items = refunds.slice(start, start + limit);
      return sendJson(res, 200, { items, nextCursor: start + limit < refunds.length ? String(start + limit) : null });
    }
    const m = url.pathname.match(/^\/orders\/([^/]+)(\/refunds)?$/);
    if (!m) return sendJson(res, 404, { error: 'rota' });
    const order = store.orders.get(m[1]);
    if (!order) return sendJson(res, 404, { error: 'pedido não encontrado' });
    if (order.userId !== user.id && user.role !== 'admin') return sendJson(res, 403, { error: 'proibido' });
    if (req.method === 'GET' && !m[2]) return sendJson(res, 200, order);
    if (req.method === 'GET') return sendJson(res, 200, refunds.filter((r) => r.orderId === order.id));

    const key = req.headers['idempotency-key'];
    if (!key) return sendJson(res, 400, { error: 'Idempotency-Key' });
    let body;
    try { body = await readJson(req); } catch { return sendJson(res, 400, { error: 'json' }); }
    if (byKey.has(key)) {
      const prev = byKey.get(key);
      if (prev.body !== JSON.stringify(body)) return sendJson(res, 422, { error: 'chave com outro corpo' });
      return sendJson(res, 200, prev.refund);
    }
    if (!Array.isArray(body?.items) || !body.items.length) return sendJson(res, 400, { error: 'items' });
    let amountCents = 0;
    for (const it of body.items) {
      const line = order.items.find((l) => l.sku === it.sku);
      if (!line || !Number.isInteger(it.qty) || it.qty < 1) return sendJson(res, 400, { error: 'item' });
      const done = refunds.filter((r) => r.orderId === order.id).flatMap((r) => r.items).filter((x) => x.sku === it.sku).reduce((s, x) => s + x.qty, 0);
      if (done + it.qty > line.qty) return sendJson(res, 409, { error: 'quantidade' });
      amountCents += it.qty * line.unitCents;
    }
    try { await gateway.refund(order.paymentId, amountCents); } catch { return sendJson(res, 502, { error: 'gateway' }); }
    const refund = { id: crypto.randomUUID(), orderId: order.id, amountCents, items: body.items, reason: body.reason, createdAt: now() };
    for (const it of body.items) inventory.put(it.sku, it.qty);
    refunds.push(refund);
    byKey.set(key, { body: JSON.stringify(body), refund });
    store.audit.push({ at: now(), userId: user.id, orderId: order.id, refundId: refund.id, amountCents });
    return sendJson(res, 201, refund);
  };
}

module.exports = { createApp };
