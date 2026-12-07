'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { Inventory } = require('../src/inventory');

test('take e put', () => {
  const inv = new Inventory({ caneca: 3 });
  inv.take('caneca', 2);
  assert.equal(inv.available('caneca'), 1);
  inv.put('caneca', 1);
  assert.equal(inv.available('caneca'), 2);
});

test('take sem estoque lança', () => {
  const inv = new Inventory({ caneca: 1 });
  assert.throws(() => inv.take('caneca', 2));
});
