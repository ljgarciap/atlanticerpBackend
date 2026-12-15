# Instalar Atlantic en una máquina Linux de pruebas

Pensado para una VM de pruebas (Ubuntu 24.04 LTS, 4 vCPU, 8 GB de RAM, 50 GB de disco). Atlantic ocupa unos 3 GB
una vez instalado; el resto es margen para las imágenes y el sistema.

## Requisitos previos

- Docker Engine con el plugin `docker compose`, y `git`.
- Un usuario que pueda usar Docker (pertenecer al grupo `docker`; tras añadirlo hay que cerrar sesión y volver a entrar).
- Salida a internet (GitHub y los registros de imágenes de Docker).
- No hace falta instalar PHP, Node ni Composer: se usan dentro de contenedores.

## Instalación

```bash
mkdir -p ~/atlantic && cd ~/atlantic
git clone https://github.com/ljgarciap/atlanticerpBackend.git atlanticerp-backend
atlanticerp-backend/infra/vm/install.sh
```

La primera vez tarda unos 10–15 minutos (construye la imagen de PHP y compila el frontend). Al terminar imprime la
dirección y el usuario de prueba. Con `--con-humo` corre además las 24 pruebas de humo de Playwright (unos 3 minutos y
una imagen adicional de ~2 GB).

El instalador:
1. Clona el frontend al lado del backend.
2. Genera un `.env` con claves nuevas (`APP_KEY`, `JWT_SECRET`, contraseña de la base de datos).
3. Instala dependencias de PHP y compila el frontend, ambos en contenedores.
4. Levanta Postgres, Redis, PHP, Horizon y Nginx; migra; crea la empresa «Atlantic» y siembra los datos demo.
5. Comprueba que se puede ingresar y que el frontend se sirve.

Es repetible: con un `.env` existente no lo toca, y si la empresa ya existe solo aplica migraciones nuevas.

## Seguridad: solo en la propia máquina

Nginx y Postgres escuchan únicamente en `127.0.0.1`. **No cambies eso**: las cuentas demo (`superadmin@test.com`,
`gerencia@test.com`, …) tienen la contraseña igual al correo. Para usarlo desde otro equipo, entra a la VM por
escritorio remoto (RustDesk) y abre `http://127.0.0.1:8092` allí, o usa un túnel SSH. El correo se guarda en el log
(`MAIL_MAILER=log`) y los archivos subidos, en disco local.

## Operación

| Tarea | Comando |
|---|---|
| Actualizar a la última versión | `git -C ~/atlantic/atlanticerp-backend pull --ff-only && ~/atlantic/atlanticerp-backend/infra/vm/install.sh` |
| Apagar (conserva los datos) | `docker compose --env-file ~/atlantic/atlanticerp-backend/.env -f ~/atlantic/atlanticerp-backend/infra/docker-compose.yml down` |
| Empezar de cero (**borra los datos**) | lo mismo con `down -v`, y volver a correr el instalador |
| Ver los logs de la aplicación | `docker compose --env-file … -f … logs -f laravel` |

Para probar sin chocar con otra instalación en la misma máquina: `COMPOSE_PROJECT_NAME`, `ATLANTIC_PORT` y
`ATLANTIC_DB_PORT` (ver el encabezado del script).

## Si algo falla

- «Docker no responde»: el usuario no está en el grupo `docker`, o el servicio no está activo.
- «El puerto 8092 ya está en uso»: otra cosa lo usa; elige otro con `ATLANTIC_PORT`.
- La aplicación no responde tras 3 minutos: `docker compose … ps` y `logs` muestran qué contenedor no levantó.
- Error de permisos en `storage/`: el instalador los ajusta; si se clonó como otro usuario, repetirlo.

## Fuera de alcance

Producción, HTTPS, dominio, correo real, copias de seguridad y facturación electrónica con credenciales reales.
