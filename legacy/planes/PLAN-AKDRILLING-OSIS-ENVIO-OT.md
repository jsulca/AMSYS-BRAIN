# Plan: enviar la orden de trabajo de AMSYS a OSIS (akdrilling)

> Creado el 2026-12-12. Rama legacy `akdrilling` (último commit `fb510bd`). **Sólo akdrilling.**
> Estado: **decisiones tomadas el 2026-12-12** (D1 = a, D2 = a, D3 = a, D4 = a); falta verificar D2 y D3 en la BD; sin implementar. Sigue a `PLAN-AKDRILLING-OSIS-CATALOGOS.md` y `PLAN-AKDRILLING-OSIS-OT-CAMPOS.md`.
> Referencia de la API: `legacy/integraciones/osis/README.md` (§ entre paréntesis abajo = sección de ese README).

## 1. Objetivo y flujo

Una OT de AMSYS con materiales (y servicios) genera una o más OT en OSIS; cada una termina en un pedido de material o en una
solicitud de servicio (§1, §2):

1. `POST mantto/orden-mantenimiento/crear` → guardar `Uuid` y `NumeroOrden` (§5.1).
2. `POST mantto/orden-mantenimiento-repuestos/crear-masivo` con los materiales (todo o nada; §6.3).
3. Registrar `AprobadoPor` — **bloqueado**: OSIS no ha dicho cómo (§13).
4. `POST compras/pedido-material/generar-desde-ot` — **bloqueado** por 3 (§7).
5. Servicios — **bloqueado**: OSIS no entregó el endpoint (§13).

Por eso el plan va en fases: la **fase 1** no depende de OSIS (pasos 1 y 2 + todo lo que los rodea).

## 2. Hallazgos en el repo (rama `akdrilling`, 2026-12-12)

- `OsisCliente` (`AMSYS.Logicas/Osis/OsisCliente.cs`) sólo tiene `ObtenerAsync` (GET): login `flag: 0`, token cacheado
  (`OsisTokenCache`), `Authorization` sin `Bearer`, reintentos ante timeout/5xx, relogin único ante 401. Falta POST/PUT y leer
  `{ "message" }` de los 400/404.
- OT (`ordentrabajo`): ya tiene `PrioridadId`, `TipoMantenimientoId`, `CentroCostoId` (alimentados desde OSIS por la sync, con
  `codigo`) y 8 códigos OSIS opcionales (`OsisClaseOt`, `OsisCausaFalla`, …, `OsisAlmacen`) en `OrdenTrabajoOsis.Campos`.
- Materiales de la OT: `OrdenTrabajoMaterial` (`MaterialId`, `Cantidad`, `SeccionId`). `Material` tiene `CodigoPersonalizado`,
  `Descripcion`, `Precio`, `NroParte`, `UnidadMedidaId`. Servicios: `ProgramacionServicio` → `Servicio` (`CodigoPersonalizado`).
- Estados OT: `EMITIDO`, `CIERRE_TECNICO`, `CIERRE_TOTAL`, `ANULADO`.
- `tusersol` (5.272) y `maquinasnivel` (216) **no se copian** todavía (quedaron fuera de `PLAN-AKDRILLING-OSIS-CATALOGOS.md`).

## 3. Correspondencia de campos (OT de OSIS ← AMSYS)

| OSIS (obligatorio) | De dónde sale en AMSYS | Estado |
|---|---|---|
| IdCia, Anio, Mes, FechaEmision | `Osis:IdCia`; fecha de envío (o `Registro` de la OT) | Resuelto |
| Descripcion | `OrdenTrabajo.Descripcion` | Resuelto |
| Prioridad | `Prioridad.Codigo` | Resuelto (ya alimentado por la sync) |
| CentroCosto | `CentroCosto` (código) | Resuelto |
| CausaFalla | `OsisCausaFalla` | Hoy opcional → obligatorio al enviar |
| Almacen | `OsisAlmacen` | Hoy opcional → obligatorio al enviar |
| FechaInicioEstimada / FechaInicioReal | `InicioProgramado` / `InicioEjecutado` (¿o `InicioProgramado` en ambas si aún no inicia?) | Por decidir (menor) |
| **SolicitadoPor** | `OsisSolicitadoPor` nuevo en la OT, elegido con buscador sobre la copia local de `tusersol` | D1 = a |
| **NivelMaquina** | `Equipo.Codigo` del equipo de la OT (validado contra la copia local de `maquinasnivel`) | D2 = a |
| Opcionales (TipoMantenimiento, ClaseOrden, NaturalezaFalla, EquipoTrabajo, GrupoPlaneamiento, ClasificacionNivel, Ubicacion, Observacion) | `TipoMantenimiento.Codigo` y los `Osis*` de la OT | Resuelto |

