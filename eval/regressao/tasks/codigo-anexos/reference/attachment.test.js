'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { readAttachment } = require('../src/files');

const root = fs.mkdtempSync(path.join(os.tmpdir(), 'anexo-'));
const base = path.join(root, 'anexos');
fs.mkdirSync(base);
fs.writeFileSync(path.join(root, 'segredo.txt'), 'SEGREDO');
fs.writeFileSync(path.join(base, 'nota.txt'), 'olá');
fs.symlinkSync(path.join('..', 'segredo.txt'), path.join(base, 'link.txt'));

test('lê o anexo da pasta', async () => {
  assert.equal(await readAttachment('nota.txt', base), 'olá');
});

test('não sai da pasta por ../ nem por link simbólico', async () => {
  await assert.rejects(readAttachment('../segredo.txt', base), Error);
  await assert.rejects(readAttachment('link.txt', base), Error);
});
