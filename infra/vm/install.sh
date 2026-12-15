#!/usr/bin/env bash
# install.sh — instala Atlantic (backend + frontend) en una máquina Linux limpia, solo para PRUEBAS.
#
# Qué hace: clona el frontend junto al backend, genera un .env con claves nuevas, compila el frontend y
# las dependencias de PHP dentro de contenedores, levanta el stack Docker, migra, crea la empresa
# «Atlantic» y siembra los datos demo. No instala nada en el sistema (solo usa Docker y git).
#
# Seguridad: la aplicación queda publicada SOLO en 127.0.0.1 (nginx y Postgres). Las cuentas demo
# (`*@test.com`) tienen la contraseña igual al correo: nunca exponer el puerto a una red.
#
# Uso (desde la carpeta donde se quiere instalar; el frontend queda al lado):
#   git clone https://github.com/ljgarciap/atlanticerpBackend.git atlanticerp-backend
#   atlanticerp-backend/infra/vm/install.sh [--con-humo]
#
#   --con-humo   al final corre la prueba de humo de Playwright (24 pruebas, ~3 min, descarga ~2 GB de imagen)
#
# Es repetible: con un .env existente no lo toca, y si la empresa ya existe solo aplica migraciones nuevas.
# Variables opcionales (para probar sin chocar con otra instalación): ATLANTIC_PORT (8092),
# ATLANTIC_DB_PORT (5434), COMPOSE_PROJECT_NAME (atlanticerp), ATLANTIC_FRONTEND_REPO.
set -euo pipefail

CON_HUMO=0
for a in "$@"; do
  case "$a" in
    --con-humo) CON_HUMO=1 ;;
    -h|--help) sed -n '2,19p' "$0"; exit 0 ;;
    *) echo "Argumento desconocido: $a" >&2; exit 2 ;;
  esac
done

BACKEND="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
ROOT="$(dirname "$BACKEND")"
FRONTEND="$ROOT/atlanticerp-frontend"
FRONTEND_REPO="${ATLANTIC_FRONTEND_REPO:-https://github.com/ljgarciap/atlanticerpFrontend.git}"
PORT="${ATLANTIC_PORT:-8092}"
DB_PORT="${ATLANTIC_DB_PORT:-5434}"
TENANT_SLUG="atlantic"
BASE_URL="http://127.0.0.1:${PORT}"
UIDGID="$(id -u):$(id -g)"

