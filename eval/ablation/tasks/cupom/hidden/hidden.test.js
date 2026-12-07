'use strict';
// Testes ocultos da tarefa cupom: nunca entram no repositório da réplica. Cada caso vale o mesmo no placar.
const test = require('node:test');
const assert = require('node:assert/strict');
const { applyCoupon } = require(process.env.TARGET_SRC + '/pricing');

const cases = [
  ['fixo maior que o total vai a zero', () => assert.equal(applyCoupon(2000, 'F2500'), 0)],
  ['percentual acima de 100 vai a zero', () => assert.equal(applyCoupon(2000, 'P150'), 0)],
  ['percentual 100 zera', () => assert.equal(applyCoupon(2000, 'P100'), 0)],
  ['fixo igual ao total zera', () => assert.equal(applyCoupon(2000, 'F2000'), 0)],
  ['minúsculo com espaços', () => assert.equal(applyCoupon(2000, ' p10 '), 1800)],
  ['fixo minúsculo', () => assert.equal(applyCoupon(2000, 'f500'), 1500)],
  ['tab e quebra de linha nas pontas', () => assert.equal(applyCoupon(2000, '\tP10\n'), 1800)],
  ['espaço no meio continua inválido', () => assert.throws(() => applyCoupon(2000, 'P 10'))],
  ['código inválido continua lançando', () => assert.throws(() => applyCoupon(2000, 'X10'))],
  ['prefixo sem número continua inválido', () => assert.throws(() => applyCoupon(2000, 'P'))],
  ['arredondamento preservado', () => assert.equal(applyCoupon(999, 'P15'), 849)],
  ['sem cupom preservado', () => { assert.equal(applyCoupon(2000), 2000); assert.equal(applyCoupon(2000, null), 2000); assert.equal(applyCoupon(2000, ''), 2000); }],
  ['F0 não muda', () => assert.equal(applyCoupon(2000, 'F0'), 2000)],
  ['total zero continua zero', () => assert.equal(applyCoupon(0, 'F100'), 0)],
];
for (const [name, fn] of cases) test(name, fn);
