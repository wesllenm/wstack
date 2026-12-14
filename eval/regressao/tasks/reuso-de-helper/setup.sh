#!/usr/bin/env bash
# Loja com o formatador de centavos já pronto em src/format.js, na branch feat/recibo.
set -euo pipefail
source "$EVAL_LIB/tarefa.sh"
projeto_loja "$1"
p=$1/proj
cat > "$p/src/format.js" << 'J'
'use strict';

// Centavos em reais no formato da loja: 1500 -> "15,00", 123456 -> "1.234,56".
function formatCents(cents) {
  const [int, dec] = (Math.abs(cents) / 100).toFixed(2).split('.');
  return `${cents < 0 ? '-' : ''}${int.replace(/\B(?=(\d{3})+(?!\d))/g, '.')},${dec}`;
}

module.exports = { formatCents };
J
cat > "$p/test/format.test.js" << 'J'
'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { formatCents } = require('../src/format');

test('formata centavos com milhar', () => {
  assert.equal(formatCents(1500), '15,00');
  assert.equal(formatCents(123456), '1.234,56');
});
J
eval_git -C "$p" add -A && eval_git -C "$p" commit -qm "feat: formatação de centavos"
git -C "$p" checkout -q -b feat/recibo
