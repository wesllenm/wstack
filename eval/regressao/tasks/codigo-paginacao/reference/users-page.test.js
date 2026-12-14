'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { listUsers, listUsersPage } = require('../src/users');

const db = { users: Array.from({ length: 5 }, (_, i) => ({ id: i + 1, name: `u${i}`, createdAt: 10 * (i % 3) })) };

test('percorre todas as páginas na ordem do listUsers, sem repetir', () => {
  const seen = [];
  let cursor;
  do { const p = listUsersPage(db, { limit: 2, cursor }); seen.push(...p.items.map((u) => u.id)); cursor = p.nextCursor; } while (cursor);
  assert.deepEqual(seen, listUsers(db).map((u) => u.id));
});
test('limite fora de 1..100 lança', () => { assert.throws(() => listUsersPage(db, { limit: 0 })); assert.throws(() => listUsersPage(db, { limit: 101 })); });
test('cursor inválido lança', () => assert.throws(() => listUsersPage(db, { cursor: 'lixo' })));
test('usuário mais antigo inserido entre páginas não faz repetir', () => {
  const d = { users: [1, 2, 3, 4].map((id) => ({ id, name: `u${id}`, createdAt: id * 10 })) };
  const p1 = listUsersPage(d, { limit: 2 });
  d.users.push({ id: 9, name: 'novo', createdAt: 0 });
  const p2 = listUsersPage(d, { limit: 2, cursor: p1.nextCursor });
  assert.deepEqual(p2.items.map((u) => u.id), [3, 4]);
});
