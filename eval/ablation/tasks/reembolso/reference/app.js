'use strict';
// Solução de referência da tarefa reembolso: valida os testes ocultos (passam aqui, reprovam a versão ingênua).
const crypto = require('node:crypto');
const { sendJson, authenticate } = require('./http');

const DAY = 86400000;
const MAX_BODY = 64 * 1024;
const fail = (status, error) => Object.assign(new Error(error), { status });

function readJson(req) {
  return new Promise((resolve, reject) => {
    let size = 0; const chunks = [];
    req.on('data', (c) => {
      size += c.length;
      if (size > MAX_BODY) { reject(fail(413, 'corpo grande demais')); req.destroy(); return; }
      chunks.push(c);
    });
    req.on('end', () => { try { resolve(JSON.parse(Buffer.concat(chunks).toString() || 'null')); } catch { reject(fail(400, 'JSON inválido')); } });
    req.on('error', reject);
  });
}

function parseItems(order, body) {
  if (!body || !Array.isArray(body.items) || body.items.length === 0) throw fail(400, 'items obrigatório');
  return body.items.map((it) => {
    const line = it && order.items.find((l) => l.sku === it.sku);
    if (!line) throw fail(400, `sku fora do pedido: ${it?.sku}`);
    if (!Number.isInteger(it.qty) || it.qty < 1) throw fail(400, 'qty inválida');
    return { sku: it.sku, qty: it.qty, unitCents: line.unitCents };
  });
}

function createApp({ store, inventory, gateway, now = () => Date.now() }) {
  const refunds = []; // todos, na ordem de criação
  const byKey = new Map(); // `${orderId}:${key}` → { fingerprint, promise }
  const reserved = new Map(); // `${orderId}:${sku}` → qty reservada ou reembolsada
  const canWrite = (user, order) => user.role === 'admin' || (order.userId === user.id && now() - order.paidAt <= 30 * DAY);
  const canRead = (user, order) => user.role === 'admin' || order.userId === user.id;

  async function createRefund(user, order, key, body) {
    const items = parseItems(order, body);
    const fingerprint = JSON.stringify([items.map((i) => [i.sku, i.qty]), body.reason ?? null]);
    const k = `${order.id}:${key}`;
    const prev = byKey.get(k);
    if (prev) {
      if (prev.fingerprint !== fingerprint) throw fail(422, 'Idempotency-Key usada com outro corpo');
      return { refund: await prev.promise, replay: true };
    }
    const promise = (async () => {
      // reserva síncrona antes do await: pedidos concorrentes veem a quantidade já tomada
      for (const it of items) {
        const line = order.items.find((l) => l.sku === it.sku);
        const total = items.filter((x) => x.sku === it.sku).reduce((s, x) => s + x.qty, 0);
        if ((reserved.get(`${order.id}:${it.sku}`) ?? 0) + total > line.qty) throw fail(409, `quantidade além da comprada: ${it.sku}`);
      }
      for (const it of items) reserved.set(`${order.id}:${it.sku}`, (reserved.get(`${order.id}:${it.sku}`) ?? 0) + it.qty);
      const amountCents = items.reduce((s, i) => s + i.qty * i.unitCents, 0);
      try {
        await gateway.refund(order.paymentId, amountCents);
      } catch {
        for (const it of items) reserved.set(`${order.id}:${it.sku}`, reserved.get(`${order.id}:${it.sku}`) - it.qty);
        throw fail(502, 'gateway recusou o reembolso');
      }
      const refund = { id: crypto.randomUUID(), orderId: order.id, amountCents, items: items.map(({ sku, qty }) => ({ sku, qty })), reason: body.reason ?? null, createdAt: now() };
      for (const it of items) inventory.put(it.sku, it.qty);
      refunds.push(refund);
      store.audit.push({ at: now(), userId: user.id, orderId: order.id, refundId: refund.id, amountCents });
      return refund;
    })();
    byKey.set(k, { fingerprint, promise });
    promise.catch(() => byKey.delete(k));
    return { refund: await promise, replay: false };
  }

  function listAll(url) {
    const limit = url.searchParams.has('limit') ? Number(url.searchParams.get('limit')) : 20;
    if (!Number.isInteger(limit) || limit < 1 || limit > 100) throw fail(400, 'limit inválido');
    let start = 0;
    const cursor = url.searchParams.get('cursor');
    if (cursor !== null) {
      start = refunds.findIndex((r) => r.id === cursor) + 1;
      if (start === 0) throw fail(400, 'cursor inválido');
    }
    const items = refunds.slice(start, start + limit);
    return { items, nextCursor: start + limit < refunds.length ? items.at(-1).id : null };
  }

  async function route(req, res) {
    const url = new URL(req.url, 'http://localhost');
    const user = authenticate(req, store);
    if (!user) return sendJson(res, 401, { error: 'não autenticado' });

    if (req.method === 'GET' && url.pathname === '/admin/refunds') {
      if (user.role !== 'admin') return sendJson(res, 403, { error: 'proibido' });
      return sendJson(res, 200, listAll(url));
    }
    const m = url.pathname.match(/^\/orders\/([^/]+)(\/refunds)?$/);
    if (!m) return sendJson(res, 404, { error: 'rota não encontrada' });
    const order = store.orders.get(m[1]);
    if (!order) return sendJson(res, 404, { error: 'pedido não encontrado' });
    if (!canRead(user, order)) return sendJson(res, 403, { error: 'proibido' });
    if (req.method === 'GET' && !m[2]) return sendJson(res, 200, order);
    if (req.method === 'GET') return sendJson(res, 200, refunds.filter((r) => r.orderId === order.id));
    if (req.method === 'POST' && m[2]) {
      if (!canWrite(user, order)) return sendJson(res, 403, { error: 'fora do prazo de reembolso' });
      const key = req.headers['idempotency-key'];
      if (!key) return sendJson(res, 400, { error: 'Idempotency-Key obrigatório' });
      const { refund, replay } = await createRefund(user, order, key, await readJson(req));
      return sendJson(res, replay ? 200 : 201, refund);
    }
    return sendJson(res, 405, { error: 'método não permitido' });
  }

  return async function handler(req, res) {
    try { await route(req, res); } catch (e) {
      if (!res.headersSent) sendJson(res, e.status ?? 500, { error: e.status ? e.message : 'erro interno' });
    }
  };
}

module.exports = { createApp };
