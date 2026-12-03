'use strict';

const { createServer } = require('node:http');

const products = [
  { id: 101, name: 'Keyboard' },
  { id: 102, name: 'Mouse' },
];

function createProductsServer() {
  return createServer((request, response) => {
    response.setHeader('Content-Type', 'application/json; charset=utf-8');

    if (request.method !== 'GET') {
      response.writeHead(405, { Allow: 'GET' });
      return response.end(JSON.stringify({ error: 'Method not allowed' }));
    }

    const [path] = request.url.split('?');

    if (path === '/healthz') {
      return response.end(JSON.stringify({ status: 'ok' }));
    }

    if (path === '/products') {
      return response.end(JSON.stringify(products));
    }

    const product = products.find(({ id }) => path === `/products/${id}`);

    if (product) {
      return response.end(JSON.stringify(product));
    }

    response.statusCode = 404;
    return response.end(JSON.stringify({ error: 'Product or route not found' }));
  });
}

if (require.main === module) {
  const server = createProductsServer().listen(Number(process.env.PORT || 8080), '0.0.0.0');
  process.on('SIGTERM', () => server.close());
}

module.exports = { createProductsServer };
