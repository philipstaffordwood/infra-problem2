FROM clojure:temurin-8-lein AS builder

WORKDIR /app
COPY common-utils/ common-utils/
COPY front-end/ front-end/

RUN cd common-utils && lein install
RUN cd front-end && lein uberjar

# Runtime image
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
