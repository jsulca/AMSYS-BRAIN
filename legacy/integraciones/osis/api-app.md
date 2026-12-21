# OSIS en la API de la app (akdrilling)

> **Solo rama `akdrilling`.** Creado el 2026-12-21, commit `c208a72` (sin push). Sin probar contra la app ni en un servidor.
> Mismos servicios y reglas que la web (Gestion/OrdenTrabajo); el flujo con OSIS está en `README.md` de esta carpeta.

Base: `api/OrdenTrabajo/osis`, con el mismo token JWT que el resto de la API (`[FiltroToken]`). Errores: **400 con un arreglo de
mensajes** (`["..."]`), como el resto de la API. Si la empresa del usuario no usa OSIS, todo responde 400
«OSIS no está disponible para esta empresa.», salvo `parametros`.

| Método y ruta | Qué hace |
|---|---|
| `GET parametros` | `{ disponible, monedas: [{ codigo, nombre }], monedaPorDefecto: "SO" }` |
| `GET stock?codigos=A&codigos=B&almacen=0001` | Stock por código de material (`CodigoPersonalizado`), máx. 50. Por código: `disponibleAlmacen` (del almacén pedido; 0 si no tiene; null sin almacén o con error), `stock` por almacén (`almacen, descripcion, stock, reservado, disponible`), `error`. Sirve también al armar una OT nueva |
| `GET materiales/{ordenTrabajoId}` | Materiales de la OT para pedir: `cantidad`, `yaPedido`, `pendiente` (máximo a pedir), `puedePedir`, `precioMaterial`, `precioSugerido` (última compra, USD), `disponibleAlmacenOt` (almacén de Datos OSIS), `stock`, `precios`, `errorStock`, `errorPrecios`. Consulta a OSIS en el momento |
| `POST pedir` | `{ ordenTrabajoId, observacion, items: [{ ordenTrabajoMaterialId, cantidad, precio? }] }`. Sin `precio`, el del material en AMSYS (la web propone `precioSugerido`) |
| `GET servicios/{ordenTrabajoId}` | Servicios de la OT: `programacionServicioId, servicioId, codigo, descripcion, solicitudCorrelativo, puedeSolicitar` |
| `GET proveedores?q=texto` | Proveedores de OSIS (mín. 3 letras): `codigo, nombre, ruc` |
| `POST solicitar-servicios` | `{ ordenTrabajoId, proveedorCodigo, proveedorNombre, observacion, items: [{ programacionServicioId, cantidad, precio }] }` |
| `POST reintentar/{pedidoId}` | Continúa un pedido o solicitud detenido, con la misma OT de OSIS |
| `GET pedidos/{ordenTrabajoId}` | Pedidos y solicitudes de la OT (del más reciente): `tipo` (MATERIAL/SERVICIO), `estado`, `terminado`, `numeroOrden`, `numeroPedido`, `numeroSolicitud`, `proveedorNombre`, `urlPdf`, `mensajeError`, `items` |
| `GET seguimiento/{ordenTrabajoId}` | Avance en OSIS por repuesto: pedido, aprobado, en orden de compra, atendido |

**Respuesta de `pedir`, `solicitar-servicios` y `reintentar`:** si no pasa la validación, 400 con los mensajes y no se registra
nada (p. ej. falta «Aprobado por», que OSIS exige para el pedido y para la solicitud). Si se registró, 200
`{ completo, pedido, errores }`: con `completo: false` se detuvo en un paso (`errores` dice por qué) y se puede reintentar.
**No reintentar a ciegas lo que OSIS ya generó** (ver README §7.1 y §12).

**Campos de la OT** (`api/OrdenTrabajo`):

- `guardar` y `editar` aceptan `osisMoneda` (`SO` soles, `DO` dólares) y `osisEsOverhaul`, opcionales. Al crear, si no llegan: soles y
  no overhaul. Al editar, sólo se cambian si llegan; los demás Datos OSIS (solicitante, aprobador, almacén, etc.) siempre se
  conservan, la app no los maneja.
- `buscar` devuelve `osisAlmacen`, `osisMoneda` y `osisEsOverhaul`.

**Decisión del usuario (2026-12-21):** el bloqueo D7 (no cambiar cabecera ni quitar o bajar materiales ya pedidos a OSIS) **no** se
aplica en `editar` de la API: la OT de AMSYS y el pedido en OSIS son independientes y en OSIS queda el antecedente de lo pedido.
La web sí lo aplica.
