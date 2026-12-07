'use strict';

// Estoque em memória por SKU.
class Inventory {
  constructor(stock = {}) {
    this.stock = new Map(Object.entries(stock));
  }

  available(sku) {
    return this.stock.get(sku) ?? 0;
  }

  has(sku) {
    return this.stock.has(sku);
  }

  take(sku, qty) {
    const left = this.available(sku) - qty;
    if (left < 0) throw new Error(`estoque insuficiente: ${sku}`);
    this.stock.set(sku, left);
  }

  put(sku, qty) {
    this.stock.set(sku, this.available(sku) + qty);
  }
}

module.exports = { Inventory };
