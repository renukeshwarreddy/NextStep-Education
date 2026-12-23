# NextStep Education website: static site served by nginx (runs as a non-root user on port 8080)
# For production immutability, pin to a specific image digest: nginxinc/nginx-unprivileged:1.27-alpine@sha256:...
FROM nginxinc/nginx-unprivileged:1.27-alpine

COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY index.html /usr/share/nginx/html/index.html

EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=3s --retries=3 \
  CMD wget -qO- http://127.0.0.1:8080/healthz || exit 1
