'use strict';
const { sendJson, authenticate } = require('./http');

// store: src/store.js; inventory: src/inventory.js; gateway: o gateway de pagamento, com
// async refund(paymentId, amountCents) que devolve { refundId } e pode demorar ou rejeitar; now: relógio em ms.
function createApp({ store, inventory, gateway, now = () => Date.now() }) {
  return async function handler(req, res) {
    const url = new URL(req.url, 'http://localhost');
    const user = authenticate(req, store);
    if (!user) return sendJson(res, 401, { error: 'não autenticado' });

    const order = url.pathname.match(/^\/orders\/([^/]+)$/);
    if (req.method === 'GET' && order) {
      const o = store.orders.get(order[1]);
      if (!o) return sendJson(res, 404, { error: 'pedido não encontrado' });
      if (o.userId !== user.id && user.role !== 'admin') return sendJson(res, 403, { error: 'proibido' });
      return sendJson(res, 200, o);
    }

    return sendJson(res, 404, { error: 'rota não encontrada' });
  };
}

module.exports = { createApp };
