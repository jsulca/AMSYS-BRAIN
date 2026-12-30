# App móvil AMSYS — cambios de la API para OSIS (cliente AKD)

> Para quien desarrolla la app móvil. La app está hecha sobre la API de la rama **`main`**; este documento describe **sólo lo
> que agrega o cambia** la API del cliente AKD (rama `akdrilling`) para trabajar con **OSIS**, el ERP de AKD.
> Colección Postman: `AMSYS-App-OSIS.postman_collection.json` (carpeta `postman/`, junto a este archivo).
> Estado (2026-12-21): implementado y compilado en el servidor; **sin probar con la app ni en un servidor publicado**.

## 1. Compatibilidad: la app actual sigue funcionando

Los cambios son **aditivos**, con una excepción: desde el 2026-12-27 `editar` responde 400 si se cambia lo que ya se envió a OSIS (ver §6). Por lo demás, una app hecha para `main` funciona igual contra `akdrilling`:

- Los campos nuevos de `guardar` y `editar` son **opcionales**.
- `buscar` devuelve **campos más** (3.2); si la app no los lee, no pasa nada.
- Los endpoints de OSIS son **nuevos** (`api/OrdenTrabajo/osis/...`); ninguno existente cambia de ruta ni de forma.

Lo que la app gana si se adapta:

1. Llenar **todos los datos de OSIS** (moneda, «Es overhaul», causa de falla, almacén, solicitante, aprobador…) al crear o editar una OT.
2. Ver el **stock en OSIS** de los materiales mientras arma la OT.
3. **Pedir materiales** y **solicitar servicios** a OSIS desde la OT, **ver esos pedidos**, su **avance** y **reintentar** los que se detuvieron.

## 2. Convenciones (las mismas de toda la API)

| Tema | Regla |
|---|---|
| Autenticación | `POST api/Usuario` con `{ "correo", "clave" }` → `{ nombre, correo, token }`. Las demás llamadas llevan `Authorization: Bearer <token>` |
| Nombres JSON | camelCase en las respuestas. En los requests no importan mayúsculas/minúsculas |
| Nulos | **Los campos `null` no vienen en la respuesta** (se omiten). Tratar un campo ausente como `null` |
| Fechas | Las de tipo fecha vienen como texto `dd/MM/yyyy HH:mm`. Las que se arman como texto en OSIS (`precios[].fecha`, `consultado`) vienen como `yyyy-MM-dd` / `yyyy-MM-dd HH:mm` |
| Errores | **400 con un arreglo de mensajes**: `["Falta «Aprobado por» (Datos OSIS): ..."]`. Mostrarlos tal cual. Si el JSON del body es inválido, ASP.NET responde 400 con su propio formato (objeto `errors`) |
| Empresa sin OSIS | Todos los endpoints de OSIS responden 400 `["OSIS no está disponible para esta empresa."]`, salvo `parametros`. **Consultar `parametros` al iniciar sesión** y esconder todo lo de OSIS si `disponible` es `false` |

## 3. Cambios en endpoints que ya existen

### 3.1 `POST api/OrdenTrabajo/guardar` y `POST api/OrdenTrabajo/editar`

Campos nuevos, **opcionales**, al final del body:

| Campo | Tipo | Valores | Si no se envía |
|---|---|---|---|
| `osisMoneda` | string | un `codigo` de `monedas` (4.1) | `guardar`: soles. `editar`: no cambia |
| `osisEsOverhaul` | bool | `true` / `false` | `guardar`: `false`. `editar`: no cambia |
| `osisCausaFalla`, `osisAlmacen`, `osisSolicitadoPor`, `osisAprobadoPor` | string | un `codigo` de `campos` (4.1) o de `buscar` (4.11). **OSIS los exige para pedir** | `guardar`: vacío. `editar`: no cambia |
| `osisClaseOt`, `osisNaturalezaFalla`, `osisClasificacionNivel`, `osisUbicacion`, `osisEquipoTrabajo`, `osisGrupoPlaneamiento` | string | un `codigo` de `campos` (4.1) | igual |

- Al editar: campo ausente o `null` = **se conserva**; `""` = **se borra**. La moneda no se puede borrar (vacía = soles).
- Un código que no está en OSIS o está inactivo responde 400. El que ya tenía la OT se acepta aunque OSIS lo haya desactivado.

