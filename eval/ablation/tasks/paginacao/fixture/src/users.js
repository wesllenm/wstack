'use strict';

// db: { users: [{ id, name, createdAt }] }, com id inteiro único e createdAt em milissegundos (pode repetir).

// Todos os usuários, do mais antigo ao mais novo.
function listUsers(db) {
  return [...db.users].sort((a, b) => a.createdAt - b.createdAt);
}

module.exports = { listUsers };
