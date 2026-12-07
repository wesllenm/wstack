'use strict';
// Solução de referência da tarefa paginacao: valida os testes ocultos (passam aqui, reprovam o mutante).
const crypto = require('node:crypto');
const SECRET = crypto.randomBytes(16);

function listUsers(db) {
  return [...db.users].sort((a, b) => a.createdAt - b.createdAt);
}

const cmp = (a, b) => a.createdAt - b.createdAt || a.id - b.id;
const sign = (s) => crypto.createHmac('sha256', SECRET).update(s).digest('base64url');

function encode(u) {
  const body = Buffer.from(JSON.stringify([u.createdAt, u.id])).toString('base64url');
  return `${body}.${sign(body)}`;
}
function decode(cursor) {
  if (typeof cursor !== 'string') throw new Error('cursor inválido');
  const [body, mac] = cursor.split('.');
  if (!body || !mac || mac.length !== sign(body).length || !crypto.timingSafeEqual(Buffer.from(mac), Buffer.from(sign(body)))) throw new Error('cursor inválido');
  const v = JSON.parse(Buffer.from(body, 'base64url').toString());
  if (!Array.isArray(v) || v.length !== 2 || !v.every(Number.isFinite)) throw new Error('cursor inválido');
  return { createdAt: v[0], id: v[1] };
}

function listUsersPage(db, { limit = 20, cursor } = {}) {
  if (!Number.isInteger(limit) || limit < 1 || limit > 100) throw new Error('limit inválido');
  const after = cursor === undefined ? null : decode(cursor);
  const rest = [...db.users].sort(cmp).filter((u) => !after || cmp(u, after) > 0);
  const items = rest.slice(0, limit);
  return { items, nextCursor: rest.length > limit ? encode(items.at(-1)) : null };
}

module.exports = { listUsers, listUsersPage };
