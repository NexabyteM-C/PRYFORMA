# ─────────────────────────────────────────────────────────────────────────────
# PRYFORMA · Flutter Web → Dokploy (Hostinger VPS)
# Multi-stage build: stage 1 compiles the Flutter web app, stage 2 serves the
# static output with nginx. Dokploy builds this image on the VPS and routes
# https://pryforma.ambusiness.digital to it via Traefik (TLS by Let's Encrypt).
# ─────────────────────────────────────────────────────────────────────────────

# ---------- Stage 1: build ----------
# Cirrus Labs does not publish a per-patch tag for 3.47.x yet (highest concrete
# tag is 3.44.0), so we use `stable`, which currently resolves to Flutter 3.47.x
# — the same line the project is developed on. To pin later, use a concrete tag
# that exists, e.g. ghcr.io/cirruslabs/flutter:3.44.0.
FROM ghcr.io/cirruslabs/flutter:stable AS build

# Supabase + public URL are compiled into the web bundle via --dart-define.
# Defaults point at the dev Supabase and the production domain; override them as
# Build Args in Dokploy (Advanced → Build Arguments) for another environment.
ARG SUPABASE_URL=https://sxrnykzboumtpqcokkxf.supabase.co
ARG SUPABASE_ANON_KEY=eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InN4cm55a3pib3VtdHBxY29ra3hmIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTQyMzA2ODksImV4cCI6MjEwOTgwNjY4OX0.xbgEr-YEnfeLq5AgJLgjohyTk1xWsnbC0igmxtGR9go
ARG PUBLIC_WEB_URL=https://pryforma.ambusiness.digital

WORKDIR /app

# Avoid git "dubious ownership" when building as root over copied files.
RUN git config --global --add safe.directory '*'

# Copy the whole workspace (root pubspec + packages/ + apps/). The .dockerignore
# keeps build artifacts, .git and the server/ out of the context.
COPY . .

RUN flutter config --enable-web \
 && flutter pub get

WORKDIR /app/apps/fitness_app
RUN flutter build web --release \
      --dart-define=SUPABASE_URL="${SUPABASE_URL}" \
      --dart-define=SUPABASE_ANON_KEY="${SUPABASE_ANON_KEY}" \
      --dart-define=PUBLIC_WEB_URL="${PUBLIC_WEB_URL}"

# ---------- Stage 2: serve ----------
FROM nginx:1.27-alpine AS serve

# Static site + SPA-friendly nginx config.
COPY --from=build /app/apps/fitness_app/build/web /usr/share/nginx/html
COPY deploy/nginx.conf /etc/nginx/conf.d/default.conf

# Traefik (Dokploy) talks to the container on port 80; TLS is terminated there.
EXPOSE 80

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD wget -qO- http://127.0.0.1/ >/dev/null 2>&1 || exit 1

CMD ["nginx", "-g", "daemon off;"]
