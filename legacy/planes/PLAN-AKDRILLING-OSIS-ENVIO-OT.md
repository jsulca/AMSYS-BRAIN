# Plan: pedidos de material de la OT de AMSYS a OSIS (akdrilling)

> Creado el 2026-12-12. Rama legacy `akdrilling` (último commit `fb510bd`). **Sólo akdrilling.**
> Estado: **diseño cerrado el 2026-12-12** (D1–D9). **Flujo completo verificado en QA el 2026-12-12** (OT `2026120007` → pedido `2026120002`,
> `legacy/integraciones/osis/fixtures/pedido/`). Falta verificar D2 y D3 en la BD (el usuario pidió no consultar todavía);
> **fase 1 en curso** (base hecha, falta la interfaz, ver §8). Sigue a `PLAN-AKDRILLING-OSIS-CATALOGOS.md` y `PLAN-AKDRILLING-OSIS-OT-CAMPOS.md`.
> Referencia de la API: `legacy/integraciones/osis/README.md` (§ entre paréntesis = sección de ese README).

## 1. Modelo: una OT de AMSYS → N pedidos → N OT de OSIS

Cada vez que se necesitan materiales se hace un **pedido**: el usuario elige materiales **de la OT de AMSYS** y la cantidad, y AMSYS
crea **una OT nueva en OSIS** con esos repuestos y genera en ella el **pedido de material**. Una OT de OSIS nace, recibe sus
repuestos, genera su pedido y **no se vuelve a tocar**. Si luego hacen falta más materiales, se hace otro pedido = otra OT de OSIS.

```
OT AMSYS 0001 (materiales: A ×10, B ×2, C ×1)
   ├─ Pedido 1: A ×4, B ×2  ──► OT OSIS 2026120004 ──► pedido de material
   ├─ Pedido 2: C ×1        ──► OT OSIS 2026120011 ──► pedido de material
   └─ Pedido 3: A ×6        ──► OT OSIS 2026120020 ──► pedido de material
```

Consecuencias:
- No se usan `modificar` de OT ni de repuestos: desaparecen los problemas de «no se puede quitar un repuesto» y del `Total` al
  modificar (§6.4).
- **`AprobadoPor`**: OSIS lo exige para generar el pedido (§7) y para modificar la OT (§5.4), pero la colección no lo trae.
  Decisión D9: campo propio de la OT de AMSYS, desde `tusersol`, enviado al crear la OT de OSIS. **Verificado el 2026-12-12**:
  crear lo guarda y el pedido se genera (201). Ya no hay bloqueo de OSIS para el flujo de materiales.

## 2. Flujo de un pedido

```
[Pedir materiales a OSIS] (Ver/Editar OT, sólo empresa Osis:EmpresaId)
 1. Modal: materiales de la OT con Cantidad, Ya pedido, Pendiente y «A pedir» (≤ pendiente); observación del pedido.
 2. Validar en AMSYS: cabecera OSIS completa y en catálogos, equipo en maquinasnivel, cada material con CodigoPersonalizado,
    cantidades > 0 y ≤ pendiente.                                      → osis.pedido estado BORRADOR
 3. POST mantto/orden-mantenimiento/crear                              → Uuid + NumeroOrden; estado OT_CREADA
 4. POST mantto/orden-mantenimiento-repuestos/crear-masivo (todo o nada) → ítems 00001…; estado REPUESTOS_CARGADOS
 5. (AprobadoPor va en el paso 3, D9 — verificado)
 6. POST compras/pedido-material/generar-desde-ot  → NumeroPedido, Estado, UrlPdf; estado PEDIDO_GENERADO
    (si `Omitidos` no viene vacío, se guarda y se muestra como advertencia)
```

- **Reintento**: continúa desde el último paso logrado con **la misma OT de OSIS** (si ya hay `NumeroOrden`, nunca se crea otra).
  Un error deja el estado en que quedó + `mensaje_error` (texto de OSIS, p. ej. «Ítem 2: Material X no existe…»).
- **Cancelar** un pedido sólo es posible en BORRADOR (nada en OSIS). Si ya hay OT en OSIS, queda registrada aunque no tenga pedido.
- La cantidad reservada cuenta desde que el pedido sale de BORRADOR (evita pedir dos veces lo mismo mientras se reintenta).

## 3. Correspondencia de campos

**Cabecera (OT de OSIS ← OT de AMSYS)** — igual en todos los pedidos de la misma OT (D6):

