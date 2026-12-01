# ── Base stage ───────────────────────────────────────────────────────────────
FROM node:22-alpine AS base
WORKDIR /app

# ── Production dependencies stage ────────────────────────────────────────────
FROM base AS prod-deps
COPY package.json package-lock.json ./
RUN --mount=type=cache,target=/root/.npm \
    npm ci --omit=dev --ignore-scripts --no-audit --no-fund \
    && find node_modules -type f \( -name '*.d.ts' -o -name '*.d.cts' -o -name '*.d.mts' -o -name '*.map' -o -name '*.md' -o -name '*.ts' \) -delete \
    && find node_modules -type d \( -name 'test' -o -name 'tests' -o -name '__tests__' -o -name 'docs' -o -name 'example' -o -name 'examples' \) -prune -exec rm -rf {} +

# ── Build stage ──────────────────────────────────────────────────────────────
FROM base AS builder
COPY package.json package-lock.json ./
RUN --mount=type=cache,target=/root/.npm \
    npm ci --ignore-scripts --no-audit --no-fund
COPY tsconfig.json ./
COPY src ./src
RUN npm run build

# ── Production stage (minimal Alpine + Node.js runtime only) ─────────────────
FROM alpine:3.21 AS runner
WORKDIR /app

ENV NODE_ENV=production \
    PORT=9001

RUN apk add --no-cache nodejs \
    && addgroup -g 1000 -S node \
    && adduser -u 1000 -S node -G node

COPY --from=prod-deps /app/node_modules ./node_modules
COPY --from=builder /app/package.json ./
COPY --from=builder /app/build ./build

USER node

EXPOSE 9001

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD [ -z "$PORT" ] || wget -q --spider "http://127.0.0.1:${PORT}/health" || exit 1

CMD ["node", "build/index.js"]