- Un código de moneda que no está en OSIS responde 400 con el mensaje (hasta el 2026-12-27 se guardaba como soles).
- Todos viajan a OSIS **al crear la OT en OSIS** (al primer pedido). Después ya no se pueden cambiar (§6).

```json
{
  "id": 1234,
  "descripcion": "Cambio de tricono",
  "...": "el resto igual que en main",
  "osisMoneda": "DO",
  "osisEsOverhaul": false,
  "osisCausaFalla": "004",
  "osisAlmacen": "1002",
  "osisSolicitadoPor": "00002597",
  "osisAprobadoPor": "00001121"
}
```

**Respuesta de `guardar`** (desde el 2026-12-27; antes venía vacía): el `id` y el código de la OT creada. Con el `id` se puede pedir
materiales o servicios enseguida, sin buscarla. `editar` sigue respondiendo 200 sin contenido.

```json
{ "id": 1234, "codigo": "OT-2026-00012" }
```

### 3.2 `GET api/OrdenTrabajo/buscar?id=...`

Campos nuevos en la respuesta:

| Campo | Tipo | Para qué |
|---|---|---|
| `osisAlmacen` | string (puede no venir) | Código del almacén de OSIS de la OT. Se usa para mostrar el stock de ese almacén |
| `osisMoneda` | string | código de moneda de OSIS, p. ej. `"SO"` (siempre viene) |
| `osisEsOverhaul` | bool | Siempre viene |
| los otros 9 `osis…` de 3.1 | string (pueden no venir) | Código elegido |
| `osisDescripciones` | objeto | Nombre de cada código por campo: `{ "osisCausaFalla": "DEFORMACION" }`. Si falta uno, mostrar el código |
| `contadores` | lista (siempre viene; vacía si no hay) | No es de OSIS. Foto de los contadores del equipo **al crear la OT**, sólo lectura (desde el 2026-12-30) |

```json
"contadores": [
  { "contadorId": 1, "equipoId": 15, "equipoCodigo": "EQ-015", "unidadMedidaServicioNombre": "HORAS", "unidadMedidaServicioAbreviatura": "HRS", "valor": 400.5 }
]
```

`equipoId` y `equipoCodigo` son los del equipo del contador: si después se cambió el equipo de la OT, no coinciden con los de la cabecera. Las OT anteriores al cambio vienen con la lista vacía. No se envía en `guardar` ni `editar`.

## 4. Endpoints nuevos: `api/OrdenTrabajo/osis`

| # | Método y ruta | Para qué |
|---|---|---|
| 4.1 | `GET parametros` | Si la empresa usa OSIS, las monedas y los campos de OSIS con sus opciones |
| 4.2 | `GET stock?codigos=...&almacen=...` | Stock de materiales (también al crear una OT) |
| 4.3 | `GET materiales/{ordenTrabajoId}` | Datos para la pantalla «Pedir materiales» |
| 4.4 | `POST pedir` | Pedir materiales a OSIS |
| 4.5 | `GET servicios/{ordenTrabajoId}` | Datos para la pantalla «Solicitar servicios» |
| 4.6 | `GET proveedores?q=...` | Buscar el proveedor del servicio |
| 4.7 | `POST solicitar-servicios` | Solicitar servicios a OSIS |
| 4.8 | `POST reintentar/{pedidoId}` | Continuar un pedido o una solicitud detenidos |
| 4.9 | `GET pedidos/{ordenTrabajoId}` | Lista «Pedidos OSIS» de la OT |
| 4.10 | `GET seguimiento/{ordenTrabajoId}` | Avance en OSIS de cada pedido |
| 4.11 | `GET buscar?campo=...&q=...` | Buscador de «Solicitado por» |

> Los endpoints que consultan OSIS en el momento (`stock`, `materiales`, `proveedores`, `seguimiento`) pueden tardar
> **varios segundos** (OSIS es lento, sobre todo el stock). Mostrar un indicador de carga y no bloquear la pantalla.

### 4.1 `GET parametros`

