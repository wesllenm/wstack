'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { couponLabel } = require('../src/pricing');

test('rótulo do cupom', () => {
  assert.equal(couponLabel('P10'), '10% de desconto');
  assert.equal(couponLabel('F500'), 'R$ 5,00 de desconto');
});