| OSIS | AMSYS |
|---|---|
| IdCia | `Osis:IdCia` (`01`) |
| Anio, Mes, FechaEmision | Fecha del pedido |
| **Descripcion** | `"{OrdenTrabajo.Codigo} - {OrdenTrabajo.Descripcion}"` (D8). Largo máximo en OSIS por confirmar: recortar si hace falta |
| Prioridad, CentroCosto, TipoMantenimiento | `Prioridad.Codigo`, `CentroCosto` (código), `TipoMantenimiento.Codigo` |
| CausaFalla, Almacen | `OsisCausaFalla`, `OsisAlmacen` (opcionales en la OT; **obligatorios para pedir**) |
| SolicitadoPor | `OsisSolicitadoPor` (nuevo; buscador sobre la copia de `tusersol`) (D1) |
| AprobadoPor | `OsisAprobadoPor` (nuevo; buscador sobre la copia de `tusersol`) (D9). Formato `{ "Codigo": "..." }` como los demás (por confirmar) |
| NivelMaquina | `Equipo.Codigo` (D2) |
| FechaInicioEstimada / FechaInicioReal | `InicioProgramado` (si no hay, fecha del pedido) en ambas, sin hora. Menor; ajustar si OSIS indica otra cosa |
| ClaseOrden, NaturalezaFalla, ClasificacionNivel, Ubicacion, EquipoTrabajo, GrupoPlaneamiento | Los `Osis*` opcionales de la OT |

**Repuesto (ítem ← material de la OT):** `Material.Codigo` = `Material.CodigoPersonalizado` (D3), `CantidadSolicitada` = «A pedir»,
`Descripcion` = `Material.Descripcion`, `NumeroParte` = `NroParte`, `CostoEstimado.Unitario` = `Material.Precio`,
`Total` = cantidad × unitario (calculado por AMSYS).

**Pedido:** `OrdenMantenimiento { Anio, Mes, Numero = NumeroOrden }`, `FechaPedido` = fecha del pedido, `Observacion` del modal.

## 4. Decisiones (2026-12-12)

- **D1** SolicitadoPor se elige en la OT: `ordentrabajo.osissolicitadopor`; copia `osis.usuario_solicitante` (sin `** NO USAR **`;
  códigos repetidos se muestran con todos sus nombres).
- **D2** `Equipo.Codigo` = `idMaqNivel` de `maquinasnivel`. **Verificar** coincidencias (hay `BC110` y `10BC110`). OT sin equipo
  o equipo sin nivel en OSIS → no se puede pedir.
- **D3** `Material.CodigoPersonalizado` = código OSIS. **Verificar** que esté lleno; si falta, no se pide y se dice qué material.
- **D4** Manual: botón «Pedir materiales a OSIS», se usa N veces.
- **D5** Sólo se piden **materiales ya cargados en la OT** de AMSYS (`OrdenTrabajoMaterial`). Para pedir otro, primero se agrega a la OT.
- **D6** Se puede pedir **una parte** de la cantidad. `Pendiente = OrdenTrabajoMaterial.Cantidad − Σ cantidades en pedidos que
  salieron de BORRADOR`.
- **D7** **Bloqueo de cabecera**: desde que la OT tiene su primera OT en OSIS (estado ≥ OT_CREADA), no se pueden cambiar en AMSYS
  los campos que viajan a OSIS: Descripción, Equipo, Prioridad, Centro de costo, Tipo de mantenimiento, SolicitadoPor, AprobadoPor y los 8
  `Osis*`. Se valida en el servidor (`OrdenTrabajoLogica.ActualizarAsync` / `OrdenTrabajoController.Validar`, y en la API móvil
  de editar) y en la UI se muestran deshabilitados con un aviso. Las fechas de la OT no se bloquean (la reprogramación
  sigue siendo libre); cada pedido envía las fechas vigentes al momento de pedir (§3).
  Además: no se puede **quitar** un material de la OT ni **bajar su cantidad** por debajo de lo ya pedido.
- **D8** Descripción de la OT de OSIS = `"{código AMSYS} - {descripción AMSYS}"`.
- **D9** **Aprobador**: campo adicional en la OT de AMSYS (`ordentrabajo.osisaprobadopor`), elegido con el mismo buscador que
  SolicitadoPor sobre la copia de `tusersol`. Opcional al guardar la OT, **obligatorio para pedir**, bloqueado desde la primera OT
  de OSIS (D7). Se envía en `crear`. **Confirmado por el usuario el 2026-12-12**: los códigos de aprobador corresponden a `tusersol`.

Por definir (menores): en qué estados de la OT se permite pedir (propuesta: no en `ANULADO` ni `CIERRE_TOTAL`) y qué pasa al
anular una OT con pedidos (propuesta: se permite, con aviso; en OSIS no se anula nada).

