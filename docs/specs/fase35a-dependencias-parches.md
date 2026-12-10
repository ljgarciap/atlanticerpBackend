# Spec: Fase 35a — Parches de dependencias (Laravel, Symfony, i18next)

**Fecha**: 2026-12-10
**Pedida por**: Luis
**Estado**: Implementada (2026-12-10), pendiente de mezclar
**Proyecto**: Atlantic (backend y frontend)

## Problema
La auditoría semanal (`security-audit.yml`) falló el 2026-12-08 en los dos repos por avisos de severidad alta. Además, packagist publicó avisos nuevos de Laravel el 2026-12-09, posteriores a esa corrida. La app va a instalarse en una máquina de pruebas compartida y conviene que llegue parcheada.

## Qué se construye
Actualizar versiones dentro de la misma versión mayor. No cambia ningún comportamiento ni pantalla.

| Repo | Paquete | Antes → después |
|---|---|---|
| Backend | `laravel/framework` | 12.69.3 → 12.76.0 |
| Backend | `symfony/filesystem`, `symfony/http-kernel`, `symfony/http-foundation` y demás `symfony/*` arrastrados | 7.4.x → 7.4.26 |
| Backend | arrastrados menores (`guzzlehttp/*`, `league/commonmark`, `nesbot/carbon`, `monolog`, etc.) | menor o parche; 1 paquete nuevo |
| Frontend | `i18next` | 26.3.1 → ≥ 26.3.4 (hoy resuelve 26.7.2) |

## Medido (ensayo del 2026-12-10, sobre copias de los lock)
- El backend resuelve con 38 actualizaciones y 1 instalación, sin cambiar `composer.json`.
- **Composer bloquea el `update` por defecto**: queda un aviso medio que afecta a todo Laravel 12 (`whereRelation()`, corregido solo en 13.46.0). El comando necesita `--no-security-blocking`, solo en esa ejecución; no se agrega ninguna excepción permanente a `composer.json`.

```
composer update laravel/framework symfony/filesystem symfony/http-kernel symfony/http-foundation -W --no-security-blocking
```

- Resultado esperado de la auditoría: backend sin altas ni críticas, con 1 media (la de `whereRelation()`).
- Exposición actual de esa media: `app/` no llama a `whereRelation`, `orWhereRelation` ni `whereMorphRelation`.

## Usuarios y permisos
Sin cambios.

## Criterios de aceptación
- [ ] `infra/audit.sh --strict` del backend termina con código 0.
- [ ] El único aviso que queda en el backend es el medio de `whereRelation()`. Si aparece otro, se lista en la spec antes de mezclar.
- [ ] Suite completa del backend (`infra/test.sh`) en verde y PHPStan sin errores.
- [ ] Frontend: `tsc --noEmit`, vitest y `vite build` en verde.
- [ ] Sobre el stack local: `npm run e2e:humo` y `npm run e2e:flujos` en verde.
- [ ] `composer install` desde el lock nuevo funciona en CI (PHP 8.3) sin banderas adicionales.
- [ ] `composer.json` no cambia (salvo que haga falta; en ese caso se justifica aquí).

## Casos de error y bordes
- Composer propone un cambio de versión mayor: se detiene y se vuelve a esta spec.
- Falla una prueba por cambio de comportamiento de Laravel (validación `distinct`, usada en 3 requests): se corrige el código o la prueba con la causa anotada; no se desactiva la prueba.
- Se publican avisos nuevos entre la spec y la implementación: parches se incluyen; cambios mayores se reportan aparte.
- `i18next`: si alguna traducción o interpolación cambia, vitest o el humo deben detectarlo; se revierte solo ese paquete.

## Fuera de alcance
- Laravel 13 (única vía para la media restante).
- `react-router` (Fase 35b). **La auditoría del frontend seguirá en rojo hasta 35b.**
- Dependencias de desarrollo del frontend (la auditoría usa `--omit=dev`).
- Volver bloqueante la auditoría en el CI normal.

## Entrega
Un PR por repo. Orden indiferente (no hay contrato entre ambos). Cada merge exige «mezcla #N».

## Preguntas abiertas
Ninguna bloqueante.

## Referencias
- `docs/specs/fase33-dependencias-seguridad.md`, `infra/audit.sh`, `.github/workflows/security-audit.yml`

## Resultado (2026-12-10)
- Backend: `laravel/framework` 12.76.0, `symfony/*` 7.4.26; `composer.json` sin cambios. `infra/audit.sh --strict` termina en 0 y queda solo el aviso medio previsto. Suite: 5417 pruebas, 0 fallos, 1 omitida. PHPStan sin errores.
- Frontend: `i18next` 26.7.2 (`package.json` pide `^26.3.4`). `tsc`, vitest (3018) y `build` en verde.
- Stack local: humo 24/24; flujos 144/145 y, tras cerrar los arqueos atrasados de la BD de desarrollo, el archivo de venta a cobro 16/16.
- Observado: el paso 15 (arqueo) falla si la BD de desarrollo tiene días anteriores sin cerrar. Depende de los datos, no de esta fase; conviene que la prueba los cierre antes.
