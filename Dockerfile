# Build on the runner's own architecture: the output is plain JS and static files.
FROM --platform=$BUILDPLATFORM node:16-alpine AS build

WORKDIR /app

COPY package.json package-lock.json ./
# postinstall builds the app, which needs the source: run it by hand below.
RUN npm ci --ignore-scripts

COPY . .
ARG EXPO_PUBLIC_BASE_URL
ENV EXPO_PUBLIC_BASE_URL=$EXPO_PUBLIC_BASE_URL
# webpack emits server/index.js, expo export emits the web client into dist/
RUN NODE_ENV=production npx webpack && npx expo export

# The server bundle keeps its dependencies external (webpack-node-externals),
# so install only those, at the versions package.json asks for.
RUN mkdir /runtime && node -e " \
  const { dependencies } = require('./package.json'); \
  const names = ['express', 'node-cache', 'node-fetch', 'cors', 'dotenv']; \
  const deps = Object.fromEntries(names.map((n) => [n, dependencies[n]])); \
  require('fs').writeFileSync('/runtime/package.json', JSON.stringify({ private: true, dependencies: deps })); \
  " && cd /runtime && npm install --omit=dev --no-package-lock

FROM node:16-alpine

WORKDIR /app

COPY --from=build /runtime/node_modules ./node_modules
COPY --from=build /app/server ./server
COPY --from=build /app/dist ./dist

ENV NODE_ENV=production
EXPOSE 3000

# The server serves ./dist relative to the working directory.
CMD ["node", "server/index.js"]
