# Estándar de botones en modales (legacy)

Aprobado por el propietario el 2026-12-07. Implementado en `main` con el commit `02d7bc9`
(`style(ui): estandariza botones de modales`) y llevado el mismo día a las ramas activas (cherry-pick `-x` más
commits propios de cada rama; locales, **sin push**): akdrilling `3b9f084`; oterra `edd965b`; eulen `a7dd21b`;
caja_arequipa `1d7402c`; pyme `d2821b7`; agchavin `4efb090`. `ares` y `energiaycombustion` omitidas (abandonadas).
**Todo modal nuevo o modificado debe cumplirlo.**

## Pie del modal

- Botones en el `modal-footer`, alineados a la derecha (comportamiento por defecto de Bootstrap 5, sin `me-auto`).
- Orden visual y en el HTML: **[Acción principal] [Cancelar]**. No usar `order` ni `flex-row-reverse`.
  - Formularios: `[Guardar] [Cancelar]`.
  - Búsqueda/selección: `[Aceptar] [Cancelar]`.
  - Solo lectura: un único `[Cerrar]`.
- Acción principal: `btn btn-sm btn-primary`. Cancelar/Cerrar: `btn btn-sm btn-secondary` con `data-bs-dismiss="modal"`
  (nunca `btn-danger`).
- Cancelar es `type="button"` y nunca envía el formulario.
- Acciones secundarias (Eliminar, Exportar, Restablecer…) van a la izquierda: la última de ellas lleva `me-auto`.
  Ejemplo: `Seguridad/Usuario/_Editar.cshtml`.
- Esc cierra el modal (por defecto de Bootstrap; no usar `data-bs-keyboard="false"` salvo decisión explícita).

## Guardar: sólo con clic, Enter no guarda

- Guardar es `type="button"` y guarda en su evento `click` (AJAX). No usar `type="submit"` en modales.
- `helper.js` anula el envío nativo de cualquier `.modal form` (`$(document).on('submit', '.modal form', …)`),
  así Enter en un formulario de un solo campo no recarga la página.
- Catálogos (`helper.catalogo.modal`): el botón se marca con `data-accion="guardar"`; el pie común es
  `Views/Shared/_PieModalCatalogo.cshtml`.

## Búsqueda / selección

- Filtros en la cabecera de la tabla; Enter en un filtro busca. No hay botón Buscar (decisión 2026-12-07).
- Aceptar nace `disabled` y se habilita al marcar una fila:
  `helper.tabla.aceptarConSeleccion('#tblSeleccionar', '#btnAceptar')`.

## Confirmaciones

- Nunca `confirm()` nativo: usar `helper.confirmar(texto, titulo)` (SweetAlert2, devuelve una promesa con `true`
  si se confirma) o `Swal.fire` con `showCancelButton: true`.
- Orden: confirmar a la izquierda, cancelar a la derecha (orden por defecto de SweetAlert2; **no** usar
  `reverseButtons`). Comprobar `result.isConfirmed`.

## Casos especiales aceptados

- `PlanMantenimientoEquipo/_Editar` y `PlanMantenimientoUbicacion/_Editar`: la acción principal es
  "Guardar y reiniciar ciclo" (`btn-warning`) cuando el plan tiene avance; se mantiene.
- Quedan `alert()` nativos de aviso (p. ej. "El equipo no se encuentra montado"); no son confirmaciones.
