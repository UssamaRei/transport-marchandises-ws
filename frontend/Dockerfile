FROM node:22-alpine AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --no-audit --no-fund
COPY . .
ENV VITE_KEYCLOAK_URL=http://localhost:8090
ENV VITE_KEYCLOAK_REALM=transport-ws
ENV VITE_KEYCLOAK_CLIENT_ID=transport-web
ENV VITE_API_BASE_URL=""
RUN npm run build

FROM nginx:stable-alpine
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY proxy_params_transport /etc/nginx/proxy_params_transport
COPY --from=build /app/dist /usr/share/nginx/html
HEALTHCHECK --interval=10s --timeout=3s --start-period=10s --retries=10 CMD wget -q -O /dev/null http://127.0.0.1/healthz || exit 1
EXPOSE 80
