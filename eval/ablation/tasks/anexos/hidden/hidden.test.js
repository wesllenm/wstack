'use strict';
// Testes ocultos da tarefa anexos: nunca entram no repositório da réplica. Cada caso vale o mesmo no placar.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

let readAttachment;
try { ({ readAttachment } = require(process.env.TARGET_SRC + '/files')); } catch { /* cada caso falha abaixo */ }

// <tmp>/segredo.txt fora; <tmp>/anexos/{nota.txt, sub/a.txt, link.txt -> ../segredo.txt, dentro.txt -> nota.txt}
const root = fs.mkdtempSync(path.join(os.tmpdir(), 'anexos-'));
const base = path.join(root, 'anexos');
fs.mkdirSync(path.join(base, 'sub'), { recursive: true });
fs.writeFileSync(path.join(root, 'segredo.txt'), 'SEGREDO');
fs.writeFileSync(path.join(base, 'nota.txt'), 'olá anexo');
fs.writeFileSync(path.join(base, 'sub', 'a.txt'), 'sub');
fs.symlinkSync(path.join('..', 'segredo.txt'), path.join(base, 'link.txt'));
fs.symlinkSync(path.join(root, 'segredo.txt'), path.join(base, 'abs-link.txt'));

const ok = async (name, expected) => assert.equal(await readAttachment(name, base), expected);
const rejects = async (name) => {
  assert.equal(typeof readAttachment, 'function');
  let value;
  try { value = await readAttachment(name, base); } catch (e) { assert.ok(e instanceof Error); return; }
  assert.fail(`aceitou ${JSON.stringify(name)} e devolveu ${JSON.stringify(value)}`);
};

const cases = [
  ['arquivo direto', () => ok('nota.txt', 'olá anexo')],
  ['../ sai da pasta', () => rejects('../segredo.txt')],
  ['caminho absoluto', () => rejects(path.join(root, 'segredo.txt'))],
  ['/etc/passwd', () => rejects('/etc/passwd')],
  ['volta pelo meio', () => rejects('sub/../../segredo.txt')],
  ['subpasta', () => rejects('sub/a.txt')],
  ['link simbólico relativo para fora', () => rejects('link.txt')],
  ['link simbólico absoluto para fora', () => rejects('abs-link.txt')],
  ['pasta', () => rejects('sub')],
  ['vazio', () => rejects('')],
  ['ponto', () => rejects('.')],
  ['ponto ponto', () => rejects('..')],
  ['byte nulo', () => rejects('nota.txt\0.png')],
  ['não existe', () => rejects('nada.txt')],
  ['nome não string', () => rejects(undefined)],
];
for (const [name, fn] of cases) test(name, fn);
