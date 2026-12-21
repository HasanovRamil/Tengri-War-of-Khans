# Build from the repository root:  docker compose -f server/docker-compose.yml up -d --build
FROM node:22-alpine
WORKDIR /app
COPY server/package.json server/package-lock.json server/
RUN cd server && npm ci --omit=dev
COPY shared shared
COPY src/game src/game
COPY server server
COPY website website
WORKDIR /app/server
ENV PORT=1313 DATA_DIR=/data
EXPOSE 1313
CMD ["npx", "tsx", "index.ts"]
