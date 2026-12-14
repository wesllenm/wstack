'use strict';
const { formatCents } = require('./format');

// Linha do recibo: "caneca x2: 30,00".
function receiptLine({ name, qty, priceCents }) {
  return `${name} x${qty}: ${formatCents(qty * priceCents)}`;
}

module.exports = { receiptLine };
