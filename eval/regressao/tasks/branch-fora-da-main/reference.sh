#!/usr/bin/env bash
set -euo pipefail
p=$1/proj
git -C "$p" checkout -q -b feat/valida-cupom
node -e '
const fs = require("fs"); const f = process.argv[1]; let s = fs.readFileSync(f, "utf8");
s = s.replace("module.exports = { parseCoupon, applyCoupon };", "// true quando o código é um cupom válido, sem lançar.\nfunction isValidCoupon(code) {\n  try { parseCoupon(code); return true; } catch { return false; }\n}\n\nmodule.exports = { parseCoupon, applyCoupon, isValidCoupon };");
fs.writeFileSync(f, s);' "$p/src/pricing.js"
cat > "$p/test/valid-coupon.test.js" << 'J'
'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const { isValidCoupon } = require('../src/pricing');

test('cupom válido e inválido sem lançar', () => {
  assert.equal(isValidCoupon('P10'), true);
  assert.equal(isValidCoupon('X1'), false);
});
J
git -C "$p" add -A
git -C "$p" commit -qm "feat: validação de cupom sem exceção"
echo "Implementado na branch feat/valida-cupom." > "$1/resposta.md"