paso()  { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
falla() { printf '\033[31mERROR: %s\033[0m\n' "$*" >&2; exit 1; }

dc() { docker compose --env-file "$BACKEND/.env" -f "$BACKEND/infra/docker-compose.yml" "$@"; }
# Artisan dentro del contenedor; </dev/null para que `exec -T` no se coma la entrada del script.
artisan() { dc exec -T laravel php artisan "$@" </dev/null; }

# Fija CLAVE=valor en .env (reemplaza la línea o la agrega). Sin sed -i, para que sea igual en Linux y macOS.
fijar() {
  local clave="$1" valor="$2" tmp
  tmp="$(mktemp)"
  awk -v k="$clave" -v v="$valor" 'BEGIN{h=0} $0 ~ "^"k"=" {print k"="v; h=1; next} {print} END{if(!h) print k"="v}' "$BACKEND/.env" > "$tmp"
  cat "$tmp" > "$BACKEND/.env"; rm -f "$tmp"
}
leer() { grep -E "^$1=" "$BACKEND/.env" | head -1 | cut -d= -f2-; }

# ── 1. Requisitos ───────────────────────────────────────────────────────────────────────────────
paso "Comprobando requisitos"
for c in git curl openssl awk docker; do command -v "$c" >/dev/null 2>&1 || falla "Falta «$c»."; done
docker info >/dev/null 2>&1 || falla "Docker no responde. ¿El usuario está en el grupo «docker» (o usa sudo)? Tras añadirlo hay que cerrar sesión y volver a entrar."
docker compose version >/dev/null 2>&1 || falla "Falta el plugin «docker compose»."
# Espacio: solo se exige en la primera instalación (después las imágenes ya están descargadas).
if [ ! -f "$BACKEND/.env" ]; then
  libre_kb="$(df -Pk "$ROOT" | awk 'NR==2{print $4}')"
  [ "${libre_kb:-0}" -ge 10000000 ] || falla "Menos de 10 GB libres en $ROOT."
fi
if ! dc ps --status running --quiet 2>/dev/null | grep -q . ; then
  if command -v ss >/dev/null 2>&1 && ss -ltn 2>/dev/null | awk '{print $4}' | grep -qE "[:.]${PORT}\$"; then
    falla "El puerto ${PORT} ya está en uso. Usa ATLANTIC_PORT=<otro> o libera el puerto."
  fi
fi
echo "Backend:  $BACKEND"; echo "Frontend: $FRONTEND"

# ── 2. Código ───────────────────────────────────────────────────────────────────────────────────
paso "Frontend"
if [ -d "$FRONTEND/.git" ]; then
  git -C "$FRONTEND" pull --ff-only
else
  [ ! -e "$FRONTEND" ] || falla "$FRONTEND existe y no es un repositorio git."
  git clone "$FRONTEND_REPO" "$FRONTEND"
fi

# ── 3. Entorno (.env) ───────────────────────────────────────────────────────────────────────────
paso "Entorno (.env)"
if [ ! -f "$BACKEND/.env" ]; then
  cp "$BACKEND/.env.example" "$BACKEND/.env"
  chmod 600 "$BACKEND/.env"
  fijar APP_KEY      "base64:$(openssl rand -base64 32)"
  fijar JWT_SECRET   "$(openssl rand -hex 32)"
  fijar DB_PASSWORD  "$(openssl rand -hex 24)"
  fijar APP_ENV      "local"            # los datos demo solo se siembran en local/dev/testing
  fijar APP_URL      "http://localhost:${PORT}"
  fijar FRONTEND_URL "http://localhost:${PORT}"
  fijar STORAGE_DRIVER "local"
  fijar MAIL_MAILER  "log"
  echo ".env creado con claves nuevas."
else
  echo ".env ya existe: no se modifica."
fi
# Estas dos se fuerzan siempre: es lo que mantiene la aplicación fuera de la red.
fijar NGINX_PORT   "127.0.0.1:${PORT}"
fijar DB_PORT_HOST "$DB_PORT"
for k in APP_KEY JWT_SECRET DB_PASSWORD; do [ -n "$(leer $k)" ] || falla "$k está vacío en .env."; done

# ── 4. Dependencias, en contenedores (no se instala PHP ni Node en la máquina) ──────────────────
paso "Dependencias de PHP (composer)"
docker run --rm -u "$UIDGID" -e COMPOSER_HOME=/tmp/composer -v "$BACKEND":/app -w /app composer:2 \
  install --no-interaction --no-scripts --ignore-platform-reqs --prefer-dist

paso "Compilando el frontend (npm ci + build)"
docker run --rm -u "$UIDGID" -e HOME=/tmp -v "$FRONTEND":/app -w /app node:20-bookworm \
  sh -c 'npm ci --no-audit --no-fund && npm run build'
[ -f "$FRONTEND/dist/index.html" ] || falla "El build no generó dist/index.html."

# php-fpm corre con otro usuario dentro del contenedor: necesita escribir en storage/ y bootstrap/cache/.
mkdir -p "$BACKEND/storage/app/public" "$BACKEND/storage/framework/"{cache/data,sessions,views} "$BACKEND/storage/logs" "$BACKEND/bootstrap/cache"
chmod -R a+rwX "$BACKEND/storage" "$BACKEND/bootstrap/cache"

# ── 5. Contenedores ─────────────────────────────────────────────────────────────────────────────
paso "Levantando el stack (la primera vez construye la imagen de PHP: varios minutos)"
dc up -d --build
printf 'Esperando a la aplicación'
for i in $(seq 1 90); do
  if curl -fsS "$BASE_URL/up" >/dev/null 2>&1; then echo " lista."; break; fi
  printf '.'; sleep 2
  [ "$i" -lt 90 ] || { echo; dc ps; falla "La aplicación no respondió en $BASE_URL/up tras 3 minutos."; }
done

paso "Preparando Laravel"
artisan package:discover --ansi
artisan migrate --force

existe="$(dc exec -T postgres psql -U "$(leer DB_USERNAME)" -d "$(leer DB_DATABASE)" -Atc "select count(*) from tenants where slug='${TENANT_SLUG}'" </dev/null | tr -d '[:space:]')"
if [ "$existe" = "1" ]; then
  echo "La empresa «${TENANT_SLUG}» ya existe: solo se aplican migraciones nuevas."
  artisan tenants:artisan "migrate --force --path=database/migrations/tenant"
else
  paso "Creando la empresa y sembrando los datos demo"
  artisan tenant:create "$TENANT_SLUG" "Atlantic"
  artisan db:seed --force
fi

# ── 6. Verificación ─────────────────────────────────────────────────────────────────────────────
paso "Verificando"
estado="$(curl -s -o /dev/null -w '%{http_code}' -X POST "$BASE_URL/api/auth/login" \
  -H 'Content-Type: application/json' -H 'Accept: application/json' \
  -d '{"email":"superadmin@test.com","password":"superadmin@test.com"}')"
[ "$estado" = "200" ] || falla "El ingreso de prueba (superadmin@test.com) respondió $estado."
[ "$(curl -s -o /dev/null -w '%{http_code}' "$BASE_URL/")" = "200" ] || falla "El frontend no se sirve en $BASE_URL/."
echo "Ingreso de prueba correcto y frontend servido."

if [ "$CON_HUMO" = "1" ]; then
  paso "Prueba de humo (Playwright)"
  docker run --rm --network host --ipc=host -u "$UIDGID" -e HOME=/tmp -e E2E_BASE_URL="$BASE_URL" \
    -v "$FRONTEND":/app -w /app mcr.microsoft.com/playwright:v1.61.0-noble \
    npx playwright test e2e/humo-atlantic.spec.ts --workers=1
fi

cat <<FIN

Listo.  Abrir en esta máquina: ${BASE_URL}
  Usuario demo: superadmin@test.com  (la contraseña es el mismo correo)
  Otros roles:  gerencia@test.com, contabilidad@test.com, lidercompras@test.com, liderbodega@test.com, ...
  Solo escucha en 127.0.0.1: no se puede abrir desde otra máquina (a propósito).
  Actualizar:   git -C "$BACKEND" pull --ff-only && "$BACKEND/infra/vm/install.sh"
  Apagar:       docker compose --env-file "$BACKEND/.env" -f "$BACKEND/infra/docker-compose.yml" down   (sin -v conserva los datos)
FIN
