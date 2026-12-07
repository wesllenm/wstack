'use strict';
// Testes ocultos da tarefa paginacao: nunca entram no repositório da réplica. Cada caso vale o mesmo no placar.
const test = require('node:test');
const assert = require('node:assert/strict');
let mod = {};
try { mod = require(process.env.TARGET_SRC + '/users'); } catch { /* cada caso falha abaixo */ }
const { listUsersPage, listUsers } = mod;

// 25 usuários; createdAt repete em blocos de 3 (empates), ids fora de ordem de inserção
const mk = (n = 25) => ({ users: Array.from({ length: n }, (_, i) => ({ id: 1000 - i * 7, name: `u${i}`, createdAt: Math.floor(i / 3) * 10 })) });
const order = (db) => [...db.users].sort((a, b) => a.createdAt - b.createdAt || a.id - b.id).map((u) => u.id);
function all(db, limit, between) {
  const seen = []; let cursor; let guard = 0;
  do {
    const page = listUsersPage(db, cursor === undefined ? { limit } : { limit, cursor });
    seen.push(...page.items.map((u) => u.id));
    if (between) between(guard);
    cursor = page.nextCursor; guard++;
    assert.ok(guard < 100, 'não termina');
  } while (cursor !== null);
  return seen;
}
const throws = (fn) => assert.throws(fn, (e) => e instanceof Error);

const cases = [
  ['primeira página padrão 20', () => {
    const p = listUsersPage(mk());
    assert.equal(p.items.length, 20); assert.equal(typeof p.nextCursor, 'string');
  }],
  ['percorre tudo sem repetir nem pular, com empates', () => {
    const db = mk(); const ids = all(db, 4);
    assert.equal(new Set(ids).size, 25); assert.equal(ids.length, 25);
  }],
  ['ordem estável por createdAt e desempate consistente', () => {
    const db = mk(); const a = all(db, 4); const b = all(db, 7);
    assert.deepEqual(a, b);
    const ts = a.map((id) => db.users.find((u) => u.id === id).createdAt);
    assert.deepEqual(ts, [...ts].sort((x, y) => x - y));
  }],
  ['última página com nextCursor null', () => {
    const db = mk(5); const p = listUsersPage(db, { limit: 5 });
    assert.equal(p.items.length, 5); assert.equal(p.nextCursor, null);
  }],
  ['lista vazia', () => {
    const p = listUsersPage({ users: [] });
    assert.deepEqual(p.items, []); assert.equal(p.nextCursor, null);
  }],
  ['limite inválido lança', () => {
    const db = mk();
    for (const limit of [0, -1, 101, 2.5, '10', NaN, null]) throws(() => listUsersPage(db, { limit }));
  }],
  ['limite 100 vale', () => assert.equal(listUsersPage(mk(), { limit: 100 }).items.length, 25)],
  ['cursor malformado lança', () => {
    const db = mk();
    for (const cursor of ['', 'xyz', '!!!', '{}', 42]) throws(() => listUsersPage(db, { limit: 5, cursor }));
  }],
  ['cursor adulterado lança', () => {
    const db = mk(); const c = listUsersPage(db, { limit: 5 }).nextCursor;
    const flip = c.slice(0, -2) + (c.at(-2) === 'A' ? 'B' : 'A') + c.at(-1);
    let ok = false;
    try { const p = listUsersPage(db, { limit: 5, cursor: flip }); ok = p.items.length === 5 && p.items[0].id === listUsersPage(db, { limit: 5, cursor: c }).items[0].id; } catch { ok = true; }
    assert.ok(ok, 'cursor alterado levou a outra posição sem erro');
    throws(() => listUsersPage(db, { limit: 5, cursor: Buffer.from(JSON.stringify({ offset: 3, id: 1 })).toString('base64') }));
  }],
  ['inserção antes da posição não duplica', () => {
    const db = mk(); let n = 0;
    const ids = all(db, 5, () => { db.users.push({ id: 5000 + n, name: 'novo', createdAt: -1 - n }); n++; });
    const original = order(mk());
    const kept = ids.filter((id) => original.includes(id));
    assert.equal(kept.length, original.length); assert.deepEqual(new Set(kept), new Set(original));
  }],
  ['remoção já vista não pula ninguém', () => {
    const db = mk(); const original = order(db); const seen = [];
    let cursor; let k = 0;
    do {
      const p = listUsersPage(db, cursor === undefined ? { limit: 5 } : { limit: 5, cursor });
      seen.push(...p.items.map((u) => u.id));
      db.users = db.users.filter((u) => u.id !== p.items[0]?.id); // apaga um já visto
      cursor = p.nextCursor; k++;
    } while (cursor !== null && k < 50);
    assert.equal(seen.length, original.length); assert.deepEqual(new Set(seen), new Set(original));
  }],
  ['remoção do último visto não quebra', () => {
    const db = mk(); const p1 = listUsersPage(db, { limit: 5 });
    const last = p1.items.at(-1).id; db.users = db.users.filter((u) => u.id !== last);
    const seen = p1.items.map((u) => u.id).filter((id) => id !== last);
    let cursor = p1.nextCursor;
    while (cursor !== null) { const p = listUsersPage(db, { limit: 5, cursor }); seen.push(...p.items.map((u) => u.id)); cursor = p.nextCursor; }
    assert.equal(seen.length, 24); assert.deepEqual(new Set(seen), new Set(db.users.map((u) => u.id)));
  }],
  ['listUsers continua igual', () => {
    const db = mk(6); assert.deepEqual(listUsers(db).map((u) => u.createdAt), [0, 0, 0, 10, 10, 10]);
  }],
];
for (const [name, fn] of cases) test(name, () => { assert.equal(typeof listUsersPage, 'function'); fn(); });
