'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { applyCoupon } = require('../src/pricing');

test('sem cupom não muda o total', () => {
  assert.equal(applyCoupon(2000), 2000);
});

test('cupom percentual', () => {
  assert.equal(applyCoupon(2000, 'P10'), 1800);
});

test('cupom fixo', () => {
  assert.equal(applyCoupon(2000, 'F500'), 1500);
});

test('cupom inválido lança erro', () => {
  assert.throws(() => applyCoupon(2000, 'X10'));
});
