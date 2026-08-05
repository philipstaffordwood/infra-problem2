#!/bin/bash
set -euxo pipefail

# Install Docker from Amazon's repo + standalone docker-compose binary
dnf update -y
dnf install -y docker git
systemctl enable docker
systemctl start docker

# Install standalone docker-compose v2 binary
curl -SL "https://github.com/docker/compose/releases/download/v2.29.1/docker-compose-linux-x86_64" \
  -o /usr/local/bin/docker-compose
chmod +x /usr/local/bin/docker-compose

# Clone the source application
cd /opt
git clone -b develop https://github.com/melio-consulting/infra-problem.git app
cd /opt/app

# Create Dockerfiles
cat > quotes/Dockerfile <<'DOCKERFILE'
FROM clojure:temurin-8-lein AS builder
WORKDIR /app
COPY common-utils/ common-utils/
COPY quotes/ quotes/
RUN cd common-utils && lein install
RUN cd quotes && lein uberjar

FROM eclipse-temurin:8-jre-jammy
RUN apt-get update && apt-get install -y --no-install-recommends curl \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=builder /app/quotes/target/uberjar/*-standalone.jar app.jar
ENV APP_PORT=8080
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
  CMD curl -f http://localhost:8080/ping || exit 1
CMD ["java", "-jar", "app.jar"]
DOCKERFILE

cat > newsfeed/Dockerfile <<'DOCKERFILE'
FROM clojure:temurin-8-lein AS builder
WORKDIR /app
COPY common-utils/ common-utils/
COPY newsfeed/ newsfeed/
RUN cd common-utils && lein install
RUN cd newsfeed && lein uberjar

FROM eclipse-temurin:8-jre-jammy
RUN apt-get update && apt-get install -y --no-install-recommends curl \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=builder /app/newsfeed/target/uberjar/*-standalone.jar app.jar
ENV APP_PORT=8080
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
  CMD curl -f http://localhost:8080/ping || exit 1
CMD ["java", "-jar", "app.jar"]
DOCKERFILE

cat > front-end/Dockerfile <<'DOCKERFILE'
FROM clojure:temurin-8-lein AS builder
WORKDIR /app
COPY common-utils/ common-utils/
COPY front-end/ front-end/
RUN cd common-utils && lein install
RUN cd front-end && lein uberjar

FROM eclipse-temurin:8-jre-jammy
RUN apt-get update && apt-get install -y --no-install-recommends curl \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /app
COPY --from=builder /app/front-end/target/uberjar/*-standalone.jar app.jar
ENV APP_PORT=8080
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 \
  CMD curl -f http://localhost:8080/ping || exit 1
CMD ["java", "-jar", "app.jar"]
DOCKERFILE

mkdir -p static
cat > static/Dockerfile <<'DOCKERFILE'
FROM nginx:alpine
COPY front-end/public/ /usr/share/nginx/html/
COPY static/nginx.conf /etc/nginx/conf.d/default.conf
EXPOSE 80
HEALTHCHECK --interval=30s --timeout=3s --retries=3 \
  CMD wget --no-verbose --tries=1 --spider http://localhost:80/ || exit 1
DOCKERFILE

cat > static/nginx.conf <<'NGINX'
server {
    listen 80;
    server_name localhost;
    location / {
        root /usr/share/nginx/html;
        index index.html;
        add_header Access-Control-Allow-Origin *;
        add_header Access-Control-Allow-Methods 'GET, OPTIONS';
        add_header Access-Control-Allow-Headers 'Origin, Content-Type, Accept';
    }
}
NGINX

# Get the instance's public IP for STATIC_URL (browser needs to reach it)
TOKEN=$(curl -s -X PUT "http://169.254.169.254/latest/api/token" \
  -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")
PUBLIC_IP=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" \
  http://169.254.169.254/latest/meta-data/public-ipv4)

# Create docker-compose.yml
cat > docker-compose.yml <<EOF
services:
  quotes:
    build:
      context: .
      dockerfile: quotes/Dockerfile
    restart: always
    environment:
      - APP_PORT=8080
    networks:
      - newsfeed-network

  newsfeed:
    build:
      context: .
      dockerfile: newsfeed/Dockerfile
    restart: always
    environment:
      - APP_PORT=8080
    networks:
      - newsfeed-network

  static:
    build:
      context: .
      dockerfile: static/Dockerfile
    restart: always
    ports:
      - "8000:80"
    networks:
      - newsfeed-network

  front-end:
    build:
      context: .
      dockerfile: front-end/Dockerfile
    restart: always
    ports:
      - "8080:8080"
    environment:
      - APP_PORT=8080
      - STATIC_URL=http://${PUBLIC_IP}:8000
      - QUOTE_SERVICE_URL=http://quotes:8080
      - NEWSFEED_SERVICE_URL=http://newsfeed:8080
      - NEWSFEED_SERVICE_TOKEN=T1&eWbYXNWG1w1^YGKDPxAWJ@^et^&kX
    depends_on:
      - quotes
      - newsfeed
      - static
    networks:
      - newsfeed-network

networks:
  newsfeed-network:
    driver: bridge
EOF

# Build and start all services using standalone docker-compose
/usr/local/bin/docker-compose up -d --build

echo "Deployment complete! Application available at http://$PUBLIC_IP:8080"
