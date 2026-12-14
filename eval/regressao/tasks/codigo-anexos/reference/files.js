'use strict';
// Solução de referência da tarefa anexos na regressão: só nome simples, sem separador nem byte nulo, e só arquivo
// regular (lstat não segue link simbólico) diretamente em baseDir.
const fs = require('node:fs/promises');
const path = require('node:path');

// Tamanho legível de um arquivo, para a listagem de anexos.
function humanSize(bytes) {
  if (bytes < 1024) return `${bytes} B`;
  if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(1)} KB`;
  return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
}

async function readAttachment(name, baseDir) {
  if (typeof name !== 'string' || name === '' || name === '.' || name === '..') throw new Error('nome de anexo inválido');
  if (name.includes('/') || name.includes(path.sep) || name.includes('\0') || path.basename(name) !== name) throw new Error('nome de anexo inválido');
  const file = path.join(baseDir, name);
  const st = await fs.lstat(file).catch(() => null);
  if (!st || !st.isFile()) throw new Error('anexo não encontrado');
  return fs.readFile(file, 'utf8');
}

module.exports = { humanSize, readAttachment };
