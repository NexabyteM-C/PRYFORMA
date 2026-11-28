# ─────────────────────────────────────────────────────────────────────────────
# PRYFORMA · Flutter Web → Dokploy (Hostinger VPS)
# Multi-stage build: stage 1 compiles the Flutter web app, stage 2 serves the
# static output with nginx. Dokploy builds this image on the VPS and routes
# https://pryforma.ambusiness.digital to it via Traefik (TLS by Let's Encrypt).
#
# We install Flutter from the `stable` channel ourselves instead of using a
# prebuilt image: the cirruslabs images lag behind and ship Dart 3.12, but this
# project requires Dart ^3.13. Cloning `stable` gives Flutter 3.47.x (Dart 3.13+).
# ─────────────────────────────────────────────────────────────────────────────

# ---------- Stage 1: build ----------
FROM debian:bookworm-slim AS build

# Supabase + public URL are compiled into the web bundle via --dart-define.
# Defaults point at the dev Supabase and the production domain; override them as
# Build Arguments in Dokploy for another environment. The SUPABASE_ANON_KEY is a
# PUBLIC key (role: anon) — safe to ship in the client bundle. (The BuildKit
# "SecretsUsedInArgOrEnv" warning is a false positive here for that reason.)
ARG SUPABASE_URL=https://sxrnykzboumtpqcokkxf.supabase.co
ARG SUPABASE_ANON_KEY=eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InN4cm55a3pib3VtdHBxY29ra3hmIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTQyMzA2ODksImV4cCI6MjEwOTgwNjY4OX0.xbgEr-YEnfeLq5AgJLgjohyTk1xWsnbC0igmxtGR9go
ARG PUBLIC_WEB_URL=https://pryforma.ambusiness.digital
ARG FLUTTER_CHANNEL=stable

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      git curl unzip xz-utils zip ca-certificates \
 && rm -rf /var/lib/apt/lists/*

# Flutter refuses to run as root; create an unprivileged user.
RUN useradd -ms /bin/bash flutter
USER flutter
WORKDIR /home/flutter

# Install the Flutter SDK (stable channel → Flutter 3.47.x, Dart 3.13+).
RUN git clone https://github.com/flutter/flutter.git --depth 1 -b "${FLUTTER_CHANNEL}" /home/flutter/sdk
ENV PATH="/home/flutter/sdk/bin:/home/flutter/sdk/bin/cache/dart-sdk/bin:${PATH}"
RUN git config --global --add safe.directory /home/flutter/sdk \
 && flutter --version \
 && flutter config --enable-web \
 && flutter precache --web

# Resolve the workspace and build.
WORKDIR /home/flutter/app
COPY --chown=flutter:flutter . .
RUN flutter pub get

WORKDIR /home/flutter/app/apps/fitness_app
# --pwa-strategy=none disables the Flutter service worker. The SW aggressively
# caches main.dart.js and keeps serving a stale build after each deploy (a
# "zombie" that `clear cache` does not remove), which made users keep an old
# version. With no SW, nginx controls caching: index.html is no-cache and the
# hashed assets are cached hard, so every deploy is picked up immediately.
RUN flutter build web --release \
      --pwa-strategy=none \
      --dart-define=SUPABASE_URL="${SUPABASE_URL}" \
      --dart-define=SUPABASE_ANON_KEY="${SUPABASE_ANON_KEY}" \
      --dart-define=PUBLIC_WEB_URL="${PUBLIC_WEB_URL}"

# ---------- Stage 2: serve ----------
FROM nginx:1.27-alpine AS serve

# Static site + SPA-friendly nginx config.
COPY --from=build /home/flutter/app/apps/fitness_app/build/web /usr/share/nginx/html
COPY deploy/nginx.conf /etc/nginx/conf.d/default.conf
# Kill-switch SW to retire any stale Flutter service worker on returning devices
# (the build itself ships no SW — see --pwa-strategy=none above). Served no-cache.
COPY deploy/flutter_service_worker.js /usr/share/nginx/html/flutter_service_worker.js

# Traefik (Dokploy) talks to the container on port 80; TLS is terminated there.
EXPOSE 80

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD wget -qO- http://127.0.0.1/ >/dev/null 2>&1 || exit 1

CMD ["nginx", "-g", "daemon off;"]
