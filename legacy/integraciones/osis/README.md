# Integración AMSYS ↔ OSIS

> **Solo rama `akdrilling`.** Copiado al cerebro el 2026-12-12 desde `integracion-osis.zip` del usuario. Diferencia con el original: falta `fixtures/tablas/tusersol.json` (5.272 nombres de personas; volver a descargarlo con `scripts/probar-tablas-osis.ps1` si hace falta).

Referencia técnica para implementar en AMSYS la integración con las APIs de OSIS (ERP de AKD). Reúne lo que entregó OSIS (correos y colección Postman del 12/12/2026) y lo **verificado con pruebas reales en QA** entre el 02 y el 12/12/2026.

> Convención del documento: **Verificado** = probado en QA con respuesta real. **Por confirmar** = deducido o pendiente de respuesta de OSIS (ver [Pendientes con OSIS](#13-pendientes-con-osis)).

## Contenido de esta carpeta

| Ruta | Qué es |
| --- | --- |
| `README.md` | Este documento: referencia completa de la integración |
| `PROMPT_SYNC_CATALOGOS.md` | Prompt para un agente de código: sincronización diaria de catálogos de OSIS en PostgreSQL |
| `postman/AKD-Amsys.postman_collection.json` | Colección de OSIS (versión 12/12/2026). Variables: `urlakd`, `usuario`, `password`, `token` |
| `postman/AKD-Amsys.postman_collection.2026-12-18.json` | Colección de OSIS (versión 18/12/2026, **vigente**). Cambios en [§16](#16-cambios-de-la-colección-del-18122026). El PDF en base64 del ejemplo de solicitud de servicio está recortado |
| `scripts/probar-tablas-osis.ps1` | Prueba login + 14 tablas maestras y guarda respuestas |
| `scripts/probar-apis-osis-v2.ps1` | Prueba OT, repuestos, pedido, materiales y stock (19 pruebas) |
| `scripts/probar-aprobador-pedido.ps1` | (2026-12-12) Prueba 1 del plan de pedidos: crea una OT con `AprobadoPor`, le carga 2 repuestos y genera el pedido |
| `fixtures/` | Respuestas reales de QA para pruebas unitarias / mocks (ver [§14](#14-fixtures)) |

Ningún archivo contiene la clave ni tokens válidos.

---

## 1. Contexto

- **AMSYS** gestiona las órdenes de trabajo (OT) de mantenimiento y crea/monitorea los documentos en OSIS, porque OSIS maneja un formato distinto.
- **Infraestructura de AMSYS:** PostgreSQL, en un VPS con Windows Server.
- **Relación de OT:** una OT de AMSYS puede tener materiales y servicios, y genera **una o más OT en OSIS**: cada OT de OSIS se convierte en un pedido de materiales o en una solicitud de servicio.
- OSIS define request/response de sus servicios; AMSYS indica los campos que necesita.
- Por ahora **solo se usa QA**. No hay restricciones de red (IP/VPN).
- La compañía de AMSYS es siempre **`IdCia = "01"`**.

## 2. Flujo de integración (verificado salvo donde se indica)

```
OT en AMSYS (materiales + servicios)
   │
   ├─► 1. POST mantto/orden-mantenimiento/crear              → Uuid + NumeroOrden (OSIS los genera)
   ├─► 2. POST mantto/orden-mantenimiento-repuestos/crear-masivo  → ítems 00001, 00002, ...
   │      (AprobadoPor se envía en el paso 1: verificado 2026-12-12)
   └─► 4. POST compras/pedido-material/generar-desde-ot      → pedido de material (exige OT aprobada)

Servicios: endpoint de solicitud de servicio AÚN NO ENTREGADO por OSIS.
```

Reglas que condicionan el flujo:

- **Sin `AprobadoPor`, la OT no se puede modificar ni generar pedido** (400 en ambos). **Se resuelve enviándolo al crear** (verificado 2026-12-12, `fixtures/pedido/`).
- **No se pueden quitar repuestos** de una OT de OSIS: `Activo: false` se ignora y no hay endpoint de eliminación.
- AMSYS debe guardar el `Uuid` y el `NumeroOrden` devueltos y la relación OT AMSYS → OT(s) OSIS.

## 3. Ambiente y autenticación

| Dato | Valor |
| --- | --- |
| URL base QA | `https://apiqas.akdsysnet.com/api/` (rutas de este documento son relativas a ella) |
| Usuario técnico QA | `amsysqas` (la clave va en configuración segura, nunca en el repositorio) |
| Producción | Fuera de alcance por ahora |

### Login — `POST usuario/verifica` (verificado)

```json
{ "usuario": "amsysqas", "clave": "<clave>", "flag": 0 }
```

| flag | Respuesta |
| --- | --- |
| `0` (**usar este**) | `{ "token": "<JWT>" }` |
| `1` | `{ "token": "<JWT>", "user": { "idUser": 4201, "desUser": "...", "emaAdi": "...", "usuOsis": "", "idioma": "ES", "idRol": 3 } }` |

- Error de credenciales: `{ "message": "Credenciales Incorrectas" }` (código HTTP por confirmar). Detectar éxito por presencia de `token`.
- Token: JWT HS256, **vigencia 30 días** (`exp` = `iat` + 30 días). Claims: `idUser`, `desUser`, `codUser`, `usuOsis`, `emaAdi`, `idRol`, `iat`, `exp`.
- **No hay endpoint de refresh**: renovar = volver a llamar al login (antes de `exp` o ante 401, reintentando una sola vez).
- Envío del token: cabecera **`Authorization: <token>` tal cual, sin `Bearer`** (verificado). La cookie `connect.sid` que muestra Postman no hace falta (por confirmar).

## 4. Convenciones generales (verificado)

- **Errores:** siempre `{ "message": "<texto>" }`. 400 = validación (un solo mensaje, el primer problema); 404 = recurso inexistente en Mostrar; 401 esperado con token inválido.
  - Excepción: generar pedido con OT inexistente devuelve **400** (no 404).
- **Éxito:** crear repuesto(s) → **201**; modificar repuesto → **200**; consultas → **200**.
- **Códigos siempre como texto:** ceros a la izquierda (`001`, `00002915`, ítem `00006`) y alfanuméricos (`R003`, `S0000001`, `10AT1STBD02`). Nunca convertir a número.
- **Fechas de negocio:** `YYYY-MM-DD`, **sin hora** (OSIS no acepta hora). En .NET: `ToString("yyyy-MM-dd")`.
- **`FechaModificacion`:** formato inconsistente: con `Z` en crear/mostrar/repuestos (`2026-12-05T15:42:38.867Z`) y sin zona en Listar OT (`2026-06-01T16:08:37`). Parsear de forma tolerante.
- **Casing:** OT, repuestos, materiales y stock en **PascalCase** (`Codigo`, `Descripcion`); tablas maestras en **camelCase** (`idTprioridad`, `descriTprioridadES`).
- **Referencias vacías:** en OT llegan como `{ "Codigo": null, "Descripcion": "" }`; en `maquinasnivel` como `{ "codigo": "", "descri": "" }`.
- **Textos sucios:** `ComentarioCierre`/`Observacion` pueden traer `\u0000`, caracteres de control, tabuladores y `\r\n`. Sanear antes de mostrar.
- **OSIS valida poco los códigos de la OT:** aceptó `CentroCosto` `100100` (no está en `centrocosto/01`) y hay OT con `SolicitadoPor` `JPEREZ` (no está en `tusersol`). **AMSYS debe validar contra los catálogos antes de enviar.** Excepción: el **material de los repuestos sí se valida** contra el maestro.
- **Paginados** (`listar-paginado`, `consulta-paginado`): sobre `{ "TotalRegistros", "Pagina", "RegistrosPagina", "Registros": [...] }`; ruta `.../{pagina}/{registros}`.

## 5. Órdenes de mantenimiento (OT)

| Servicio | Método y ruta | Estado |
| --- | --- | --- |
| Crear | `POST mantto/orden-mantenimiento/crear` | Verificado |
| Mostrar | `GET mantto/orden-mantenimiento/mostrar/{idCia}/{anio}/{mes}/{numeroOrden}` | Verificado |
| Mostrar por Id Web | `GET mantto/orden-mantenimiento/mostrar-uuid/{uuid}` | Verificado |
| Listar paginado | `GET mantto/orden-mantenimiento/listar-paginado/{idCia}/{pagina}/{registros}?worden=DESC&worderby=NumeroOrde&anio=2026` | Verificado (AMSYS no lo usará por ahora) |
| Modificar | `PUT mantto/orden-mantenimiento/modificar` | Probado: exige `AprobadoPor` |

### 5.1 Crear OT

OSIS genera `NumeroOrden` = `AAAAMM` + correlativo de 4 dígitos (p. ej. `2026120004`). Si se omite `UsuarioModificacion`, usa el usuario del token.

**Obligatorios**

| Campo | Formato | Catálogo |
| --- | --- | --- |
| IdCia | `"01"` | — |
| Anio | `"2026"` | — |
| Mes | `"01"`–`"12"` | — |
| FechaEmision | `YYYY-MM-DD` | — |
| Descripcion | texto | — |
| SolicitadoPor | `{ "Codigo": "..." }` o el código directo | `tusersol` |
| NivelMaquina | `{ "Codigo": "..." }` (debe existir en NIVEL_MAQUINA_NMQ) | `maquinasnivel/{idCia}` → `idMaqNivel` |
| CentroCosto | `{ "Codigo": "..." }` | `centrocosto/{idCia}` |
| Prioridad | `{ "Codigo": "..." }` | `tprioridad` |
| CausaFalla | `{ "Codigo": "..." }` | `tcaufalla` |
| Almacen | `{ "Codigo": "..." }` (lo elige el usuario; no hay valor por defecto) | `talmacen/{idCia}` |
| FechaInicioEstimada | `YYYY-MM-DD` | — |
| FechaInicioReal | `YYYY-MM-DD` | — |

**Opcionales** (si se envían, el código debe existir en su catálogo)

| Campo | Catálogo |
| --- | --- |
| TipoMantenimiento | `tipomantto` |
| ClaseOrden | `tclaseot` |
| NaturalezaFalla | `tnatfalla` |
| EquipoTrabajo | `tequipotrab` |
| GrupoPlaneamiento | `tgrupoplan` |
| ClasificacionNivel | `tclasnivel` |
| Ubicacion | `tubicacion/{idCia}` |
| Observacion | texto |
| CostoEstimado / CostoReal | `{ ManoObra, OtraManoObra, Materiales, Terceros, Otros, Varios, Total }` numéricos |
| UsuarioModificacion | código de usuario |
| **AprobadoPor** | `tusersol/{idCia}?VerAprobadores=true`. `{ "Codigo": "00001121" }`. **Verificado 2026-12-12**: crear lo guarda y vuelve con su nombre. No está en la colección de OSIS, pero sin él no se genera el pedido |
| **EsOverhaul** | Booleano. Las respuestas de OT ya lo traen (`false` en los fixtures). AMSYS lo envía siempre al crear, desde el check «Es overhaul» de Datos OSIS de la OT (`ordentrabajo.osisesoverhaul`), y no se puede cambiar una vez creada la OT en OSIS. **Sin probar** con `true` (2026-12-18) |
| **Moneda** | Código de `sistema/moneda/listar` (§10), p. ej. `{ "Codigo": "SO" }` (soles) o `{ "Codigo": "DO" }` (dólares); OSIS también muestra `Descripcion` (p. ej. `"USD"`), pero basta el código (indicado por el usuario el 2026-12-21). AMSYS lo envía siempre al crear, desde el select «Moneda» de Datos OSIS (`ordentrabajo.osismoneda`, soles por defecto), y no se puede cambiar una vez creada la OT en OSIS. Desde el 2026-12-27 se elige y valida contra el catálogo `MONEDA` (antes era una lista fija). Sólo se ha probado crear OT en `SO` y `DO` |
| **Horometro** | Número. Las respuestas de OT lo traen (`0` si no se envía). Desde el 2026-12-30 AMSYS lo envía al crear, desde la foto de contadores de la OT (`ordentrabajocontador`): el contador del equipo cuya unidad son horas (H, HR, HRS, HORA(S), HORÓMETRO); si hay varios, el de tiempo de operación; si no hay, no se envía. Se redondea a 2 decimales, sin ceros finales (`4880`, `400.5`). **Sin probar en QA**: en los fixtures sólo hay enteros, falta confirmar que acepte decimales |

Ejemplo de body:

```json
{
  "IdCia": "01", "Anio": "2026", "Mes": "12", "FechaEmision": "2026-12-04",
  "NivelMaquina": { "Codigo": "10AKD05" },
  "CentroCosto": { "Codigo": "100100" },
  "Descripcion": "Cambio de filtro de aire",
  "Prioridad": { "Codigo": "001" },
  "SolicitadoPor": { "Codigo": "00002915" },
  "FechaInicioEstimada": "2026-12-05", "FechaInicioReal": "2026-12-05",
  "CausaFalla": { "Codigo": "001" },
  "Almacen": { "Codigo": "0001" },
  "TipoMantenimiento": { "Codigo": "001" }, "ClaseOrden": { "Codigo": "001" },
  "NaturalezaFalla": { "Codigo": "001" }, "EquipoTrabajo": { "Codigo": "001" },
  "GrupoPlaneamiento": { "Codigo": "001" }, "ClasificacionNivel": { "Codigo": "001" },
  "Ubicacion": { "Codigo": "033" }
}
```

**Response (verificado):** la OT completa (`fixtures/ot/crear_ok.json`). Campos clave:

| Campo(s) | Uso en AMSYS |
| --- | --- |
| `Uuid` | Guardar: identificador web para `mostrar-uuid` |
| `NumeroOrden` (+ `Anio`, `Mes`) | Guardar: clave para mostrar, modificar, repuestos y pedido |
| `Situacion` | Estado; `"1"` al crear (catálogo por confirmar) |
| Objetos `{Codigo, Descripcion}` | Cada código vuelve con su descripción; descripción vacía = código inexistente en el catálogo |
| `Moneda`, `CodigoTipoCompra` | Los asigna OSIS (`DO`/USD o `SO`/PEN; `"1"`, `"4"`); no se envían |
| `AprobadoPor`, `CompletadoPor`, `CerradoPor` | Vacíos al crear (`Codigo: null`) |
| `FechaRequerida` | No se envía; en la prueba quedó igual a `FechaInicioEstimada` |
| `UsuarioModificacion`, `FechaModificacion` | Usuario del token y marca de tiempo |

**Error (verificado):** HTTP 400 `{ "message": "Falta SolicitadoPor (Usuario Solicitante)" }`.

### 5.2 Mostrar OT / Mostrar por Id Web (verificado)

- Devuelven el mismo objeto que Crear → **un solo DTO** para crear, mostrar y cada elemento del listado.
- **Nuevo (visto el 2026-12-12):** Mostrar por Id Web agrega `Repuestos: [...]` (ítems como en §6.1). Sirve para refrescar la OT y sus cantidades en una sola llamada.
- **Cambio (visto el 2026-12-18, `fixtures/pedido/09-ot-mostrar-uuid-con-pedidos.json`):** en Mostrar por Id Web, cada ítem de `Repuestos` trae además la trazabilidad del pedido:

  ```json
  "Pedidos": [
    { "Pedido": "2026120004", "Cantidad": 1, "CantidadAprobada": 0, "CantidadOrdenCompra": 0, "CantidadAtendida": 0, "OrdenesCompra": [] }
  ],
  "Kardex": []
  ```

  | Campo | Notas |
  | --- | --- |
  | `Pedidos[]` | Pedidos de material donde entró el ítem (`Pedido` = `NumeroPedido`). Vacío o ausente si aún no se pidió (por confirmar) |
  | `Cantidad` / `CantidadAprobada` / `CantidadOrdenCompra` / `CantidadAtendida` | Avance del pedido: pedido → aprobado → en OC → atendido. Recién generado el pedido, todo en 0 salvo `Cantidad` |
  | `OrdenesCompra[]` | OC derivadas del pedido. Estructura de sus elementos aún no vista |
  | `Kardex[]` | Movimientos de almacén del ítem (salidas a la OT). Estructura de sus elementos aún no vista |

  Con esto, una sola llamada a `mostrar-uuid` basta para mostrar en AMSYS el estado de cada repuesto (pedido, aprobado, comprado, entregado). Hoy AMSYS no llama a este servicio: sólo guarda el `Uuid`.
- **Cambio (verificado en QA el 2026-12-27):** cada ítem, en `mostrar-uuid` y en el listado de repuestos, trae `"SolicitudServicio": { "Numero": "2026120012", "OrdenesCompra": [] }`. En los materiales `Numero` es `null`. **El listado de repuestos ya no trae `NroSolServicio`** (AMSYS lee el nuevo y, si falta, el anterior). No hay cantidades aprobadas ni atendidas de servicios. `OrdenesCompra[]` aún no se ha visto con datos.
- Si no se envía `Ubicacion`, vuelve `{ "Codigo": "000", "Descripcion": "" }`. OSIS completa `ClasificacionNivel` desde el nivel de máquina aunque no se envíe. Tras el pedido, `CostoEstimado.Materiales` = suma de los `Total` de los repuestos.
- OT inexistente → HTTP **404**:
  - `{ "message": "No se encontró la Orden de Mantenimiento 2026120054" }`
  - `{ "message": "No se encontró la Orden de Mantenimiento con uuid 9c59e63d-..." }`

### 5.3 Listar OT paginado (verificado, no se usará)

Parámetros: `{idCia}/{pagina}/{registros}`; query `worden` (`ASC`/`DESC`), `worderby` (`NumeroOrde` en el ejemplo), `anio`. Respuesta: sobre paginado (922 OT en 2026) con el objeto OT completo, ordenado por `NumeroOrden` descendente.

### 5.4 Modificar OT (probado)

`PUT mantto/orden-mantenimiento/modificar`: mismo body que Crear + `NumeroOrden` (+ opcional `Observacion`, `CostoEstimado`).

- **Verificado:** sin `AprobadoPor` responde 400 `{ "message": "Falta AprobadoPor (Aprobador)" }`. El body de Postman no lo incluye.
- En OT reales, `AprobadoPor` es un usuario como `00001121`. Formato probable `{ "Codigo": "..." }` (por confirmar).
- Response exitosa: aún no obtenida.

## 6. Repuestos de OT

Materiales cargados a una OT. Todos identifican la OT con `IdCia`, `Anio`, `Mes`, `NumeroOrden`.

| Servicio | Método y ruta | Estado |
| --- | --- | --- |
| Listar | `GET mantto/orden-mantenimiento-repuestos/listar/{idCia}/{anio}/{mes}/{numeroOrden}` | Verificado |
| Mostrar ítem | `GET mantto/orden-mantenimiento-repuestos/mostrar/{idCia}/{anio}/{mes}/{numeroOrden}/{item}` | Verificado |
| Crear ítem | `POST mantto/orden-mantenimiento-repuestos/crear` | Verificado (201) |
| Crear masivo | `POST mantto/orden-mantenimiento-repuestos/crear-masivo` | Verificado (201) |
| Modificar ítem | `PUT mantto/orden-mantenimiento-repuestos/modificar` | Verificado (200) |

### 6.1 Objeto ítem (respuesta de listar, mostrar, crear y modificar)

```json
{
  "IdCia": "01", "Anio": "2026", "Mes": "12", "NumeroOrden": "2026120004",
  "Item": "00003",
  "Material": { "Codigo": "21001519", "Descripcion": "LLAVE TORX JGOx8PZS T9-T40 STANLEY", "UnidadMedida": "SET" },
  "Descripcion": "LLAVE TORX JGOx8PZS T9-T40 STANLEY",
  "NumeroParte": "",
  "DescripcionAdicional": "Prueba crear AMSYS",
  "CantidadSolicitada": 2,
  "CantidadAtendida": null,
  "CantidadPedida": 0,
  "CantidadSolicitadaRequerimiento": null,
  "CantidadReservada": 0,
  "CantidadValorizada": null,
  "NroSolServicio": null,
  "CostoEstimado": { "Unitario": 9.78, "Total": 19.56 },
  "CostoReal": { "Unitario": 0, "Total": 0 },
  "Activo": true,
  "UsuarioModificacion": "amsysqas",
  "FechaModificacion": "2026-12-12T10:44:21.413Z"
}
```

| Campo | Notas |
| --- | --- |
| Item | Texto de 5 dígitos; lo asigna OSIS en secuencia por OT, desde `00001` |
| Material | Datos del maestro; aquí viene la unidad de medida |
| Descripcion | Texto libre del ítem; puede diferir del maestro |
| NumeroParte | `""` o `null` (enviado `""` puede volver `null`) |
| CantidadSolicitada / Pedida / Atendida / Reservada | Pedida empieza en 0; Atendida `null` hasta que almacén entrega |
| NroSolServicio (hasta 2026-12-21; ahora `SolicitudServicio.Numero`, ver §5.2) | Nº de solicitud de servicio (sugiere que los servicios también van como ítems; por confirmar) |
| CostoEstimado | Ver reglas de `Total` abajo |
| Activo | Siempre `true` en las pruebas |

### 6.2 Crear ítem

```json
{
  "IdCia": "01", "Anio": "2026", "Mes": "12", "NumeroOrden": "2026120004",
  "Material": { "Codigo": "21001519" },
  "CantidadSolicitada": 2,
  "Descripcion": "LLAVE TORX JGOx8PZS T9-T40 STANLEY",
  "NumeroParte": "",
  "DescripcionAdicional": "Comentario libre",
  "CostoEstimado": { "Unitario": 9.78 }
}
```

- 201 con el ítem creado. No se envía `Item`.
- **Al crear, OSIS calcula `Total`** (2 × 9.78 → 19.56).

### 6.3 Crear masivo (recomendado para AMSYS)

Mismo contenido por ítem dentro de `Items: [...]` bajo una sola OT.

- 201 con **arreglo** de ítems creados.
- **Todo o nada (verificado):** con un material inválido responde 400 `{ "message": "Ítem 2: Material XXXXX no existe en el maestro de productos" }` y **no graba ningún ítem**. El mensaje indica la posición (1-based) del ítem que falló.

### 6.4 Modificar ítem

Body = ítem con `Item`, `Material` (`Codigo`, `Descripcion`, `UnidadMedida`), `Descripcion`, `NumeroParte`, `DescripcionAdicional`, `CantidadSolicitada`, `CostoEstimado` (`Unitario`, `Total`), `Activo`.

- 200 con el ítem actualizado.
- **Al modificar, OSIS guarda el `Total` enviado, sin recalcular** (cantidad 3 × 9.78 con Total 19.56 → quedó 19.56). **AMSYS siempre debe calcular `Total = CantidadSolicitada × Unitario`** y enviarlo.
- **`Activo: false` se ignora** (devuelve 200 pero sigue activo). No hay endpoint de eliminación → hoy no se puede quitar un repuesto (pendiente con OSIS).

### 6.5 Mostrar ítem inexistente

404 `{ "message": "No se encontró el ítem 99999 de la orden 2017100067" }`.

## 7. Pedido de material desde OT

`POST compras/pedido-material/generar-desde-ot` (módulo `compras`).

```json
{
  "IdCia": "01",
  "OrdenMantenimiento": { "Anio": "2026", "Mes": "12", "Numero": "2026120004" },
  "FechaPedido": "2026-12-12",
  "Observacion": "Repuestos para mantenimiento del equipo"
}
```

- **Ojo:** el número de OT va en `OrdenMantenimiento.Numero` (no `NumeroOrden`).
- **Verificado:** OT sin aprobador → 400 `{ "message": "La Orden 2026120004 no tiene aprobador (AprobadoPor): regístrelo en la Orden de Mantenimiento" }`.
- **Verificado:** OT inexistente → **400** `{ "message": "No existe la Orden de Mantenimiento 2026129999" }`.
- **Verificado 2026-12-12** (OT `2026120007` con `AprobadoPor`, `fixtures/pedido/06-pedido-generar.json`): **201** con

```json
{
  "Pedido": {
    "IdCia": "01", "NumeroPedido": "2026120002", "Anio": "2026", "Mes": "12", "FechaPedido": "2026-12-12",
    "Estado": { "Codigo": "1", "Descripcion": "Registrado" },
    "TipoDocumentoReferencia": "OTM", "NumeroDocumentoReferencia": "2026120007",
    "OrdenMantenimiento": { "Anio": "2026", "Mes": "12", "Numero": "2026120007" },
    "Almacen": { ... }, "CentroCosto": { ... }, "Solicitante": { ... }, "Aprobador": { ... }, "EstadoAprobacion": null,
    "Web": { "Guuid": "fdc53fc0-..." },
    "UrlPdf": "https://apiqas.akdsysnet.com/public/material-request/<Guuid>?v2=1",
    "Items": [ { "Linea": "001", "Producto": { "Codigo", "Descripcion", "UnidadMedida" }, "CantidadSolicitada": 2,
                 "CantidadAprobada": 0, "CantidadAtendidaStock": 0, "CantidadComprada": 0, "PrecioUnitario": 0,
                 "Estado": "1", "Aprobacion": { "Codigo": 0, "Descripcion": "Pendiente" }, ... } ]
  },
  "Omitidos": []
}
```

- Toma **todos** los repuestos de la OT (2 de 2). Después, en cada repuesto `CantidadPedida` = `CantidadSolicitada`. `Situacion` de la OT no cambia (`"1"`).
- AMSYS debe guardar `NumeroPedido`, `Estado`, `Web.Guuid` y `UrlPdf` (PDF público del pedido).
- `Omitidos`: probablemente ítems que no entraron (p. ej. ya pedidos). Por confirmar; AMSYS lo mostrará si no viene vacío.
- **Inconsistencias a reportar a OSIS:** `Pedido.Aprobador.Descripcion` muestra el nombre del **solicitante** (código `00001121` con nombre de `00002915`). `Items[].PrecioUnitario` = 0 aunque el repuesto tiene unitario 9.78. `CentroCosto.Descripcion` llega vacía.

### 7.1 Solicitud de servicio desde OT (nuevo en la colección del 18/12/2026, probado en QA el 18/12)

`POST mantto/orden-mantenimiento/generar-solicitud-servicio` (módulo `mantto`, a diferencia del pedido, que va en `compras`).

```json
{
  "IdCia": "01",
  "Anio": "2026",
  "Mes": "05",
  "NumeroOrden": "2026050156",
  "Proveedor": { "Codigo": "20522747298" },
  "Items": [ "00001" ],
  "Archivo": { "Nombre": "AKD_Guia_T023000014.pdf", "Base64": "JVBERi0xLjQK..." }
}
```

- La OT se identifica con `Anio`/`Mes`/`NumeroOrden` planos (en el pedido de material es `OrdenMantenimiento.Numero`).
- `Items`: lista de **números de ítem** de repuestos de la OT (`"00001"`), no objetos. Esto responde en parte al pendiente de §13: los servicios (`S...`) se cargan primero como repuestos de la OT y luego se piden por ítem (por confirmar con una prueba; probablemente después llenen `NroSolServicio`).
- `Proveedor.Codigo`: el RUC del proveedor (11 dígitos). Se busca con `contabilidad/proveedor/listar-paginado` (§8.2). A diferencia del pedido de material, la solicitud de servicio **exige elegir proveedor**.
- `Archivo`: un adjunto (PDF en base64 con nombre). **No es obligatorio** (verificado en QA el 2026-12-21: la solicitud se genera sin él). Por confirmar qué tamaño máximo acepta y si admite otros formatos.
- Códigos de error y si exige `AprobadoPor` en la OT: **por confirmar** (la colección no trae ejemplo).
- **Response (verificado en QA el 2026-12-18, OT `2026120018`, solicitud `2026120011`):** HTTP exitoso con los ítems de la OT y la lista de solicitudes generadas. El número está en `SolicitudesServicio[]` y en cada `Items[].NroSolServicio` (se confirma que OSIS lo llena). No trae `UrlPdf`. Ejemplo completo en `fixtures/pedido/10-solicitud-servicio-respuesta.json`.

  ```json
  { "Items": [ { "Item": "00001", "NumeroOrden": "2026120018", "NroSolServicio": "2026120011",
                 "Material": { "Codigo": "S0000096", "Descripcion": "Tercerización de Personal - Opex", "UnidadMedida": "UND" },
                 "CostoEstimado": { "Total": 1500, "Unitario": 1500 }, "CantidadPedida": 0, "CantidadSolicitada": 1, ... } ],
    "SolicitudesServicio": [ "2026120011" ] }
  ```

- En el ítem, `CantidadPedida` sigue en 0 tras la solicitud (a diferencia del pedido de material).
- **Errores (verificado en QA el 2026-12-21):** 400 con `message`. Si falta un dato obligatorio: `Falta NumeroOrden (Número de Orden de Mantenimiento)`. Si un ítem ya tiene solicitud: `El ítem 00001 ya tiene una Solicitud de Servicio (2026120008)`: **un ítem admite una sola solicitud**. AMSYS, ante ese error o en un reintento, lee los `NroSolServicio` de los repuestos de la OT y los guarda como número de la solicitud en vez de quedar en error (commit `5c522ca`).

## 8. Maestro de materiales y servicios

> La colección del 18/12/2026 ya no incluye `listar-paginado` de materiales ni el stock (§9). Se asume que siguen funcionando; AMSYS hoy no los llama.

`GET compras/material/listar-paginado/{idCia}/{pagina}/{registros}` — query opcional `Buscar`, `OrdenarPor` (`Descripcion`), `SoloServicios` (`true`).

```json
{
  "TotalRegistros": 33029, "Pagina": 1, "RegistrosPagina": 10,
  "Registros": [
    { "Codigo": "10000001", "Descripcion": "TUBERIA PVC 2\" SCH80 ASTM 480 RANURADO", "GrupoArticulo": "Accesorio de Perforación Hidr Piezómetro" },
    { "Codigo": "S0000001", "Descripcion": "Capacitación de Personal - Operativo", "GrupoArticulo": "Servicios de Compra" }
  ]
}
```

| Consulta | TotalRegistros | Tiempo |
| --- | --- | --- |
| Sin filtros | 33,029 | ~0.7 s |
| `SoloServicios=true` | 141 | ~0.7 s |
| `Buscar=llave` | 351 | ~1.1 s |

- Solo `Codigo`, `Descripcion`, `GrupoArticulo`: **sin unidad de medida**.
- Servicios: prefijo `S` y grupo "Servicios de Compra". Materiales: 8 dígitos.
- **No descargar el maestro completo**: búsqueda en línea con `Buscar` (autocompletar con debounce) y guardar en AMSYS solo los materiales usados.

### 8.1 Últimos precios de un material (nuevo 18/12/2026)

`GET compras/material/ultimos-precios/{idCia}/{codigoMaterial}`. Ejemplo: `01/11000444`. Query opcional `Cantidad` (en la colección va desactivado con valor `2`: probablemente cuántos precios devolver).

Response (ejemplo del 18/12/2026, `fixtures/compras/ultimos-precios-ejemplo.json`): un **arreglo** de compras anteriores, sin sobre:

```json
[
  { "Orden": "2026050747", "Fecha": "2026-05-25", "Moneda": "DO", "TipoCambio": 3.421,
    "PrecioDolares": 19.52, "PrecioMonedaNacional": 66.77792 }
]
```

| Campo | Notas |
| --- | --- |
| `Orden` | Número de la orden de compra de donde sale el precio |
| `Fecha` | Fecha de esa compra (`yyyy-MM-dd`) |
| `Moneda` | Moneda de la compra: `DO` = dólares (como `Moneda.Codigo` de la OT); se supone `SO`/`MN` para soles (por confirmar) |
| `TipoCambio` | Usado para convertir: `PrecioMonedaNacional` = `PrecioDolares` × `TipoCambio` (19.52 × 3.421 = 66.77792) |
| `PrecioDolares` / `PrecioMonedaNacional` | Precio **unitario** en ambas monedas, sin redondear (5 decimales en soles) |

- Como la OT está en USD (`Moneda.Codigo` `DO`), para `CostoEstimado.Unitario` se usa `PrecioDolares`; redondear a 2 decimales al mostrar.
- Por confirmar: orden del arreglo (se supone el más reciente primero), cuántos devuelve sin `Cantidad`, qué devuelve si el material nunca se compró (¿`[]` o 404?) y si los servicios (`S...`) también tienen precios.
- Uso previsto en AMSYS: sugerir `CostoEstimado.Unitario` al cargar repuestos (hoy el precio se escribe a mano) y mostrar el historial al elegir el material.

### 8.2 Proveedores paginado (nuevo 18/12/2026)

`GET contabilidad/proveedor/listar-paginado/{idCia}/{pagina}/{registros}`. Query: `Buscar` (texto), `OrdenarPor` (`Nombre`), `Orden` (`asc`/`desc`), `TipoPersona` (`Juridica`; ¿`Natural`?).

Response (ejemplo del 18/12/2026, `fixtures/compras/proveedores-listar-paginado-ejemplo.json`; se asume la consulta de la colección, `Buscar=OSIS`, `Orden=desc`): el mismo sobre paginado que materiales (§8).

```json
{
  "TotalRegistros": 5, "Pagina": 1, "RegistrosPagina": 10,
  "Registros": [
    { "Codigo": "20213332636", "Nombre": "OSIS SAC", "RUC": "20213332636", "TipoPersona": "Juridica", "Pais": "PERU",
      "TipoDocumento": "001", "NumeroDocumento": "20213332636", "DocumentoReferencia": "20213332636", "CondicionPago": "  " }
  ]
}
```

| Campo | Notas |
| --- | --- |
| `Codigo` | Lo que se envía en `Proveedor.Codigo` de la solicitud de servicio (§7.1). En personas jurídicas = `RUC` = `NumeroDocumento` = `DocumentoReferencia` |
| `Nombre` | Razón social. Mostrar junto al RUC |
| `TipoPersona` | `Juridica` (¿`Natural`?) |
| `TipoDocumento` | `001` en los 5 (¿RUC?). Catálogo por confirmar |
| `CondicionPago` | Llega con espacios (`"  "`): hacer `Trim` y tratar vacío como sin dato |

- `Buscar` busca **dentro del nombre**, no sólo al inicio: `OSIS` trajo `HIDROSISTEMAS`, `FERROSISTEMAS`, `ECOSISTEMAS ROSALES` y `ECOSISTEM`. Por confirmar si también busca por RUC.
- `OrdenarPor=Nombre&Orden=desc` se cumple (O → H → F → E).
- En el buscador de AMSYS mostrar `Nombre — RUC` y guardar `Codigo` y `Nombre` en la solicitud.
- Uso previsto: buscador de proveedor para la solicitud de servicio (§7.1), en línea y con debounce, como los materiales.

## 9. Stock por periodo

`GET almacenes/stock/consulta-paginado/{idCia}/{?}/{anio}/{mes}/{pagina}/{registros}` — ejemplo `01/01/2026/04/1/10`. El segundo segmento (`01`) no está identificado.

Query opcional: `Buscar`, `Almacenes` (`0001`), `Fecha` (`2026-04-30`), `SoloConStock`, `SoloValorizados`, `OrdenarPor`, `Orden` (`asc`/`desc`).

```json
{
  "Almacen": { "Codigo": "3047", "Descripcion": "KHALEESI DD" },
  "Producto": { "Codigo": "11000276", "Descripcion": "ASFALTO FORMADOR DE PARED (BLACK HOLE)", "UnidadMedida": "BAL" },
  "Lote": "0000000000",
  "StockInicial": 11, "Ingresos": 0, "Salidas": 3, "StockFinal": 8,
  "CantidadReservada": 0, "Fecha": "2026-04-30", "StockALaFecha": 8
}
```

| Consulta (abril 2026) | TotalRegistros | Tiempo |
| --- | --- | --- |
| Sin filtros | 11,448 | 0.8–2 s |
| `SoloConStock=true&Almacenes=3047` | 482 | **~13 s (en dos corridas)** |

- Sin filtros incluye productos con stock 0. `Fecha` = fin del mes consultado.
- Timeout amplio (60 s) y no llamarlo en cada tecla.
- El almacén `0001` (ALMACEN PRINCIPAL LIMA) aparece aquí aunque no está en `talmacen/01`.

## 10. Tablas maestras (verificado 05/12/2026)

Todas `GET`, con token, arreglo plano sin paginación.

| Tipo | Ruta | Código | Descripción (ES) | EN | Registros | Campo de la OT |
| --- | --- | --- | --- | --- | --- | --- |
| Prioridad | `mantto/tprioridad` | `idTprioridad` | `descriTprioridadES` | sí | 5 | Prioridad (oblig.) |
| Causa de falla | `mantto/tcaufalla` | `idTcaufalla` | `descriTcaufallaES` | sí* | 14 | CausaFalla (oblig.) |
| Tipo de mantenimiento | `mantto/tipomantto` | `idTipomantto` | `descriTipomanttoES` | sí | 8 | TipoMantenimiento |
| Centro de costo | `mantto/centrocosto/{idCia}` | `idCencosto` | `descriCencosto` | no | 192 | CentroCosto (oblig.) |
| Clase de OT | `mantto/tclaseot` | `idTclaseot` | `descriTclaseotES` | sí* | 21 | ClaseOrden |
| Naturaleza de falla | `mantto/tnatfalla` | `idTnatfalla` | `descriTnatfallaES` | sí | 5 | NaturalezaFalla |
| Clasificación de nivel | `mantto/tclasnivel` | `idClasnivel` | `descriClasnivelES` | sí | 16 | ClasificacionNivel |
| Ubicación | `mantto/tubicacion/{idCia}` | `idUbicacion` | `descriUbicacionES` | sí | 99 | Ubicacion |
| Equipo de trabajo | `mantto/tequipotrab` | `idEquipotrabajo` | `descriEquipotrabajoES` | sí | 4 | EquipoTrabajo |
| Grupo de planeamiento | `mantto/tgrupoplan` | `idGrupoplaneamiento` | `descriGrupoplaneamientoES` | sí | 2 | GrupoPlaneamiento |
| Almacén | `mantto/talmacen/{idCia}` | `idAlmacen` | `descriAlmacen` | no | 105 | Almacen (oblig.) |
| Usuarios solicitantes | `mantto/tusersol/{idCia}` (sin compañía da 400 desde 2026-12-27) | `idUsersol` | `descriUsersol` | no | 3,839 | SolicitadoPor (oblig.) |
| Monedas | `sistema/moneda/listar` (verificado 2026-12-27; trae además `CodigoISO`) | `Codigo` | `Descripcion` | no | 12 | Moneda |
| Aprobadores | `mantto/tusersol/{idCia}?VerAprobadores=true` (verificado 2026-12-27; con `false` también filtra: para la lista completa no enviar el parámetro) | `idUsersol` | `descriUsersol` | no | 8 | AprobadoPor |
| Nivel de máquina | `mantto/maquinasnivel/{idCia}` | `idMaqNivel` | `descri` | no | 216 | NivelMaquina (oblig.) |
| Máquinas (equipos) | `mantto/maquinas/{idCia}` | `idMaqpri` | `descriMaqpri` | no | 216 | — (lista de equipos) |

\* La descripción EN viene en español o mal traducida en varias filas: **usar siempre ES**.

**Atención:** en la colección Postman los nombres de `tclaseot` ("Tipos de Mantenimiento"), `tusersol` ("Clases de OT") y `tipomantto` ("Usuarios que Solicitan") están **intercambiados**. Manda la ruta (verificado con las respuestas).

Particularidades por tabla:

- **Prioridad:** llega desordenada (`005` primero) → ordenar por código. 001 MAQUINA PARADA … 005 PROXIMO MES.
- **Centro de costo:** `descriCencosto` = `"<codigo> - <descripción>"` → quitar el prefijo (puede haber espacios extra). Solo 9 de los 33 centros usados en `maquinasnivel` están en la lista; OSIS aceptó `100100`, que no está (pendiente).
- **Clase de OT:** `000` = TODOS (valor de filtro) → no ofrecerlo al crear OT. No existe `020`.
- **Almacén:** códigos `1xxx`, `2xxx`, `3xxx` y `R003`; sin EN; `1014` trae comillas literales. OSIS acepta `0001` (ALMACEN PRINCIPAL LIMA) aunque no está en la lista.
- **Ubicación:** `001`–`099` sin huecos, ordenada por descripción; `080` y `081` tienen la misma descripción → mostrar el código.
- **Usuarios solicitantes:** ~540 KB; mayormente 8 dígitos o 10 dígitos, también alfanuméricos; **56 códigos repetidos** (a veces personas distintas, p. ej. `00000001`); 8 marcados `** NO USAR **` (excluirlos); algunas empresas. Solo trae código y nombre → búsqueda, no desplegable.
- **Nivel de máquina:** ~290 KB; cada elemento trae objetos `{codigo, descri}` para `parent` (siempre vacío), `area`, `clasificacion`, `clase_ot`, `ubicacion`, `condicion`, `tipo_uso`, `sortkey`, `grupo_seguridad`, `tipo_estructura`, `centrocosto`, `criticidad`, `maquina`. Vacíos como `""`. `idMaqNivAsset` coincide con `idMaqNivel` en 213 de 216. Útil para precargar ubicación, centro de costo y clase de OT en la OT, pero casi la mitad viene vacía.
- **Máquinas:** lista de equipos; `NivelMaquina` indica el nivel del equipo sobre el que se registra la OT. `10BC110` y `10AKD02` están repetidos; 7 marcados VENDIDO.

## 11. Recomendaciones de diseño para AMSYS

1. **Catálogos replicados en PostgreSQL** (esquema `osis`), sincronizados a diario a las 05:00 por el **servicio de Windows `AmsysAKDSincronizarOsis`** (`AMSYS.OsisSync`, ver su README), con sincronización a demanda y reintento único si llega un código desconocido. Detalle completo en `PROMPT_SYNC_CATALOGOS.md`:
   - `osis.catalogo_definicion` (catálogos, rutas y mapeo de campos; agregar uno = insertar fila),
   - `osis.catalogo_valor` (PK `tipo`,`codigo`; nunca borrar, marcar `activo = false`),
   - `osis.sync_log`.
   - No aplicar cambios si la respuesta viene vacía o con < 50 % de los activos.
   - Primera fase: Prioridad, Causa de falla, Tipo de mantenimiento, Centro de costo.
   - `tusersol`, `maquinasnivel` y `maquinas` en tablas propias (más grandes y con estructura distinta).
2. **Validar en AMSYS antes de enviar** cada código de la OT contra los catálogos (OSIS no lo hace).
3. **Tabla de relación OT AMSYS ↔ OT OSIS**, p. ej. `osis.ot_documento (id_ot_amsys, tipo [MATERIAL|SERVICIO], uuid_osis, anio, mes, numero_orden, estado_envio, mensaje_error, fecha_envio, fecha_actualizacion)`; y para ítems `osis.ot_documento_item (… , item_osis, material_codigo, cantidad, unitario, total)`.
4. **Cliente HTTP único** (`HttpClientFactory`): login con `flag: 0`, token en memoria hasta `exp` (menos un margen), cabecera `Authorization` sin `Bearer`, relogin único ante 401, timeouts 30 s (60 s para stock), registro de request/response sin datos sensibles.
5. **DTO único de OT** para crear/mostrar/listar; DTO de ítem de repuesto común a todas las operaciones.
6. **Repuestos:** enviar con `crear-masivo`; calcular siempre `Total`; mostrar al usuario el `message` de error indicando el ítem (`Ítem N`).
7. **Materiales:** búsqueda en línea contra OSIS; **stock:** consulta bajo demanda con timeout amplio.
8. **Textos y fechas:** sanear textos de OSIS; fechas de negocio sin hora; parseo tolerante de `FechaModificacion`.

## 12. Errores y mensajes conocidos

| Servicio | HTTP | message |
| --- | --- | --- |
| Login | ? | `Credenciales Incorrectas` |
| Crear OT | 400 | `Falta SolicitadoPor (Usuario Solicitante)` |
| Modificar OT | 400 | `Falta AprobadoPor (Aprobador)` |
| Solicitud de servicio | 400 | `Falta NumeroOrden (Número de Orden de Mantenimiento)` (verificado 2026-12-21; falta un dato obligatorio) |
| Solicitud de servicio | 400 | Sin aprobador en la OT (verificado 2026-12-21; mensaje exacto sin registrar). AMSYS exige «Aprobado por» antes de pedir y de solicitar |
| Solicitud de servicio | 400 | `El ítem 00001 ya tiene una Solicitud de Servicio (2026120008)` (verificado 2026-12-21; un ítem sólo admite una solicitud) |
| Mostrar OT | 404 | `No se encontró la Orden de Mantenimiento 2026120054` |
| Mostrar OT por uuid | 404 | `No se encontró la Orden de Mantenimiento con uuid <uuid>` |
| Mostrar repuesto | 404 | `No se encontró el ítem 99999 de la orden 2017100067` |
| Crear masivo repuestos | 400 | `Ítem 2: Material XXXXX no existe en el maestro de productos` |
| Generar pedido | 400 | `La Orden 2026120004 no tiene aprobador (AprobadoPor): regístrelo en la Orden de Mantenimiento` |
| Generar pedido | 400 | `No existe la Orden de Mantenimiento 2026129999` |

## 13. Pendientes con OSIS

**Bloqueantes para el flujo**

- [x] **Aprobador de la OT:** se envía `AprobadoPor` (código de `tusersol`) al crear. Verificado el 2026-12-12.
- [ ] **Solicitud de servicio:** probada en QA el 18/12/2026 (§7.1): response conocida y llena `NroSolServicio`. `Archivo` no es obligatorio y **exige aprobador** en la OT (2026-12-21); errores conocidos en §12. Falta: tamaño máximo de `Archivo`.
- [ ] **Últimos precios** (§8.1): ya hay un ejemplo; falta el caso sin compras y el efecto de `Cantidad`. **Proveedores** (§8.2): ya hay un ejemplo; falta saber si `Buscar` encuentra por RUC, el catálogo de `TipoDocumento` y si existe `TipoPersona=Natural`.
- [ ] **Quitar un repuesto de una OT:** `Activo: false` se ignora y no hay endpoint de eliminación.
- [ ] Response exitosa de Modificar OT. (La de generar pedido ya se tiene, §7.)

**Reglas por aclarar**

- [ ] `generar-desde-ot`: qué significa `Omitidos`; ¿se puede generar un segundo pedido en la misma OT? (AMSYS no lo hará: una OT de OSIS = un pedido). Reportar: `Aprobador.Descripcion` con el nombre del solicitante, `PrecioUnitario` 0.
- [ ] Campos obligatorios al modificar OT (además de `AprobadoPor`); ¿pueden cambiar `Anio`/`Mes`?
- [ ] Catálogo de `Situacion` de la OT y en cuáles se permite modificar.
- [ ] ¿Qué códigos valida OSIS en la OT? (aceptó `CentroCosto` `100100`; hay OT con `SolicitadoPor` `JPEREZ`).
- [ ] `centrocosto/01` y `talmacen/01` no traen códigos que OSIS acepta (`100100`, `0001`): ¿qué filtran?
- [ ] `tusersol` repite 56 códigos (personas distintas): ¿qué registra OSIS si el código se repite?
- [ ] `maquinas/01` repite `10BC110` y `10AKD02`: ¿cuál es el vigente?
- [ ] Materiales: ¿el total sin filtro incluye servicios? ¿Cómo obtener la unidad de medida?
- [ ] Stock: significado del segundo segmento de la ruta; lentitud (~13 s) con `SoloConStock` + `Almacenes`.
- [ ] Código HTTP del login fallido; ¿la cookie `connect.sid` es necesaria? (se asume que no).

## 14. Fixtures

Respuestas reales de QA para mocks y pruebas unitarias (los archivos `prueba-NN-*.json` incluyen `request`, `body`, `status`, `ms` y `response`):

| Carpeta | Contenido |
| --- | --- |
| `fixtures/tablas/` | Las 14 tablas maestras (`tprioridad.json`, `centrocosto_01.json`, `tusersol.json`, `maquinasnivel_01.json`, …) |
| `fixtures/ot/` | Login (token recortado), crear/mostrar/mostrar-uuid, listar paginado, errores 400/404, modificar sin aprobador |
| `fixtures/repuestos/` | Listar, mostrar, 404, crear, crear masivo (OK y con error), modificar (Total y Activo) |
| `fixtures/compras/` | Materiales (todos, servicios, búsqueda), stock (con y sin filtros), generar pedido (errores) |
| `fixtures/pedido/` | (2026-12-12, `scripts/probar-aprobador-pedido.ps1`) Flujo completo: crear OT con aprobador, mostrar, crear-masivo, **pedido exitoso**, repuestos y OT después del pedido. `09-…` (2026-12-18): `mostrar-uuid` con `Repuestos[].Pedidos` y `Kardex` |

Datos de prueba en QA: OT **`2026120007`** (con aprobador `00001121`, 2 repuestos y el pedido `2026120002`), OT **`2026120004`** (creada por `amsysqas`, con 3 repuestos: `00001`, `00002`, `00003`) y OT de ejemplo de OSIS `2017100067` (13 repuestos).

## 15. Ejecutar los scripts de prueba

```powershell
Unblock-File .\scripts\*.ps1
pwsh -ExecutionPolicy Bypass -File .\scripts\probar-apis-osis-v2.ps1 -SoloConsultas   # solo lectura
pwsh -ExecutionPolicy Bypass -File .\scripts\probar-apis-osis-v2.ps1 -SinPedido       # sin generar pedidos
```

Funcionan con PowerShell 7 (`pwsh`) y con Windows PowerShell 5.1 (`powershell`) en el caso de `probar-apis-osis-v2.ps1`. `probar-tablas-osis.ps1` requiere PowerShell 7. La clave se pide por consola y no se guarda.

## 16. Cambios de la colección del 18/12/2026

Comparada con la del 12/12 (`postman/AKD-Amsys.postman_collection.2026-12-18.json`):

| Cambio | Detalle |
| --- | --- |
| Nuevo | `POST mantto/orden-mantenimiento/generar-solicitud-servicio` (§7.1) |
| Nuevo | `GET compras/material/ultimos-precios/{idCia}/{material}` (§8.1) |
| Nuevo | `GET contabilidad/proveedor/listar-paginado/...` (§8.2) |
| Corregido | Las URLs de "Listar Clases de OT" (`tclaseot`), "Tipos de Mantenimiento" (`tipomantto`) y "Usuarios que solicitan o aprueban" (`tusersol/01`) estaban cruzadas en la del 12/12. Los catálogos de §10 ya usaban las rutas correctas |
| Quitado | Materiales `listar-paginado` (§8) y stock `consulta-paginado` (§9): sólo salieron de la colección |
| Ejemplos | Mostrar OT y Mostrar por Id Web apuntan a la OT de prueba `2026120007` |
| Sin cambios en la colección | `mostrar-uuid` ahora devuelve `Repuestos[].Pedidos` y `Kardex` (§5.2): visto en QA, no en Postman |

La colección no trae responses de ejemplo para lo nuevo.