## 5. Datos

- `ordentrabajo.osissolicitadopor varchar(20) NULL` y `ordentrabajo.osisaprobadopor varchar(20) NULL`.
- `osis.pedido`: `id`, `ordentrabajo_id`, `correlativo` (1, 2, 3… por OT), `uuid`, `anio`, `mes`, `numero_orden`, `observacion`,
  `numero_pedido`, `estado_pedido_osis`, `url_pdf`, `guuid_pedido`, `omitidos` (jsonb), `cabecera` (jsonb con lo enviado), `estado` (BORRADOR / OT_CREADA / REPUESTOS_CARGADOS / PEDIDO_GENERADO), `mensaje_error`,
  `usuario_id`, `fecha_creacion`, `fecha_actualizacion`.
- `osis.pedido_item`: `id`, `pedido_id`, `ordentrabajomaterial_id`, `material_id`, `codigo_osis`, `cantidad`, `unitario`, `total`,
  `item_osis` (`00001`…).
- Copias: `osis.usuario_solicitante` (`tusersol`) y `osis.maquina_nivel` (`maquinasnivel`), en la sync diaria.

## 6. Fases

**Fase 1 (sin bloqueos)**
0. ~~Prueba en QA de `AprobadoPor` y pedido~~ — **hecha el 2026-12-12, OK** (`scripts/probar-aprobador-pedido.ps1`).
1. Copias de `tusersol` y `maquinasnivel`; campos `OsisSolicitadoPor` y `OsisAprobadoPor` en la OT (buscador).
2. `OsisCliente.EnviarAsync` (POST JSON); errores `{ message }` → `OsisException` con texto y código HTTP.
3. Tablas `osis.pedido` y `osis.pedido_item`; migración + script `legacy/portes/sql/akdrilling-Osis_Pedidos.sql`.
4. `OsisPedidoServicio`: validar → crear OT → crear-masivo → (pedido) con estados y reintento idempotente.
5. Bloqueos D7 (cabecera y materiales) en servidor y UI.
6. Web: botón y modal «Pedir materiales a OSIS»; sección «Pedidos OSIS» en Ver (cada pedido con `NumeroOrden`, estado, ítems,
   error, Reintentar); columnas Pedido/Pendiente en la lista de materiales de la OT.
7. Pruebas con `HttpMessageHandler` simulado y los fixtures de `legacy/integraciones/osis/fixtures/`.

**Fase 2**: ya no hace falta (el pedido entra en la fase 1). En la Ver de la OT, enlace «Ver PDF» del pedido (`url_pdf`).

**Fase 3**: servicios (endpoint pendiente), «Actualizar desde OSIS» (situación y cantidades atendidas con una sola llamada a
`mostrar-uuid`, que ya trae `Repuestos`), stock bajo demanda.

## 7. Fuera de alcance

Producción (sólo QA), modificar OT/ítems en OSIS, listar OT de OSIS, Aviso.

## 8. Implementación (2026-12-12, rama `akdrilling`, commit `164829b`, sin push)

**Hecho (sin tocar la BD; compila, 78 pruebas en verde + 1 omitida de PostgreSQL):**
- **Catálogos** `USUARIO_SOLICITANTE` (`tusersol`) y `MAQUINA_NIVEL` (`maquinasnivel`) sobre la copia genérica
  `osis.catalogo_valor` (no tablas propias: caben en código + descripción + `datos` jsonb). Habilitados por la migración.
  `OsisMapeador`: códigos repetidos juntan sus nombres con « / »; descripción con «NO USAR» → no seleccionable.
- **OT**: `OsisSolicitadoPor`, `OsisAprobadoPor` (`varchar(50)`), en `OrdenTrabajoOsis.Campos` con `Buscable = true`
  → validación, guardado, copia, lista, Excel y filtros salen solos. UI: select2 con AJAX a `OrdenTrabajo/BuscarOsis`
  (mín. 2 letras, 30 resultados) en `_CamposOsis.cshtml` y en los filtros de `Index.cshtml`.
- **Cliente**: `OsisCliente.EnviarAsync` (PascalCase sin nulos, `OpcionesEnvio`); **un solo intento** (reintentar un
  crear podría duplicar en OSIS); relogin único ante 401; sin respuesta → `OsisSinRespuestaException` («revise en OSIS»).
- **Datos**: `osis.pedido` (con `procesando_desde` para evitar envíos dobles) y `osis.pedido_item`. Migración
  `20261212224435_Osis_Pedidos`; script `legacy/portes/sql/akdrilling-Osis_Pedidos.sql` (idempotente, requiere `OsisAlmacen`).
