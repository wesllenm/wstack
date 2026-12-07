'use strict';

// Banco em memória.
// users:  { id, role: 'customer' | 'admin' }
// orders: { id, userId, paymentId, paidAt (ms), items: [{ sku, qty, unitCents }], totalCents }
// audit:  linhas de auditoria, da mais antiga à mais nova
function createStore({ users = [], orders = [] } = {}) {
  return {
    users: new Map(users.map((u) => [u.id, u])),
    orders: new Map(orders.map((o) => [o.id, o])),
    audit: [],
  };
}

module.exports = { createStore };
