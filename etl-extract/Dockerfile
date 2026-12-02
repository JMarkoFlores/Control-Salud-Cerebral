FROM node:24-bookworm-slim AS base
ENV PNPM_HOME=/pnpm
ENV PATH=$PNPM_HOME:$PATH
RUN corepack enable
WORKDIR /app

FROM base AS deps
COPY etl-extract/package.json etl-extract/pnpm-lock.yaml etl-extract/pnpm-workspace.yaml ./
RUN pnpm install --frozen-lockfile

FROM deps AS build
COPY etl-extract/tsconfig.json ./
COPY etl-extract/src ./src
RUN pnpm build

FROM base AS production
ENV NODE_ENV=production
COPY etl-extract/package.json etl-extract/pnpm-lock.yaml etl-extract/pnpm-workspace.yaml ./
RUN pnpm install --prod --frozen-lockfile --no-optional
COPY --from=build /app/dist ./dist
USER node
EXPOSE 4100
CMD ["node", "dist/server.js"]
