# Plan: campos de OSIS en la orden de trabajo (akdrilling)

> Creado el 2026-12-09. Rama legacy `akdrilling` (último commit `43cdb06` + botón «Sincronizar con OSIS» sin commit). **Sólo akdrilling.**
> Estado: **implementado el 2026-12-09 (sin commit, sin probar en navegador)**, ver sección 7: alcance = los 7 de la sección 1; D1 = a (columnas en `ordentrabajo`);
> D2 = Nuevo, Editar, Ver, lista configurable, Excel y filtros; D3 y D4 = sí (recomendado, sin objeción). Sigue a `PLAN-AKDRILLING-OSIS-CATALOGOS.md`.
> Origen: «agregar a la OT los campos que faltan; opcionales».

## 1. Alcance (supuesto, confirmar)

La OT ya tiene los 3 catálogos de OSIS que AMSYS maneja: `PrioridadId`, `TipoMantenimientoId`, `CentroCostoId`.
Faltan los 7 catálogos de OSIS que sólo están en `osis.catalogo_valor` (hoy **deshabilitados**, sin datos):

| Tipo OSIS | Etiqueta en la OT | Nota |
|---|---|---|
| `CLASE_OT` | Clase de OT | `000` «TODOS» no seleccionable (ya resuelto por `codigos_no_seleccionables`) |
| `CAUSA_FALLA` | Causa de falla | No se usa el catálogo `CausaFalla` de AMSYS (es de Confiabilidad, otros códigos) |
| `NATURALEZA_FALLA` | Naturaleza de falla | |
| `CLASIFICACION_NIVEL` | Clasificación de nivel | |
| `UBICACION` | Ubicación OSIS | Distinta de la ubicación técnica de AMSYS (`UbicacionId`, obligatoria): la etiqueta lo debe dejar claro |
| `EQUIPO_TRABAJO` | Equipo de trabajo | Cuadrilla, no el equipo/máquina (`EquipoId`) |
| `GRUPO_PLANEAMIENTO` | Grupo de planeamiento | |

`ALMACEN` quedó fuera al inicio; **se agregó el 2026-12-09 a pedido del usuario** como 8.º campo (`osisalmacen`, migración `OrdenTrabajo_OsisAlmacen`, script `legacy/portes/sql/akdrilling-OrdenTrabajo_OsisAlmacen.sql`). Se habilita su copia con `destino_amsys = NULL`: sólo va a `osis.catalogo_valor`, no crea/renombra/desactiva almacenes de logística. Validación no estricta (sólo advierte).

## 2. Hallazgos (verificados en el repo)

- `OrdenTrabajo` (tabla `ordentrabajo`) guarda los catálogos por `Id` de tablas de AMSYS. Los 7 nuevos no tienen tabla en
  AMSYS: la clave natural es el **código de OSIS** (`osis.catalogo_valor` PK = `tipo, codigo`; nunca se borran, sólo `activo = false`).
- Alta: `OrdenTrabajoController.Nuevo` (+ `NuevoPorAviso`, `NuevoPorOrdenTrabajo`, `NuevoPorUbicacion`, `NuevoPorEquipo`), modelo
  `OrdenTrabajoModel.Nuevo.ToOrdenTrabajo()`. Edición: `Editar` → `OrdenTrabajoLogica.ActualizarAsync`, que **copia campo por campo**
  sobre la entidad leída (hay que agregar los nuevos ahí o no se guardan).
- Vistas `Nuevo.cshtml` / `Editar.cshtml`: pestaña 1, fieldset «Información» (Centro de costo, Cuenta contable con `select2`);
  los datos se envían por AJAX armando el objeto a mano (`'centroCostoId': $('#CentroCostoId').val()`): hay que agregar cada campo ahí.
- `Ver.cshtml`: campos de sólo lectura con la descripción.
- Otras vías que crean OT (generación desde plan de mantenimiento, API móvil): no cambian; los campos quedan `NULL`.
- `IOsisCatalogoServicio.ListarActivosAsync(tipo)` / `ValidarCodigoAsync(tipo, codigo)` ya existen.

## 3. Decisiones

- **D1 — Dónde se guardan.**
  - **a (recomendada)**: 7 columnas `varchar(50) NULL` en `ordentrabajo` con prefijo `osis` (`osisclaseot`, `osiscausafalla`, …, como el resto de columnas de la tabla),
    con el código de OSIS. Simple: se guardan con el resto de la OT y salen en consultas, Excel y PDF sin joins nuevos.
  - b: tabla 1:1 `osis.orden_trabajo (orden_trabajo_id PK/FK, 7 columnas)`. Deja `ordentrabajo` igual que `main` (menos conflictos al
    traer cambios de `main`) y es el lugar natural para lo que venga después (id de la OT en OSIS, estado del envío), pero exige
    guardado y lectura aparte.
  - Sin FK a `osis.catalogo_valor` en ninguno de los dos casos (exigiría guardar también el `tipo`); la integridad la da la validación.
- **D2 — Dónde se ven.** Recomendado: Nuevo, Editar y Ver. Opcional: columnas en la lista configurable y en el Excel de OT, filtros.
- **D3 — Copiar al crear desde otra OT** (`NuevoPorOrdenTrabajo`): recomendado sí, como ya se copian los demás datos.
- **D4 — Habilitar los 7 catálogos** en `osis.catalogo_definicion` (la sincronización diaria los empezará a traer). Necesario: sin datos
  los combos salen vacíos.

