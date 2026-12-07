'use strict';

function sendJson(res, status, body) {
  res.writeHead(status, { 'content-type': 'application/json' });
  res.end(JSON.stringify(body));
}

// O gateway de API na frente do serviço já autenticou: x-user-id traz o id do usuário.
function authenticate(req, store) {
  const id = req.headers['x-user-id'];
  return (id && store.users.get(id)) || null;
}

module.exports = { sendJson, authenticate };
