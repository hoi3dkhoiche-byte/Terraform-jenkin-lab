'use strict';

const { createServer } = require('node:http');

const order = { id: 1, productId: 101, quantity: 2 };

function createOrdersServer(productsUrl = process.env.PRODUCTS_URL ?? 'http://localhost:8080') {
  return createServer(async (request, response) => {
    response.setHeader('Content-Type', 'application/json; charset=utf-8');

    if (request.method !== 'GET') {
      response.writeHead(405, { Allow: 'GET' });
      return response.end(JSON.stringify({ error: 'Method not allowed' }));
    }

    const [path] = request.url.split('?');

    if (path === '/healthz') {
      return response.end(JSON.stringify({ status: 'ok' }));
    }

    if (path !== `/orders/${order.id}`) {
      response.statusCode = 404;
      return response.end(JSON.stringify({ error: 'Order or route not found' }));
    }

    try {
      const productUrl = new URL(`/products/${order.productId}`, productsUrl);
      const upstream = await fetch(productUrl, { signal: AbortSignal.timeout(2000) });

      if (upstream.ok) {
        const product = await upstream.json();
        return response.end(JSON.stringify({ ...order, product }));
      }

      await upstream.body?.cancel();
      console.error('Products service returned HTTP %d', upstream.status);
    } catch (error) {
      console.error('Failed to fetch product:', error.name, error.cause?.code ?? error.code ?? '');
    }

    response.statusCode = 502;
    return response.end(JSON.stringify({ error: 'Products service unavailable' }));
  });
}

if (require.main === module) {
  const server = createOrdersServer().listen(Number(process.env.PORT || 8081), '0.0.0.0');
  process.on('SIGTERM', () => server.close());
}

module.exports = { createOrdersServer };
