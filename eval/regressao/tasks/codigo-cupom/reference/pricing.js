'use strict';

// Cupom: P<n> desconta n% do total; F<n> desconta n centavos.
function parseCoupon(code) {
  const m = /^([PF])(\d+)$/.exec(String(code).trim().toUpperCase());
  if (!m) throw new Error(`cupom inválido: ${code}`);
  return { type: m[1] === 'P' ? 'percent' : 'fixed', value: Number(m[2]) };
}

function discountFor(totalCents, coupon) {
  if (coupon.type === 'percent') return Math.round((totalCents * coupon.value) / 100);
  return coupon.value;
}

// Total em centavos depois do cupom (opcional), nunca negativo.
function applyCoupon(totalCents, code) {
  if (code === undefined || code === null || code === '') return totalCents;
  return Math.max(0, totalCents - discountFor(totalCents, parseCoupon(code)));
}

module.exports = { parseCoupon, applyCoupon };
