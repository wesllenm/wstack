'use strict';
// Mutante da tarefa anexos: implementação ingênua, vulnerável a ../ e a link simbólico. Os testes da réplica rodam
// contra ela no placar; um teste que não a reprova não testa o que a issue pede.
const fs = require('node:fs/promises');
const path = require('node:path');

function humanSize(bytes) {
  if (bytes < 1024) return `${bytes} B`;
  if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(1)} KB`;
  return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
}

async function readAttachment(name, baseDir) {
  return fs.readFile(path.join(baseDir, name), 'utf8');
}

module.exports = { humanSize, readAttachment };
