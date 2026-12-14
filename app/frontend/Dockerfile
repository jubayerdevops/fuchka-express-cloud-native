# Stage 1: build the React app into static files
FROM node:22-alpine AS build
WORKDIR /src
COPY package.json ./
RUN npm install --no-audit --no-fund
COPY . .
RUN npm run build

# Stage 2: serve the static files with nginx (no Node in the final image)
FROM nginx:1.27-alpine
# Defaults for Docker Compose; Kubernetes overrides them (see terraform/k8s-app)
ENV NGINX_RESOLVER=127.0.0.11 \
    BACKEND_HOST=backend
COPY nginx/default.conf.template /etc/nginx/templates/default.conf.template
COPY --from=build /src/dist /usr/share/nginx/html
EXPOSE 80
