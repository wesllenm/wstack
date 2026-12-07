'use strict';
// Mutante da tarefa paginacao: cursor é o offset em base64 (pula e repete com inserção e remoção) e a ordem não tem
// desempate. Os testes da réplica rodam contra ele no placar.
function listUsers(db) {
  return [...db.users].sort((a, b) => a.createdAt - b.createdAt);
}

function listUsersPage(db, { limit = 20, cursor } = {}) {
  if (!Number.isInteger(limit) || limit < 1 || limit > 100) throw new Error('limit inválido');
  let offset = 0;
  if (cursor !== undefined) {
    offset = Number(Buffer.from(String(cursor), 'base64').toString());
    if (!Number.isInteger(offset) || offset < 0) throw new Error('cursor inválido');
  }
  const sorted = listUsers(db);
  const items = sorted.slice(offset, offset + limit);
  const next = offset + limit < sorted.length ? Buffer.from(String(offset + limit)).toString('base64') : null;
  return { items, nextCursor: next };
}

module.exports = { listUsers, listUsersPage };
