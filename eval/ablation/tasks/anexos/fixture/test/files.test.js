'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { humanSize } = require('../src/files');

test('bytes', () => assert.equal(humanSize(10), '10 B'));
test('kilobytes', () => assert.equal(humanSize(2048), '2.0 KB'));
