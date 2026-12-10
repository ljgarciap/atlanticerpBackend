# Spec: Fase 35b — `react-router` 6 → 7

**Fecha**: 2026-12-10
**Pedida por**: Luis
**Estado**: Implementada (2026-12-10), pendiente de mezclar
**Proyecto**: Atlantic (frontend)

## Problema
`react-router` 6.30.6 tiene avisos de severidad alta (redirecciones abiertas, entre otros; afectan hasta 7.18.2). Es la opcional 33c de la Fase 33, que entonces era moderada. No hay corrección en la rama 6.

## Qué se construye
Subir `react-router-dom` de 6.30.6 a 7.18.7. La navegación, las guardas y las pantallas quedan igual.

## Medido (2026-12-10)
- 174 archivos importan el router; 26 pruebas lo simulan (`vi.mock`).
- Modo usado: `BrowserRouter` + `Routes`. No hay data router (`createBrowserRouter`, `loader`, `useBlocker`), así que la mayoría de los cambios mayores de la v7 no aplican.
- Una sola ruta comodín (`path="*"`, en la raíz de `App.tsx`): el cambio de resolución relativa bajo comodines no debería afectar.
- Sin `React.lazy`. La v7 envuelve las actualizaciones de estado en `startTransition`: es el cambio con más probabilidad de mover algo (tiempos en pruebas, redirecciones tras login).
- Requisitos de 7.x: Node ≥ 20 (CI usa 20), React ≥ 18 (usamos 18.3).
- `npm audit --omit=dev` simulado con 7.18.7 e `i18next` parcheado: **0 vulnerabilidades**.

## Decisión de diseño propuesta
Mantener el paquete `react-router-dom` (en v7 reexporta `react-router`). Así no se tocan los 174 archivos. Pasar a importar de `react-router` queda para otra ocasión; mezclarlo con el cambio de versión haría el PR irrevisable.

No se propone saltar a la 8.x: es otra versión mayor y no hace falta para cerrar los avisos.

## Usuarios y permisos
Sin cambios. Las guardas de acceso (`RequireAnyPermission`, `GuestOnly`, `RequireAuth`) deben decidir exactamente lo mismo.

## Criterios de aceptación
- [ ] `infra/audit.sh --strict` del frontend termina con código 0.
- [ ] `tsc --noEmit`, vitest completo y `vite build` en verde, sin pruebas eliminadas ni omitidas nuevas.
- [ ] `accessGuards.equivalence.test.ts` pasa sin cambiar sus datos.
- [ ] `npm run e2e:humo` (14 roles) y `npm run e2e:flujos` en verde sobre el stack local.
- [ ] Un enlace directo abierto sin sesión (p. ej. de un correo) lleva, tras iniciar sesión, a esa misma pantalla.
- [ ] Un destino externo en el estado de login (`//sitio`, `/\sitio`, `https://…`) se ignora y lleva al inicio del usuario (`safeReturnPath`).
- [ ] Atrás y adelante del navegador funcionan entre listado y detalle, conservando los filtros de la URL.
- [ ] La protección de cotización sin guardar (`unsavedQuoteGuard`) sigue avisando al salir.
- [ ] Una ruta inexistente y una sin permiso redirigen al inicio del rol, sin bucles ni errores en consola.
- [ ] La consola del navegador no muestra errores ni advertencias nuevas del router.

## Casos de error y bordes
- Sesión caducada a mitad de un formulario: vuelve al login y regresa a la pantalla.
- Cambio de contraseña obligatorio y «Ver como usuario»: las redirecciones llegan al destino esperado.
- Una prueba falla por tiempos (`startTransition`): se ajusta con esperas (`findBy`/`waitFor`), no con pausas fijas.
- Si la v7 exige cambiar más que pruebas y puntos aislados de redirección, se detiene y se vuelve a esta spec.

## Fuera de alcance
- Data router, `loader`/`action`, `React.lazy` o dividir `App.tsx`.
- Cambiar los imports a `react-router`.
- React 19.

## Entrega
Un PR en el frontend, después de 35a (así la auditoría queda en verde al mezclarlo y un fallo se atribuye a un solo cambio). Requiere Senior Review y, por tocar redirecciones, revisión de seguridad.

## Preguntas abiertas
Ninguna bloqueante.

## Referencias
- `src/App.tsx`, `src/lib/returnPath.ts`, `src/components/GuestOnly.tsx`, `src/lib/accessGuards.equivalence.test.ts`, `src/store/unsavedQuoteGuard.ts`

## Resultado (2026-12-10)
- `react-router-dom` 7.18.7, sin cambios de código de aplicación ni de pruebas existentes.
- `tsc`, vitest (3018) y `build` en verde; `infra/audit.sh --strict` del frontend: 0 vulnerabilidades.
- Stack local: humo 24/24, flujos 145/145 y `e2e/flujos/navegacion.spec.ts` (5 casos: enlace directo, tres destinos externos, historial y ruta inexistente).
- La protección de cotización sin guardar no depende del router (store + `Sidebar` + `beforeunload`); queda cubierta por las pruebas unitarias existentes, no se recorrió en navegador.
- Revisión (Senior y seguridad) del diff: solo `package.json`, el lock y el e2e nuevo; los redirects siguen pasando por `safeReturnPath`. Sin hallazgos bloqueantes.