## 4. Diseño (con D1 = a)

- **Entidad**: `OrdenTrabajo.OsisClaseOt`, `OsisCausaFalla`, `OsisNaturalezaFalla`, `OsisClasificacionNivel`, `OsisUbicacion`,
  `OsisEquipoTrabajo`, `OsisGrupoPlaneamiento` (`string?`). Constantes nuevas en `OsisCatalogoTipo`.
- **Migración** `OrdenTrabajo_CamposOsis`: 7 columnas + `UPDATE osis.catalogo_definicion SET habilitado = true WHERE tipo IN (...)`.
  Script idempotente `legacy/portes/sql/akdrilling-OrdenTrabajo_CamposOsis.sql` (requiere `Osis_Catalogos`).
- **Formularios** (Nuevo/Editar): fieldset nuevo «Datos OSIS» en la pestaña 1, 7 `select2` opcionales con opción «NINGUNO»,
  texto `[código] descripción`. Opciones de `ListarActivosAsync`. Se muestra **sólo** si la empresa del usuario es `Osis:EmpresaId`
  (`OsisWeb.Disponible`, como el botón de sincronizar). En Editar, si el valor guardado ya no está activo en OSIS, se agrega como
  opción «(inactivo en OSIS)» para no perderlo al guardar.
- **Validación** (servidor, `OrdenTrabajoController.Validar`): vacío = `NULL`. Con valor: `ValidarCodigoAsync`; si no es aceptable →
  error en el campo. Excepción: en Editar se acepta el mismo código que ya tenía aunque esté inactivo. Si OSIS está caído y el
  código no está en la copia local, falla la validación (la resincronización ya está limitada a una vez cada 10 min).
- **Guardado**: `OrdenTrabajoModel.Nuevo/Editar` + `ToOrdenTrabajo()` + copia en `OrdenTrabajoLogica.ActualizarAsync`.
- **Ver**: los 7 en sólo lectura con `[código] descripción` (una consulta por tipo a `osis.catalogo_valor`, o una sola con `IN`).
- **Pruebas** (`AMSYS.Pruebas`): validación (vacío, válido, inexistente, inactivo igual al guardado en Editar).

## 5. Orden de trabajo

1. Entidad, configuración, migración y script SQL; aplicar en copia local.
2. Validación + pruebas.
3. Modelos, controlador y `ActualizarAsync`.
4. Vistas Nuevo / Editar / Ver (y lista/Excel si D2 lo incluye).
5. Sincronizar los 7 catálogos (`AMSYS.OsisSync.exe` o el botón) y probar en el navegador: crear, editar, quitar un valor, OT sin datos OSIS.
6. Commit en `akdrilling` (sin push), bitácora en `clientes/akdrilling.md` y `ESTADO.md`.

## 6. Fuera de alcance

Enviar la OT a OSIS, tabla OT AMSYS ↔ OT OSIS, campos OSIS en Aviso, API móvil, reporte PDF de la OT.

## 7. Implementación (2026-12-09, rama `akdrilling`, sin commit)

- **Lista única de campos**: `AMSYS.Entidades/Gestion/OrdenTrabajoOsis.cs` (tipo, propiedad, clave de columna, etiqueta, título,
  getter/setter). La usan validación, guardado, lista, Excel, filtros y vistas. Constantes en `OsisCatalogoTipo`.
- **BD**: migración `20261209162701_OrdenTrabajo_CamposOsis` (7 columnas `varchar(50)` + `habilitado = true` para los 7 catálogos).
  Script idempotente `legacy/portes/sql/akdrilling-OrdenTrabajo_CamposOsis.sql` (requiere `Osis_Catalogos`). **No probado contra
  PostgreSQL** (Docker apagado).
- **Servicio OSIS**: `BuscarValoresAsync` (descripciones, incluye inactivos) y `ValidarOrdenTrabajoAsync` (vacío vale; con valor, activo
  y seleccionable; en edición se acepta el mismo código aunque esté inactivo). Repositorio: `ListarValoresAsync`.
- **Web**: Nuevo/Editar con fieldset «Datos OSIS» (partial `_CamposOsis.cshtml`, select2, opción «(inactivo en OSIS)» para el valor
  guardado), Ver en sólo lectura, `NuevoPorOrdenTrabajo` hereda los 7, lista con 7 columnas ocultas por defecto (`[código] descripción`),
  Excel, y 7 filtros en «Más filtros → OSIS». Todo sólo si la empresa es `Osis:EmpresaId`; si no, al editar se conservan los valores.
- **API móvil** (`api/.../editar`): conserva los campos de OSIS de la OT (la app no los envía y `ActualizarAsync` los copia).
- **Pruebas**: `AMSYS.Pruebas/Osis/OrdenTrabajoOsisPruebas.cs` (7). Total 60 en verde + 1 omitida (PostgreSQL).
- Nota: las 7 columnas aparecen en el selector de columnas de cualquier empresa (`CatalogoColumnas` no distingue empresa); fuera de
  akdrilling salen vacías.

Pendientes: aplicar el script (local y servidor), sincronizar los 7 catálogos, probar en el navegador (crear, editar, quitar un valor,
filtros, Excel, OT sin datos OSIS), commit.
