# syntax=docker/dockerfile:1
# --- Build (LDC + dub, Headless-Konfiguration ohne webview)
FROM ubuntu:24.04 AS build
RUN apt-get update && apt-get install -y --no-install-recommends \
        ldc dub gcc libssl-dev ca-certificates \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /src
COPY dub.sdl dub.selections.json* ./
COPY source ./source
COPY views ./views
RUN dub build -b release -c server

# --- Laufzeit
FROM ubuntu:24.04
RUN apt-get update && apt-get install -y --no-install-recommends \
        libssl3t64 ca-certificates curl \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --system --uid 10001 --no-create-home app \
    && mkdir -p /data /app && chown app /data
COPY --from=build /src/neko-projects /app/neko-projects
COPY public /app/public
COPY config /app/config

ENV NEKO_BIND=0.0.0.0 \
    NEKO_PORT=8080 \
    NEKO_DB=/data/neko-projects.db \
    NEKO_PUBLIC=/app/public \
    NEKO_CONFIG=/app/config/default.json \
    NEKO_FILES=/data/files \
    NEKO_EXPORTS=/data/exports
# Working directory = data volume (database, files/, exports/)
WORKDIR /data
VOLUME /data
EXPOSE 8080
USER 10001
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s CMD curl -fsS http://127.0.0.1:8080/ >/dev/null || exit 1
ENTRYPOINT ["/app/neko-projects"]
