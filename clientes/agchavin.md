# Cliente: agchavin

> Esqueleto creado el 2026-10-31 a partir de `git log`, `legacy/planes/PLAN-MULTICLIENTE.md` y
> `migracion/PENDIENTES-MIGRACION.md`. Completar el detalle al tocar la rama.

| Campo | Valor |
|---|---|
| Rama legacy | `agchavin` |
| Último commit (revisado 2026-10-31) | `be90f45 2026-10-26` |
| Commits propios / atrasados respecto a `main` | 79 / 82 |
| Divergencia | 🔴 Muy alta (10 migraciones propias) |
| Ola de migración | 3 (con rentanor) |
| Base de datos legacy | `amsys_v3_agchavin` |
| Servidor / despliegue | BD en `10.2.1.2` (PostgreSQL 13.7, `amsys_v3_agchavin`, servidor compartido con otros clientes). Despliegue de la web: por documentar (sin claves) |
| Configuración en la plataforma | Pendiente (`D:\Documentos\Amsys\tools\clientes\`) |
| Estado de migración | Pendiente |

## Módulos y particularidades

`INDICADORES_CONFIABILIDAD` (incluye indicador mundial, `IndicadorGrupo`), `REPORTE_PDF_OT`, Home idéntico a rentanor, campo `Equipo.Orden`.

**Plan de mantenimiento**: igual que `main` desde el 2026-10-31 (commit `5b9825d`, publicado). Antes: variante C (factor siempre en contador, posición absoluta) — ver `legacy/analisis/plan-mantenimiento-por-cliente.md` (revisado 2026-10-31).

## Pendientes

Porte de la UI de `main` hecho el 2026-10-26 (`legacy/portes/PORTE-UI-MAIN-AGCHAVIN.md`). Migración `20261020022722_VistaLista_Crear_Almacen_AgregarActivo` aplicada en localhost el 2026-10-30; **falta en el servidor 10.2.1.2 / producción**. Al 2026-10-31 hay ~45 archivos modificados sin commit en la rama (programación de OT, notificación de tareas, migración `20261030152417_OrdenTrabajo_AgregarProgramacion`).

**Manual de usuario (2026-11-05)**: HTML estático en `AMSYS.WebAdmin/wwwroot/manual/` (portada + 6 capítulos: 1 ubicaciones y equipos con árbol jerárquico y parámetros, 2 hojas de ruta y secciones, 3 planes, 4 órdenes de trabajo, 5 avisos, 6 administración/metadatos; 36 capturas reales de localhost en `manual/img/`; índice lateral y anterior/siguiente generados desde los `<h2 id>`). Enlace "Manual de usuario" en el menú de usuario (`Views/Shared/_Header.cshtml`) y en el pie (`Views/Shared/_Footer.cshtml`). Se sirve sin sesión (archivos estáticos). Commit `4ea59bd` (publicado en origin, 2026-11-05).

Hallazgos al escribirlo:
- La sincronización Aviso→OT solo ocurre al cambiar el estado desde `OrdenTrabajo/Editar` (`OrdenTrabajo.Controller.cs` ~l. 341): cerrar desde Ejecutar (`Notificar`) no finaliza el aviso (= `MNT-007`, sigue vigente en agchavin). El manual indica finalizarlo a mano desde Gestionar.
- En la base local `amsys_v3_agchavin` no están registradas las páginas `ProgramacionEmpleado` (Mis Órdenes de Trabajo) ni `NotificacionTarea` (Monitoreo / Reporte de actividades): el Administrador recibe 403. Documentadas en el manual sin captura.

## Bitácora

| Fecha | Qué |
|---|---|
| 2026-10-31 | Ficha creada (esqueleto) |
| 2026-10-31 | Plan de mantenimiento unificado con main (`5b9825d`, publicado) |
| 2026-10-31 | Porte de Seguridad de `main` (SG-01…25), commit `d527ecd` (publicado en origin), probado en navegador, migración `20261101015429_Seguridad_PortarDesdeMain` aplicada en localhost (no en servidor); rol de instalación `SUPER ADMIN`: `legacy/portes/PORTE-SEGURIDAD-MAIN-AGCHAVIN.md` |
| 2026-11-05 | Manual de usuario estático en `wwwroot/manual/` + enlaces en cabecera y pie (sin commit) |
| 2026-11-05 | Manual: capítulos nuevos Ubicaciones y equipos (árbol jerárquico) y Administración (metadatos); renumeración |
| 2026-11-05 | Manual commiteado y publicado en `agchavin`: `4ea59bd` |
| 2026-11-05 | Revisión de migraciones en `10.2.1.2` (`amsys_v3_agchavin`, solo lectura con `dotnet ef migrations list`): 33/36 aplicadas, última `20250831143101_Actualizar_OrdenTrabajo_PMS`. **Pendientes**: `20261020022722_VistaLista_Crear_Almacen_AgregarActivo`, `20261030152417_OrdenTrabajo_AgregarProgramacion`, `20261101015429_Seguridad_PortarDesdeMain` |
| 2026-11-05 | Script idempotente de las 3 pendientes generado en la raíz del legacy: `migracion-agchavin.sql` (sin versionar; solo esquema, sin datos). Tras aplicarlo faltan los datos de Seguridad: pasos 2–3 de `legacy/portes/PORTE-SEGURIDAD-MAIN-AGCHAVIN.md` |
| 2026-11-05 | **10.2.1.2 actualizado** (`amsys_v3_agchavin`). Respaldo previo `pg_dump -Fc` en `D:\Documentos\Alphamanufacturas\AMSYSackupsmsys_v3_agchavin_10.2.1.2_antes-migraciones_20261105.dump`. Aplicadas las 3 migraciones (36/36). Datos de Seguridad: perfiles (SUPER ADMIN y ADMINISTRADOR → 0, TECNICO → 1); límites 21 total / 6 admin / 15 mant / 0 / 0; TECNICO sin anular OT ni rechazar aviso; página Rastro de seguridad + 4 controles SG-16 solo para SUPER ADMIN; páginas y menús (bajo Órdenes de Trabajo, ids 114–116) de Mis Órdenes de Trabajo, Monitoreo y Reporte de actividades para SUPER ADMIN, ADMINISTRADOR y TECNICO. **Falta desplegar el código** (`4ea59bd`): procedimiento no documentado |
| 2026-11-10 | Módulo de Administración = main (`3b801b9`, sin push): backend del plan AD + Fase 0, migración `Administracion_DesdeMain` (script en `legacy/portes/sql/`). Probado 65/65 en copia local. Detalle: `legacy/portes/PORTE-ADMINISTRACION-MAIN-AGCHAVIN-AKDRILLING.md` |
| 2026-11-10 | Relación del material con equipos, secciones y OT (DU-04) sincronizada (`018b7d3`, sin push) |
| 2026-11-16 | Vista previa del comportamiento del plan desde main `0d9fb5a` → `a1e2ac6` (sin push): nuevo partial `_Comportamiento.cshtml`; Ver y Asignar dejan la tabla inline (que pintaba todas las posiciones) y usan el partial. Sin la vista previa en vivo de Nuevo/Editar (acción `Comportamiento` de main no portada). Compila; sin prueba en navegador |
| 2026-11-22 | **API móvil = main** (`3e49042`, publicado): carpeta `AMSYS.WebAdmin/Api` copiada de main sin `WorkOrderKanban` ni `codigoExterno` (agchavin no tiene la columna). Backend traído de main: `NotificacionMaterialLogica`, `OrdenTrabajoAdjuntoLogica` (+ registro en `Program.cs`), `OrdenTrabajoLogica.ActualizarEstadoAsync` (notificar desde la app), `OrdenTrabajoTarea.EjecutadoEspecificado` (no se persiste; `ActualizarAsync` lo respeta si viene, la web no lo envía), `Seccion.BuscarAsync`, `UbicacionFiltro.CodigoNombre`. `api/OrdenTrabajo/pdf/{id}` usa el reporte QuestPDF propio de agchavin. Sin migraciones. Probado en copia local (28 llamadas: GET de todos los controladores, validaciones 400, notificar con cierre técnico → log, comentario, avance de tareas y desbloqueo del plan). Para la app Flutter: mismos contratos que main, salvo Kanban y `codigoExterno` |
| 2026-11-22 | Push de `agchavin` (`4ea59bd..3e49042`): publica también `3b801b9`, `018b7d3` y `a1e2ac6` |
| 2026-11-22 | Migración `20261110151627_Administracion_DesdeMain` aplicada en `amsys_v3_agchavin` local y en **10.2.1.2** (37/37 = rama) con `legacy/portes/sql/agchavin-Administracion_DesdeMain.sql`. Respaldo previo del servidor: `D:\Documentos\Alphamanufacturas\AMSYSackupsmsys_v3_agchavin_10.2.1.2_antes-Administracion_DesdeMain_20261122.dump`. **Falta desplegar el código** (`3e49042`) |
| 2026-11-22 | Documento para el desarrollador de la app Flutter: `clientes/agchavin-app-movil-cambios-api.md` (rama de la app desde `main`; quitar Kanban y `codigoExterno`; PDF propio) |
| 2026-12-07 | **Estándar de botones en modales** (`legacy/ESTANDAR-UI-MODALES.md`), local **sin push**: `a2c9343` (cherry-pick), `4efb090` (4 confirm propios → SweetAlert2). Pie [Guardar/Aceptar] [Cancelar] a la derecha, Cancelar `btn-secondary`, solo lectura [Cerrar], Enter no guarda, Aceptar deshabilitado sin selección, `confirm()` → `helper.confirmar`. Compila; sin prueba en navegador |