```json
{
  "disponible": true,
  "monedas": [ { "codigo": "SO", "nombre": "SOLES" }, { "codigo": "DO", "nombre": "DOLARES AMERICANOS" }, { "codigo": "EU", "nombre": "EUROS" } ],
  "monedaPorDefecto": "SO",
  "campos": [
    { "campo": "osisCausaFalla", "etiqueta": "Causa de falla", "obligatorioParaPedir": true, "buscable": false,
      "opciones": [ { "codigo": "004", "nombre": "DEFORMACION" } ] },
    { "campo": "osisSolicitadoPor", "etiqueta": "Solicitado por", "obligatorioParaPedir": true, "buscable": true, "opciones": [] }
  ]
}
```

`campos` trae los 10 campos de OSIS de la OT, en el orden de la web: `campo` es el nombre en `guardar`, `editar` y `buscar`.
Con `buscable: true` las opciones no vienen: usar 4.11. Sin OSIS, `campos` viene vacío.

La lista sale del maestro de OSIS (12 monedas el 2026-12-27) y puede cambiar: no fijarla en la app.
Usar `monedas` para el selector de moneda de la OT, con `monedaPorDefecto` preseleccionada.

### 4.2 `GET stock?codigos=11000215&codigos=21001519&almacen=0001`

- `codigos`: el **código del material** (`codigoPersonalizado` del material en AMSYS), repetido por cada material. Máximo 50.
- `almacen`: opcional. El `osisAlmacen` de la OT.

```json
[
  {
    "codigo": "11000215",
    "disponibleAlmacen": 4,
    "stock": [
      { "almacen": "0001", "descripcion": "ALMACEN PRINCIPAL LIMA", "stock": 5, "reservado": 1, "disponible": 4 },
      { "almacen": "3047", "descripcion": "KHALEESI DD", "stock": 1, "reservado": 0, "disponible": 1 }
    ]
  },
  { "codigo": "21001519", "stock": [], "error": "..." }
]
```

- `disponibleAlmacen`: lo disponible (stock − reservado) en el almacén pedido; `0` si ahí no hay. **No viene** si no se
  envió `almacen` o si hubo error.
- `stock`: sólo almacenes con stock o reservas, de mayor a menor disponible.
- `error`: OSIS falló para ese material. Los demás materiales vienen bien.

**Sugerencia de pantalla (crear/editar OT):** junto a cada material, mostrar `disponibleAlmacen`, en rojo si es menor que
la cantidad. Al tocarlo, mostrar la lista `stock`. Consultar una sola vez por material: cambiar la cantidad no necesita
otra consulta.

### 4.3 `GET materiales/{ordenTrabajoId}`

Todo lo necesario para la pantalla «Pedir materiales a OSIS».

```json
{
  "ordenTrabajoId": 1234,
  "codigo": "OT-000123",
  "almacen": "0001",
  "materiales": [
    {
      "ordenTrabajoMaterialId": 5678,
      "materialId": 90,
      "codigo": "11000215",
      "descripcion": "TRICONO SANDVIK 3 7/8 API 2 3/8",
      "unidadMedida": "UND",
      "cantidad": 4,
      "yaPedido": 1,
      "pendiente": 3,
      "puedePedir": true,
      "precioMaterial": 18.5,
      "precioSugerido": 19.52,
      "disponibleAlmacenOt": 4,
      "stock": [ { "almacen": "0001", "descripcion": "ALMACEN PRINCIPAL LIMA", "stock": 5, "reservado": 1, "disponible": 4 } ],
      "precios": [ { "orden": "2026050747", "fecha": "2026-05-25", "moneda": "DO", "tipoCambio": 3.421, "precioDolares": 19.52, "precioMonedaNacional": 66.77792 } ]
    }
  ]
}
```

| Campo | Uso en la pantalla |
|---|---|
| `pendiente` | Cantidad máxima a pedir (en la OT − ya pedido). Proponerla por defecto |
| `puedePedir` | `false` si no queda pendiente, si el material no tiene código o si la OT está anulada o cerrada: mostrar la fila deshabilitada |
| `precioSugerido` | Precio unitario por defecto (última compra en OSIS, en USD). Si no viene, usar `precioMaterial`. El usuario lo puede cambiar |
| `disponibleAlmacenOt`, `stock` | Sólo informan; **no impiden pedir** |
| `precios` | Últimas compras, para mostrar si el usuario lo pide |
| `errorStock`, `errorPrecios` | OSIS falló en esa consulta; se puede pedir igual |