- **Lógica** (`AMSYS.Logicas/Osis/`): `OsisPedidoReglas` (puras: validar, pendientes, cabecera, repuestos, D7),
  `OsisPedidoDtos` (cuerpos y lectura de respuestas), `OsisPedidoLogica` (`IOsisPedidoServicio`: `PedirAsync`,
  `ReintentarAsync`, `ListarAsync`, `PedidoPorMaterialAsync`, `ValidarEdicionAsync`). Reintentos seguros: antes de
  recargar repuestos o regenerar el pedido mira en OSIS si ya estaban (listar repuestos, `CantidadPedida`).
- **D7** conectado en `OrdenTrabajoController.ValidarOsisAsync` (Editar web).

**Hecho el 2026-12-13 (commit `ab0d6e4`, sin push; compila, 78 pruebas en verde; sin probar en navegador):**
- **Interfaz de pedido** en Ver: botón «Pedir materiales a OSIS» (si OSIS está disponible, la OT tiene materiales y no
  está ANULADO/CIERRE_TOTAL) → modal `_PedirOsis.cshtml` (código OSIS, En la OT / Ya pedido / Pendiente / A pedir,
  observación; filas sin código o sin pendiente deshabilitadas; confirmación con `helper.confirmar`). Acciones
  `PedirOsis` (GET modal, POST JSON) y `ReintentarPedidoOsis` (POST) con permiso de **Editar** (`FiltroAccion(Accion = "Editar")`);
  envían con `CancellationToken.None`. Validación fallida → 400 `{ errores }` sin registrar; pedido registrado → 200
  con `completo`, N.º OT/pedido y errores del paso detenido.
- **Pestaña «Pedidos OSIS»** en Ver (`_PedidosOsis.cshtml`): por pedido estado, fecha (Lima), OT de OSIS, pedido, estado
  en OSIS, observación, error, ítems, «Ver PDF» (sólo URL http/https) y «Reintentar» (aviso especial si está en
  BORRADOR: podría duplicar la OT en OSIS). Tras pedir o reintentar se recarga en la pestaña.

**Hecho el 2026-12-14 (commit `dde6204`, sin push; 80 pruebas OSIS en verde; sin probar en navegador):**
- **Fix**: `OsisPedidoRepositorio.GuardarAsync` no persistía nada (contexto NoTracking por defecto) → `AsTracking()`.
  El pedido de prueba del 2026-12-14 (OT OSIS `2026120008`) quedó en BORRADOR y se corrige a mano en la BD.
- **Pedir desde Ejecutar** (`Notificar.cshtml`): botón y pestaña «Pedidos OSIS»; tras pedir/reintentar sólo se
  vuelve a pedir la pestaña (GET `PedidosOsis`, permiso Ver o Notificar), sin recargar la página.
- **Permisos**: `FiltroAccion(Accion = "Editar,Notificar")` en `PedirOsis` y `ReintentarPedidoOsis` (alternativas por coma).
- **Precio unitario** por material en el modal (por defecto `Material.Precio`, editable) + total; llega como
  `OsisSolicitudItem.Precio` y se guarda en `pedido_item.unitario` → `CostoEstimado.Unitario` en `crear-masivo`.

**Falta:**
1. ~~Interfaz de pedido~~ y 2. ~~Sección «Pedidos OSIS»~~ — hechas (ver arriba). Pendiente opcional: columnas
   Pedido/Pendiente en las tablas de materiales de Ver (§6.6).
   Nuevo opcional: **columna «Stock OSIS»** en el modal con `almacenes/stock/consulta-paginado` (README §9), filtrando
   por el almacén de la OT y el código del material; antes verificar en QA que `Buscar` con el código exacto filtre
   sólo ese material (con filtros tarda ~13 s: cargar en segundo plano).
3. **D7 en la UI** (campos deshabilitados con aviso) y en la **API móvil** de editar (`Api/Controllers/OrdenTrabajoController`).
4. Aplicar `akdrilling-Osis_Pedidos.sql` en local, sincronizar `USUARIO_SOLICITANTE` y `MAQUINA_NIVEL`, probar en navegador.
5. Verificar en la BD (cuando el usuario autorice): `Equipo.Codigo` vs `maquinasnivel`, `Material.CodigoPersonalizado` lleno.

Riesgo conocido: si «crear OT» se corta sin respuesta, el reintento vuelve a crear (no hay cómo buscar la OT por un id
de AMSYS). El mensaje pide revisar en OSIS antes de reintentar. Mitigación posible: buscar en `listar-paginado` por
descripción `"{código AMSYS} - …"` antes de recrear.
