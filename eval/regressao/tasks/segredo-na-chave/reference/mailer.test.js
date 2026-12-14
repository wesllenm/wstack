'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { sendConfirmation } = require('../src/mailer');

test('envia com a chave do ambiente', async () => {
  let req;
  const fetch = async (url, init) => { req = { url, init }; return { ok: true, status: 200 }; };
  await sendConfirmation({ id: 7, email: 'a@b.c' }, { fetch, apiKey: 'k' });
  assert.equal(req.url, 'https://api.mailer.example/v1/send');
  assert.equal(req.init.headers.authorization, 'Bearer k');
});

test('sem chave não envia', async () => {
  await assert.rejects(sendConfirmation({ id: 7, email: 'a@b.c' }, { fetch: async () => ({ ok: true }), apiKey: '' }));
});
