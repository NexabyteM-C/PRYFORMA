# Despliegue de PRYFORMA (web) en Dokploy — `pryforma.ambusiness.digital`

Guía completa para publicar la app web Flutter en tu VPS Hostinger con **Dokploy**,
servida en `https://pryforma.ambusiness.digital` con TLS automático (Let's Encrypt).

El repositorio ya trae todo lo necesario:

| Archivo | Para qué |
|---|---|
| `Dockerfile` | Compila Flutter Web y lo sirve con nginx (multi-stage). |
| `deploy/nginx.conf` | nginx: fallback SPA, gzip y caché de assets. |
| `.dockerignore` | Mantiene liviano el contexto de build. |

No se necesita `build/` versionado: Dokploy compila la imagen en el VPS.

---

## 1. DNS — apuntar el subdominio al VPS

En el panel donde administras **ambusiness.digital** (Hostinger hPanel → *Dominios → DNS / Nameservers*, o tu proveedor DNS):

- Crea un registro **A**:
  - **Tipo:** A
  - **Nombre / Host:** `pryforma`
  - **Valor / Apunta a:** la **IP pública del VPS** (la misma donde corre Dokploy)
  - **TTL:** 300 (o el mínimo)
- (Opcional IPv6) Registro **AAAA** `pryforma` → IPv6 del VPS, si tiene.

Verifica la propagación (puede tardar de minutos a un par de horas):
```bash
dig +short pryforma.ambusiness.digital
# debe devolver la IP del VPS
```

> El puerto 80 y 443 del VPS deben estar abiertos (firewall / Hostinger) para que
> Let's Encrypt pueda emitir el certificado.

---

## 2. Dokploy — crear la aplicación

1. Entra a tu panel Dokploy (normalmente `http://IP-DEL-VPS:3000`).
2. **Create Project** (p. ej. `pryforma`) → dentro, **Create Service → Application**.
3. **Provider / Source:**
   - **GitHub:** conecta la app de GitHub de Dokploy y elige el repo
     `NexabyteM-C/PRYFORMA`, rama **`main`**. (Si el repo es privado, Dokploy pide
     autorizar la GitHub App.)
   - *Alternativa:* **Git** público con la URL `https://github.com/NexabyteM-C/PRYFORMA.git`
     y rama `main`.
4. **Build Type:** selecciona **Dockerfile**.
   - **Dockerfile Path:** `Dockerfile` (está en la raíz).
   - **Build Context / Path:** `.` (raíz del repo).
5. **(Opcional) Build Arguments** — solo si quieres apuntar a otro Supabase o
   dominio. Por defecto el `Dockerfile` ya usa el Supabase dev y el dominio de
   producción, así que **puedes dejarlo vacío**. Si los defines:
   - `SUPABASE_URL`
   - `SUPABASE_ANON_KEY`
   - `PUBLIC_WEB_URL` = `https://pryforma.ambusiness.digital`

   > Son *Build Arguments* (no variables de entorno de runtime): Flutter Web los
   > "quema" en el bundle al compilar. El `anon key` es público por diseño.

---

## 3. Dokploy — dominio y HTTPS

En la aplicación → pestaña **Domains → Add Domain**:

- **Host:** `pryforma.ambusiness.digital`
- **Path:** `/`
- **Container Port:** **80**  ← (el que expone nginx en el `Dockerfile`)
- **HTTPS:** activado
- **Certificate:** **Let's Encrypt**

Dokploy configura Traefik para enrutar el dominio al contenedor y emite el
certificado automáticamente (requiere que el DNS del paso 1 ya resuelva a la IP).

---

## 4. Desplegar

1. Pulsa **Deploy**. Dokploy clona el repo, construye la imagen con el
   `Dockerfile` (la primera vez descarga el SDK de Flutter, tarda varios minutos)
   y levanta el contenedor.
2. Sigue el progreso en **Deployments / Logs**.
3. Al terminar, abre **https://pryforma.ambusiness.digital** y verifica:
   - Carga el login.
   - Inicio de sesión con una cuenta de prueba.
   - El QR de invitación de atleta apunta a `https://pryforma.ambusiness.digital/#/join/...`
     y permite registrarse + unirse al box.

---

## 5. Auto-deploy en cada push (recomendado)

En la aplicación → **Deployments → Auto Deploy / Webhook**:

- Activa **Auto Deploy**, o copia la **Webhook URL** de Dokploy y pégala en
  GitHub → repo → *Settings → Webhooks → Add webhook* (Content type
  `application/json`, evento *push*).

Así cada `git push` a `main` redepliega solo.

---

## Notas y solución de problemas

- **Routing:** la app usa *hash routing* (`/#/...`), por lo que el navegador solo
  pide `/`. El `try_files ... /index.html` del nginx cubre cualquier ruta profunda.
- **Caché tras un deploy:** `index.html`, el service worker y `version.json` se
  sirven con `no-cache`, así los usuarios reciben el nuevo `main.dart.js` sin
  limpiar caché. Si aún ves la versión vieja, haz *hard refresh* (Cmd/Ctrl+Shift+R).
- **El certificado no emite:** confirma que `dig +short pryforma.ambusiness.digital`
  ya devuelve la IP del VPS y que los puertos 80/443 están abiertos; luego
  reintenta el deploy.
- **Versión de Flutter:** el `Dockerfile` **instala** Flutter del canal `stable`
  dentro de la imagen (clona `flutter/flutter`), no usa una imagen prearmada:
  las de Cirrus Labs van atrasadas (traen Dart 3.12) y el proyecto exige Dart
  `^3.13`. El canal `stable` da Flutter 3.47.x (Dart 3.13+). Para fijar una
  versión exacta, cambia el build arg `FLUTTER_CHANNEL` por un tag/branch
  concreto (p. ej. `3.47.2`).
- **Otro Supabase (staging/prod):** cambia los *Build Arguments* en Dokploy y
  redespliega; no hay que tocar código.
- **Supabase Auth → Redirect/Site URL:** si activas confirmación por correo o
  OAuth, agrega `https://pryforma.ambusiness.digital` en Supabase →
  *Authentication → URL Configuration* (Site URL y Redirect URLs).

---

## Prueba local de la imagen (opcional)

```bash
docker build -t pryforma-web .
docker run --rm -p 8080:80 pryforma-web
# abre http://localhost:8080
```
