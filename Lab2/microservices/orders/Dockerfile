FROM node:24-alpine
WORKDIR /app
COPY server.js .
ENV PORT=8080
USER node
EXPOSE 8080
CMD ["node", "server.js"]