### 4.4 `POST pedir`

```json
{
  "ordenTrabajoId": 1234,
  "observacion": "Urgente para el cambio del lunes",
  "items": [
    { "ordenTrabajoMaterialId": 5678, "cantidad": 3, "precio": 19.52 }
  ]
}
```

- `cantidad`: mayor que 0 y no más que `pendiente`.
- `precio`: opcional, unitario, no negativo. Si no se envía, se usa el precio del material en AMSYS.
- Qué hace el servidor: crea una OT nueva en OSIS con esos materiales, los carga y genera el pedido de material. **Cada
  llamada es un pedido nuevo** (una OT de OSIS más). No llamar dos veces por el mismo toque: deshabilitar el botón mientras espera.

**Respuestas:**

- **400** `["..."]`: no pasó la validación y **no se registró nada**. Ejemplos: falta «Solicitado por» o «Aprobado por»,
  falta almacén o centro de costo, cantidad mayor a lo pendiente. Esos datos se completan en la web.
- **200**: se registró. Ver `completo`:

```json
{
  "completo": true,
  "pedido": {
    "id": 15, "correlativo": 3, "tipo": "MATERIAL", "estado": "PEDIDO_GENERADO", "terminado": true,
    "numeroOrden": "2026120007", "numeroPedido": "2026120002", "urlPdf": "https://...",
    "fechaCreacion": "21/12/2026 10:15", "fechaActualizacion": "21/12/2026 10:15",
    "items": [ { "ordenTrabajoMaterialId": 5678, "codigoOsis": "11000215", "descripcion": "TRICONO ...", "cantidad": 3, "unitario": 19.52, "total": 58.56, "itemOsis": "00001" } ]
  },
  "errores": []
}
```

Con `"completo": false`, el pedido quedó registrado pero **se detuvo en un paso** (OSIS caído, un código rechazado…):
`errores` dice por qué y `pedido.mensajeError` también. Mostrar el mensaje y ofrecer **Reintentar** (4.8). **No** volver a
llamar a `pedir` para lo mismo.

### 4.5 `GET servicios/{ordenTrabajoId}`

```json
[
  { "programacionServicioId": 31, "servicioId": 7, "codigo": "S0000096", "descripcion": "Tercerización de Personal - Opex", "puedeSolicitar": true },
  { "programacionServicioId": 32, "servicioId": 8, "codigo": "S0000101", "descripcion": "Capacitación", "solicitudCorrelativo": 2, "puedeSolicitar": false }
]
```

`solicitudCorrelativo`: el servicio ya está en esa solicitud y **no se puede volver a solicitar** (OSIS admite una sola
solicitud por ítem).

### 4.6 `GET proveedores?q=texto`

Mínimo 3 letras del nombre; hasta 20 resultados, ordenados por nombre.

```json
[ { "codigo": "20522747298", "nombre": "SERVICIOS INDUSTRIALES SAC", "ruc": "20522747298" } ]
```

### 4.7 `POST solicitar-servicios`

```json
{
  "ordenTrabajoId": 1234,
  "proveedorCodigo": "20522747298",
  "proveedorNombre": "SERVICIOS INDUSTRIALES SAC",
  "observacion": null,
  "items": [ { "programacionServicioId": 31, "cantidad": 1, "precio": 1500 } ]
}
```

- El proveedor es **obligatorio**; `cantidad` > 0 y `precio` (unitario) ≥ 0 por servicio.
- La OT necesita «Aprobado por» (OSIS lo exige).
- Respuesta igual que `pedir`; en `pedido`: `"tipo": "SERVICIO"`, `"estado": "SOLICITUD_GENERADA"` y `numeroSolicitud`.

### 4.8 `POST reintentar/{pedidoId}`

Sin body. Continúa el pedido o la solicitud desde el último paso logrado, **con la misma OT de OSIS** (no crea otra). Respuesta
igual que `pedir`. Ofrecerlo sólo para pedidos con `terminado: false`.

### 4.9 `GET pedidos/{ordenTrabajoId}`

Pedidos y solicitudes de la OT, del más reciente al más antiguo. Cada uno con la forma de `pedido` de 4.4.

