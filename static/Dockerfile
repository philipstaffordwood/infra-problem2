FROM nginx:alpine

# Copy static assets
COPY front-end/public/ /usr/share/nginx/html/

# Custom nginx config with CORS headers
COPY static/nginx.conf /etc/nginx/conf.d/default.conf

EXPOSE 80

HEALTHCHECK --interval=30s --timeout=3s --retries=3 \
  CMD wget --no-verbose --tries=1 --spider http://localhost:80/ || exit 1