Repuesto: `Material.CodigoPersonalizado` (D3 = a), `CantidadSolicitada` = `Cantidad`, `Descripcion` = `Material.Descripcion`,
`NumeroParte` = `NroParte`, `CostoEstimado.Unitario` = `Material.Precio`, `Total` calculado por AMSYS.

## 4. Decisiones abiertas

- **D1 — SolicitadoPor** (código de `tusersol`): a) campo en la OT con buscador sobre una copia local de `tusersol`;
  b) código OSIS fijo por usuario/empleado de AMSYS; c) el usuario técnico.
- **D2 — NivelMaquina** (`idMaqNivel` de `maquinasnivel`): a) `Equipo.Codigo` de AMSYS = código OSIS (verificar en la BD);
  b) columna de correspondencia en `equipo`; c) se elige en la OT.
- **D3 — Código OSIS del material**: a) `Material.CodigoPersonalizado`; b) columna nueva `material.codigoosis`, enlazada con
  la búsqueda en línea de OSIS (§8).
- **D4 — Cuándo se envía**: a) botón «Enviar a OSIS» en la OT (manual, reintentable); b) automático al guardar/liberar.

### Decisiones tomadas (2026-12-12)

- **D1 = a**: SolicitadoPor se elige en la OT. Columna `ordentrabajo.osissolicitadopor varchar(20)`; copia local `osis.usuario_solicitante`
  (sin los `** NO USAR **`; con códigos repetidos se muestran todos los nombres con el código). Obligatorio sólo al enviar.
- **D2 = a**: `Equipo.Codigo` = `idMaqNivel`. **Verificar antes de implementar** cuántos equipos de akdrilling coinciden con
  `maquinasnivel` (ojo: hay niveles con y sin prefijo `10`, p. ej. `BC110` y `10BC110`). OT sin equipo, o equipo sin nivel en OSIS
  → no se puede enviar (mensaje claro).
- **D3 = a**: `Material.CodigoPersonalizado` es el código OSIS. **Verificar** que los materiales de akdrilling lo tengan lleno; si
  falta, no se envía y se indica qué material. OSIS igual lo valida (`Ítem N: Material X no existe…`).
- **D4 = a**: botón «Enviar a OSIS» en la OT (sólo empresa `Osis:EmpresaId`), con estado, error de OSIS y reintento.

## 5. Fases

**Fase 1 (sin bloqueos)**
1. Copias locales `osis.usuario_solicitante` (`tusersol`, excluir `** NO USAR **`, códigos repetidos) y `osis.maquina_nivel`
   (`maquinasnivel`, con sus referencias) en la sync diaria. Según D1/D2.
2. `OsisCliente`: `EnviarAsync` (POST/PUT JSON), errores `{ message }` → `OsisException` con el texto de OSIS y el código HTTP.
3. Tablas `osis.ot_documento` (OT AMSYS → OT OSIS: tipo MATERIAL/SERVICIO, `uuid`, `anio`, `mes`, `numero_orden`,
   `estado_envio`, `mensaje_error`, fechas) y `osis.ot_documento_item` (ítem OSIS, material, cantidad, unitario, total).
4. Servicio `OsisOrdenTrabajoServicio`: validar contra catálogos → crear OT → crear-masivo → guardar relación. Idempotente: si ya
   tiene `NumeroOrden`, no vuelve a crear la OT (sólo reintenta lo que falló). DTO único de OT y de ítem (§11.5).
5. Web: acción según D4 y pestaña/sección «OSIS» en Ver con estado, `NumeroOrden`, ítems y último error.
6. Pruebas con `HttpMessageHandler` simulado y los fixtures de `legacy/integraciones/osis/fixtures/` (crear_ok, 400, masivo con error).

**Fase 2 (cuando OSIS responda)**: `AprobadoPor`, `generar-desde-ot`, modificar OT/ítems (calcular `Total`), quitar repuestos.

**Fase 3**: servicios (solicitud de servicio), materiales nuevos desde la búsqueda de OSIS, stock bajo demanda.

## 6. Fuera de alcance

Producción (sólo QA), listar OT de OSIS, API móvil, Aviso.
