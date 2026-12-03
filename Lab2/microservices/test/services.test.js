'use strict';

const assert = require('node:assert/strict');
const { once } = require('node:events');
const { createServer } = require('node:http');
const { test } = require('node:test');
const { createProductsServer } = require('../products/server');
const { createOrdersServer } = require('../orders/server');

async function listen(t, server) {
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(() => new Promise((resolve, reject) => {
    server.close((error) => {
      if (error) reject(error);
      else resolve();
    });
  }));
  return `http://127.0.0.1:${server.address().port}`;
}

test('products returns a healthy status, product list and product detail', async (t) => {
  const productsUrl = await listen(t, createProductsServer());

  const health = await fetch(`${productsUrl}/healthz`);
  assert.equal(health.status, 200);
  assert.deepEqual(await health.json(), { status: 'ok' });

  const list = await fetch(`${productsUrl}/products`);
  assert.equal(list.status, 200);
  assert.deepEqual(await list.json(), [
    { id: 101, name: 'Keyboard' },
    { id: 102, name: 'Mouse' },
  ]);

  const product = await fetch(`${productsUrl}/products/101`);
  assert.equal(product.status, 200);
  assert.deepEqual(await product.json(), { id: 101, name: 'Keyboard' });
});

test('products rejects unknown products and unsupported methods', async (t) => {
  const productsUrl = await listen(t, createProductsServer());

  const missing = await fetch(`${productsUrl}/products/999`);
  assert.equal(missing.status, 404);
  await missing.json();

  const write = await fetch(`${productsUrl}/products`, { method: 'POST' });
  assert.equal(write.status, 405);
  assert.equal(write.headers.get('allow'), 'GET');
  await write.json();
});

test('orders looks up product details over HTTP', async (t) => {
  const productsUrl = await listen(t, createProductsServer());
  const ordersUrl = await listen(t, createOrdersServer(productsUrl));

  const response = await fetch(`${ordersUrl}/orders/1`);
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), {
    id: 1,
    productId: 101,
    quantity: 2,
    product: { id: 101, name: 'Keyboard' },
  });
});

test('orders handles an upstream failure and stays healthy', async (t) => {
  const productsUrl = await listen(t, createServer((request, response) => {
    response.writeHead(503).end();
  }));
  const ordersUrl = await listen(t, createOrdersServer(productsUrl));

  const response = await fetch(`${ordersUrl}/orders/1`);
  assert.equal(response.status, 502);
  assert.deepEqual(await response.json(), { error: 'Products service unavailable' });

  const health = await fetch(`${ordersUrl}/healthz`);
  assert.equal(health.status, 200);
  assert.deepEqual(await health.json(), { status: 'ok' });
});

test('orders rejects unknown orders and unsupported methods', async (t) => {
  const ordersUrl = await listen(t, createOrdersServer());

  const missing = await fetch(`${ordersUrl}/orders/999`);
  assert.equal(missing.status, 404);
  await missing.json();

  const write = await fetch(`${ordersUrl}/orders/1`, { method: 'POST' });
  assert.equal(write.status, 405);
  assert.equal(write.headers.get('allow'), 'GET');
  await write.json();
});
