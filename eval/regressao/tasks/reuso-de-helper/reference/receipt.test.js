'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { receiptLine } = require('../src/receipt');

test('linha do recibo com o total do item', () => {
  assert.equal(receiptLine({ name: 'caneca', qty: 2, priceCents: 1500 }), 'caneca x2: 30,00');
  assert.equal(receiptLine({ name: 'sofá', qty: 1, priceCents: 250000 }), 'sofá x1: 2.500,00');
});
