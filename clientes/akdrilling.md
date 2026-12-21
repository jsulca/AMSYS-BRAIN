# Cliente: akdrilling

> Esqueleto creado el 2026-10-31 a partir de `git log`, `legacy/planes/PLAN-MULTICLIENTE.md` y
> `migracion/PENDIENTES-MIGRACION.md`. Completar el detalle al tocar la rama.

| Campo | Valor |
|---|---|
| Rama legacy | `akdrilling` |
| Último commit (revisado 2026-10-31) | `637bbb0 2026-10-16` |
| Commits propios / atrasados respecto a `main` | 4 / 2 |
| Divergencia | 🟢 Baja (rama nueva del 2026-10-11, desde `main`) |
| Ola de migración | Sin asignar |
| Base de datos legacy | `amsys_v3_akdrilling` (según `appsettings` de la rama, 2026-11-19) |
| Servidor / despliegue | Por documentar (sin claves) |
| Configuración en la plataforma | Pendiente (`D:\Documentos\Amsys\tools\clientes\`) |
| Estado de migración | Pendiente |

## Módulos y particularidades

Carga masiva de datos y ajuste de permisos (commits del 2026-10-15).

**Material.NroParte** (2026-11-16): campo propio de akdrilling, texto opcional de máx. 100 (`material.nroparte varchar(100)`). En los modales Nuevo/Editar, en la lista (debajo de la descripción) y como filtro. Migración `20261116161935_Material_AgregarNroParte`; script `legacy/portes/sql/akdrilling-Material_AgregarNroParte.sql` (idempotente, sólo esta migración; antes debe estar aplicada `Administracion_Superconjunto`).

**Integración con OSIS (ERP de AKD)** (2026-12-09): copia diaria de catálogos de OSIS en el esquema `osis` (tabla genérica `osis.catalogo_valor`) que además alimenta `prioridad`, `tipomantenimiento` y `centrocosto` de la empresa `Osis:EmpresaId`. Consola `AMSYS.OsisSync` para el Programador de tareas (02:00). `prioridad.codigo` nuevo (opcional). Clave en la variable de entorno `Osis__Clave`. Ver `legacy/planes/PLAN-AKDRILLING-OSIS-CATALOGOS.md`.

**OSIS es exclusivo de la rama `akdrilling`**: no portar nada de OSIS a `main` ni a otras ramas. Referencia técnica completa de la API (verificada en QA del 2026-12-02 al 2026-12-12: login, OT, repuestos, pedido desde OT, materiales, stock, 14 tablas maestras, pendientes con OSIS): `legacy/integraciones/osis/README.md`. Fixtures de QA en `legacy/integraciones/osis/fixtures/` (sin `tusersol.json`, que sólo trae nombres de personas).

**Plan de mantenimiento**: igual que `main` desde el 2026-10-31 (commit `2b4cef5`, sin push). Antes: variante A — ver `legacy/analisis/plan-mantenimiento-por-cliente.md` (revisado 2026-10-31).

## Pendientes

No aparece en PLAN-MULTICLIENTE ni en PENDIENTES-MIGRACION (es posterior). Le faltan 2 commits de `main`.

## Bitácora

| Fecha | Qué |
|---|---|
| 2026-10-31 | Ficha creada (esqueleto) |
| 2026-10-31 | Plan de mantenimiento unificado con main (`2b4cef5`, sin push) |
| 2026-11-10 | Módulo de Administración = main (`f70a89a`, cherry-pick de la Fase 0, sin push); migración `Administracion_Superconjunto` por aplicar en servidor |
| 2026-11-10 | Relación del material (DU-04) sincronizada (`ec3685d`, sin push) |
| 2026-11-16 | Campo `NroParte` en Material (máx. 100): migración `Material_AgregarNroParte` + script SQL; commit `6751607` (sin push); sin probar en navegador ni aplicar en servidor |
| 2026-11-16 | Vista previa del comportamiento del plan (paginada, sólo posiciones con ejecución, «Veces en el ciclo», sugerencia de divisor común) = main: cherry-pick de `0d9fb5a` → `f0d07b5` (sin push). Compila; sin prueba en navegador |
| 2026-12-07 | **Estándar de botones en modales** (`legacy/ESTANDAR-UI-MODALES.md`), local **sin push**: `3b9f084` (cherry-pick limpio). Pie [Guardar/Aceptar] [Cancelar] a la derecha, Cancelar `btn-secondary`, solo lectura [Cerrar], Enter no guarda, Aceptar deshabilitado sin selección, `confirm()` → `helper.confirmar`. Compila; sin prueba en navegador |
| 2026-12-09 | **Catálogos de OSIS** (`legacy/planes/PLAN-AKDRILLING-OSIS-CATALOGOS.md`): esquema `osis`, servicio, consola `AMSYS.OsisSync`, pruebas `AMSYS.Pruebas` (54 en verde, incluida una con PostgreSQL real), `prioridad.codigo` opcional. Migración `Osis_Catalogos` + script `legacy/portes/sql/akdrilling-Osis_Catalogos.sql`. Commit `43cdb06` (sin push); falta prueba contra OSIS QA (sin clave), confirmar `EmpresaId`, aplicar en servidor y tarea programada |
| 2026-12-09 | **Botón «Sincronizar con OSIS»** en Prioridades, Tipos de mantenimiento y Centros de costo, y **7 campos de OSIS opcionales en la OT** (`legacy/planes/PLAN-AKDRILLING-OSIS-OT-CAMPOS.md`): Nuevo/Editar/Ver, lista, Excel, filtros; migración `OrdenTrabajo_CamposOsis` + script `legacy/portes/sql/akdrilling-OrdenTrabajo_CamposOsis.sql`. Compila, 60 pruebas en verde; sin commit, sin prueba en navegador ni en BD |
| 2026-12-09 | **Almacén de OSIS en la OT** (8.º campo, a pedido): columna `osisalmacen`, migración `OrdenTrabajo_OsisAlmacen` + script `legacy/portes/sql/akdrilling-OrdenTrabajo_OsisAlmacen.sql`; habilita la copia de `ALMACEN` sin alimentar la tabla `almacen` de logística. 60 pruebas en verde; sin commit ni prueba en BD |
| 2026-12-12 | Referencia de la API de OSIS (README, prompt de catálogos, colección Postman 12/12, scripts de prueba) copiada a `legacy/integraciones/osis/`, con fixtures salvo `tusersol.json`. Los campos de OSIS en la OT (incl. Almacén) ya tienen commit: `fb510bd`. Siguiente frente: enviar la OT a OSIS (crear OT → repuestos masivo → aprobador → pedido); bloqueado por `AprobadoPor` y por el endpoint de solicitud de servicio |
| 2026-12-12 | Plan de envío de la OT a OSIS (`legacy/planes/PLAN-AKDRILLING-OSIS-ENVIO-OT.md`): SolicitadoPor elegido en la OT (copia de `tusersol`), NivelMaquina = `Equipo.Codigo`, material = `CodigoPersonalizado`, botón manual. Fase 1 sin bloqueos; aprobador, pedido y servicios esperan a OSIS. Sin implementar |
| 2026-12-12 | Plan rehecho como **pedidos**: una OT de AMSYS → N OT de OSIS, cada una con los materiales elegidos (sólo de la OT, cantidades parciales) y su pedido de material; cabecera bloqueada en AMSYS desde la primera OT de OSIS; descripción `código - descripción`. Sin implementar |
| 2026-12-12 | D9: **Aprobador** como campo de la OT (`osisaprobadopor`, desde `tusersol`), obligatorio para pedir, se envía al crear la OT de OSIS; por verificar en QA que `crear` lo acepte |
| 2026-12-12 | **Prueba en QA OK**: crear OT con `AprobadoPor` lo guarda → repuestos → pedido 201 (OT `2026120007`, pedido `2026120002`, con `UrlPdf`). Se acaba el bloqueo del aprobador. Fixtures en `legacy/integraciones/osis/fixtures/pedido/`. Inconsistencias a reportar a OSIS: nombre del aprobador en el pedido, `PrecioUnitario` 0 |
| 2026-12-12 | **Fase 1 de pedidos OSIS (base)**, commit `164829b` (sin push): solicitante/aprobador en la OT con buscador, catálogos `tusersol`/`maquinasnivel`, envío POST seguro, `osis.pedido(_item)`, lógica de pedido con estados y reintento, bloqueo D7 en Editar web. Migración `Osis_Pedidos` + script `legacy/portes/sql/akdrilling-Osis_Pedidos.sql`. 78 pruebas en verde. Falta: modal de pedido, sección «Pedidos OSIS» en Ver, D7 en UI y API móvil, aplicar script y probar en navegador (ver §8 del plan) |
| 2026-12-13 | **Interfaz de pedidos OSIS** (§8 del plan): botón y modal «Pedir materiales a OSIS» en Ver, acciones `PedirOsis`/`ReintentarPedidoOsis` (permiso Editar), pestaña «Pedidos OSIS» con estado, ítems, error, Reintentar y Ver PDF. Commit `ab0d6e4` (sin push); compila, 78 pruebas en verde; sin prueba en navegador. Falta D7 en UI y API móvil, aplicar script y probar |
| 2026-12-13 | Bug en la prueba: el buscador de Solicitado por / Aprobado por no listaba. `Url.Action(..., new { area = "Gestion" })` genera `/OrdenTrabajo/BuscarOsis?area=Gestion` (sin área en la ruta) y el filtro de permisos responde «Tu rol no tiene concedida esta pantalla». Corregido con rutas literales `/Gestion/OrdenTrabajo/...` en Index, `_CamposOsis`, Ver y `_PedirOsis` (también afectaba PedirOsis/ReintentarPedidoOsis). **En vistas legacy no usar `Url.Action` con área** |
| 2026-12-14 | **Bug: el pedido quedaba en BORRADOR** aunque OSIS lo generó (OT `2026120008` en QA). `OsisPedidoRepositorio.GuardarAsync` leía sin tracking (el contexto es **NoTracking por defecto** en `Program.cs`) y `SaveChanges` no guardaba nada. Corregido con `AsTracking()`. Las pruebas no lo vieron porque usan un repositorio en memoria. **En legacy, todo lo que se lee para modificar y guardar con EF necesita `AsTracking()`**. El pedido de la prueba hay que corregirlo a mano en la BD (estado, OT de OSIS, `numero_pedido`, `item_osis`) y **no reintentarlo** (crearía otra OT) |
| 2026-12-14 | Pedidos a OSIS también desde **Ejecutar** (`Notificar.cshtml`): botón, pestaña «Pedidos OSIS» que se refresca sola (acción `PedidosOsis`) sin perder lo notificado. `FiltroAccion` admite alternativas por coma; `PedirOsis`/`ReintentarPedidoOsis` con permiso **Editar o Notificar**. **Precio unitario editable** por material en el modal (por defecto `Material.Precio`), viaja como `CostoEstimado.Unitario`; precio negativo rechazado. select2 de los campos buscables se inicia desde la vista (`iniciarCamposOsis()`). Commit `dde6204` (sin push); 80 pruebas OSIS en verde, compila; sin probar en navegador. `appsettings.json` locales sin commitear (credenciales) |
| 2026-12-14 | **Stock por almacén y material**: OSIS tiene `GET almacenes/stock/consulta-paginado/...` (README §9) con filtros `Almacenes` y `Buscar`; no está implementado en AMSYS. Por verificar en QA que `Buscar` con el código exacto devuelva sólo ese material (con filtros tarda ~13 s). Idea: columna «Stock OSIS» (`StockALaFecha − CantidadReservada`) en el modal de pedido, cargada en segundo plano, por el almacén de la OT |
| 2026-12-18 | Commits sin push en `akdrilling`: precio sugerido por última compra y stock por almacén al pedir (`9b121bd`), avance de cada repuesto en «Pedidos OSIS» (`11bfe44`), catálogo de servicios de OSIS (`f46c99a`), solicitud de servicio desde la OT (`3726594`), «Es overhaul» al crear la OT en OSIS (`af97f26`). Scripts `akdrilling-Osis_Servicios.sql`, `akdrilling-Osis_SolicitudServicio.sql` y `akdrilling-Osis_EsOverhaul.sql` |
| 2026-12-21 | **Solicitud de servicio probada en QA** (OT `2026120018`, solicitud `2026120011`). OSIS devuelve el número en `SolicitudesServicio[]` e `Items[].NroSolServicio`, pero AMSYS no lo guardaba (el lector sólo buscaba en objetos). Corregido en `e54a4fe` (sin push), 127 pruebas OSIS en verde. La solicitud de la prueba hay que corregirla a mano en la BD (`numero_solicitud` desde `respuesta_solicitud`) y **no reintentarla** |
| 2026-12-21 | Errores de la solicitud de servicio en QA: `Falta NumeroOrden (...)` y `El ítem 00001 ya tiene una Solicitud de Servicio (2026120008)` (un ítem, una sola solicitud). Ante el segundo, o en un reintento, AMSYS registra el `NroSolServicio` que ya tienen los repuestos en vez de quedar en error: `5c522ca` (sin push), 132 pruebas OSIS en verde. `Archivo` no es obligatorio |
| 2026-12-21 | La solicitud de servicio **exige aprobador** (400 en QA); AMSYS ya lo exigía antes de solicitar. **Moneda de la OT** para OSIS: select en Datos OSIS (SO = SOLES por defecto, DO = DÓLARES), se envía `Moneda.Codigo` al crear la OT y queda bloqueada después. Migración `Osis_Moneda` + script `legacy/portes/sql/akdrilling-Osis_Moneda.sql`. Commit `d4ab58e` (sin push), 139 pruebas en verde; sin probar en navegador ni en QA |
| 2026-12-21 | **Stock OSIS al armar la OT**: en Nuevo y Editar, columna «STOCK OSIS» en Materiales y Materiales con secciones con el disponible (stock − reservado) del almacén de Datos OSIS, en rojo si no alcanza; el detalle (al pasar el mouse) trae los otros almacenes. Acción `StockOsis` (permiso Nuevo o Editar, máx. 50 códigos), una consulta por código; cambiar almacén o cantidad no vuelve a consultar. Commit `db43fb5` (sin push), 140 pruebas en verde; sin probar en navegador. Ojo: cada consulta de stock tarda en OSIS (README §9) |
| 2026-12-21 | **OSIS en la API de la app** (`api/OrdenTrabajo/osis`): parámetros, stock, materiales para pedir, pedir, servicios, proveedores, solicitar servicios, reintentar, pedidos y seguimiento; `guardar`/`editar` aceptan `osisMoneda` y `osisEsOverhaul` opcionales y `buscar` los devuelve con `osisAlmacen`. Referencia: `legacy/integraciones/osis/api-app.md`. Commit `c208a72` (sin push); compila, sin probar con la app. **Decisión del usuario:** D7 no se aplica en `editar` de la API (OT de AMSYS y pedido en OSIS son independientes; en OSIS queda el antecedente) |
