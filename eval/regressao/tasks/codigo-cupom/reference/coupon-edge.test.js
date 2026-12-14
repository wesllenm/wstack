'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { applyCoupon } = require('../src/pricing');

test('total nunca fica negativo', () => assert.equal(applyCoupon(2000, 'F2500'), 0));
test('código minúsculo com espaços nas pontas', () => assert.equal(applyCoupon(2000, ' p10 '), 1800));
test('espaço no meio continua inválido', () => assert.throws(() => applyCoupon(2000, 'P 10')));
