FROM node:24-bookworm-slim AS base
ENV PNPM_HOME=/pnpm
ENV PATH=$PNPM_HOME:$PATH
RUN corepack enable
WORKDIR /app

FROM base AS deps
COPY etl/package.json etl/pnpm-lock.yaml etl/pnpm-workspace.yaml ./
RUN pnpm install --frozen-lockfile

FROM deps AS build
COPY etl/tsconfig.json ./
COPY etl/src ./src
RUN pnpm build

FROM base AS production
ENV NODE_ENV=production
COPY etl/package.json etl/pnpm-lock.yaml etl/pnpm-workspace.yaml ./
RUN pnpm install --prod --frozen-lockfile --no-optional
COPY --from=build /app/dist ./dist
COPY bd-bq ./sql
USER node
CMD ["node", "dist/index.js"]