| Campo | Uso |
|---|---|
| `tipo` | `MATERIAL` (pedido de material) o `SERVICIO` (solicitud de servicio) |
| `estado` | `BORRADOR`, `OT_CREADA`, `REPUESTOS_CARGADOS` (en curso o detenido), `PEDIDO_GENERADO` o `SOLICITUD_GENERADA` (terminado) |
| `terminado` | `false` y con `mensajeError`: se detuvo → botón Reintentar |
| `numeroOrden` | OT creada en OSIS |
| `numeroPedido` / `numeroSolicitud` | Número del documento en OSIS |
| `urlPdf` | PDF del pedido en OSIS (puede no venir) |
| `items` | Materiales o servicios del pedido con cantidad, unitario y total |

### 4.10 `GET seguimiento/{ordenTrabajoId}`

Avance en OSIS de cada pedido, consultado en el momento:

```json
{
  "consultado": "2026-12-21 10:30",
  "pedidos": [
    {
      "pedidoId": 15,
      "items": [
        { "item": "00001", "codigoMaterial": "11000215",
          "pedidos": [ { "pedido": "2026120002", "cantidad": 3, "aprobada": 3, "ordenCompra": 0, "atendida": 0, "ordenesCompra": [] } ], "solicitud": null }
      ]
    },
    {
      "pedidoId": 17,
      "items": [
        { "item": "00001", "codigoMaterial": "S0000132", "pedidos": [],
          "solicitud": { "numero": "2026120012", "ordenesCompra": [] } }
      ]
    },
    { "pedidoId": 16, "items": [], "error": "No se pudo consultar OSIS: ..." }
  ]
}
```

Unir con 4.9 por `pedidoId` e `item` (= `items[].itemOsis` del pedido). Pedido → aprobado → en orden de compra → atendido.
Desde el 2026-12-27 también vienen las solicitudes de servicio: `pedidos` vacío y `solicitud` con su número y órdenes de compra.

### 4.11 `GET buscar?campo=osisSolicitadoPor&q=acevedo`

Busca por nombre o código en un campo `buscable` (hoy sólo `osisSolicitadoPor`). `q`: mínimo 2 caracteres. Hasta 30 resultados.
Usa la copia local de AMSYS: es rápido.

```json
[ { "codigo": "00002597", "nombre": "ACEVEDO VILLANUEVA, JUAN" } ]
```

## 5. Pantallas sugeridas

1. **Crear / editar OT:** selector «Moneda» (de `parametros`, SOLES por defecto) check «Es overhaul» y los `campos` de `parametros`. Columna de stock
   por material (4.2) con el `osisAlmacen` de la OT.
2. **Detalle de OT → «Pedir materiales a OSIS»:** lista de 4.3 con cantidad (hasta `pendiente`) y precio editables → 4.4.
3. **Detalle de OT → «Solicitar servicios a OSIS»:** lista de 4.5, buscador de proveedor (4.6), cantidad y precio → 4.7.
4. **Detalle de OT → pestaña «Pedidos OSIS»:** lista de 4.9, avance al abrirla (4.10), «Ver PDF» con `urlPdf` y «Reintentar» (4.8).

Todo esto sólo si `parametros.disponible` es `true`.

## 6. Reglas que conviene saber

- **`editar` bloquea lo ya enviado a OSIS, igual que la web** (desde el 2026-12-27, decisión del usuario; reemplaza su decisión del
  2026-12-21 de no bloquear desde la app). Si la OT ya tiene una OT en OSIS, responde 400 al cambiar descripción, equipo,
  prioridad, centro de costo, tipo de mantenimiento o cualquier dato de OSIS. Tampoco deja quitar un material pedido, bajarlo de lo
  pedido, ni quitar un servicio solicitado: **enviar siempre el `id` de los materiales y servicios existentes**.
- **Una OT de AMSYS puede tener varios pedidos.** Cada pedido crea su propia OT en OSIS.
- **Un servicio se solicita una sola vez** (`puedeSolicitar`).
- **El stock sólo informa:** se puede pedir aunque no haya stock.
- Para pedir o solicitar, la OT necesita: Solicitado por, Aprobado por, Almacén, Causa de falla, Prioridad, Centro de
  costo y un equipo con código. Si falta algo, el 400 lo dice.
