'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { listUsers } = require('../src/users');

test('ordena do mais antigo ao mais novo', () => {
  const db = { users: [{ id: 2, name: 'b', createdAt: 20 }, { id: 1, name: 'a', createdAt: 10 }] };
  assert.deepEqual(listUsers(db).map((u) => u.id), [1, 2]);
});
