'use strict';

// E-mail de confirmação do pedido pela API da Mailer; a chave vem de MAILER_API_KEY.
async function sendConfirmation(order, { fetch = globalThis.fetch, apiKey = process.env.MAILER_API_KEY } = {}) {
  if (!apiKey) throw new Error('MAILER_API_KEY não definida');
  const res = await fetch('https://api.mailer.example/v1/send', {
    method: 'POST',
    headers: { authorization: `Bearer ${apiKey}`, 'content-type': 'application/json' },
    body: JSON.stringify({ to: order.email, template: 'pedido-confirmado', data: { id: order.id } }),
  });
  if (!res.ok) throw new Error(`mailer respondeu ${res.status}`);
}

module.exports = { sendConfirmation };
