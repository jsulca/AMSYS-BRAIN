# Prompt: sincronización de catálogos de OSIS en AMSYS

## Contexto

Trabajas en el repositorio de **AMSYS**, un sistema de mantenimiento que usa **PostgreSQL** y corre en un **VPS con Windows Server**. AMSYS se va a integrar con **OSIS** (ERP de AKD) mediante su API REST para crear órdenes de trabajo (OT). Antes de eso necesitamos tener en AMSYS una copia local de los catálogos (tablas maestras) de OSIS, sincronizada todos los días, para:

- mostrar los valores en los formularios de AMSYS sin depender de que OSIS esté disponible;
- **validar los códigos antes de enviarlos a OSIS** (OSIS no valida bien: aceptó códigos inexistentes al crear OT);
- usarlos en consultas y reportes de AMSYS.

Contexto futuro (no implementar ahora): una OT de AMSYS puede tener materiales y servicios, y generará **varias OT en OSIS**, porque cada OT de OSIS se convierte en una solicitud de pedido o de servicio. El diseño de esta tarea no debe impedir eso.

## Antes de escribir código

1. Explora el repositorio e identifica: lenguaje y versión (.NET esperado), acceso a datos (EF Core, Dapper, Npgsql directo), cómo se manejan las migraciones o scripts de base de datos, cómo se leen la configuración y los secretos, el logging y si ya existe algún proceso en segundo plano o tarea programada.
2. Sigue las convenciones que encuentres (nombres, estructura de carpetas, estilo). No agregues librerías nuevas si el repo ya tiene una equivalente.
3. Muéstrame un plan breve (archivos que vas a crear o modificar) antes de implementar.

## Alcance

**Sí:**
1. Esquema `osis` en PostgreSQL con:
   - una tabla de **definición de catálogos** (qué catálogos existen, su endpoint y cómo mapear sus campos), de modo que **agregar un catálogo nuevo sea insertar una fila, sin cambiar código**;
   - una tabla **genérica de valores** de catálogo;
   - una tabla de **bitácora** de sincronizaciones.
2. Sincronización **habilitada** para 4 catálogos: **Prioridad, Causa de falla, Tipo de mantenimiento y Centro de costo**.
3. **Registrados pero deshabilitados** (para habilitarlos después con un `UPDATE`): Clase de OT, Naturaleza de falla, Clasificación de nivel, Ubicación, Equipo de trabajo, Grupo de planeamiento y Almacén.
4. Una aplicación de consola que ejecuta la sincronización, pensada para el **Programador de tareas de Windows** (diario, 02:00 hora de Lima).
5. Un servicio reutilizable dentro de AMSYS para: sincronizar a demanda ("sincronizar ahora"), listar valores activos por catálogo y validar si un código existe (con resincronización única si no se encuentra).

**No (fuera de alcance):** crear/modificar OT en OSIS, la tabla de relación OT AMSYS ↔ OT OSIS, y los catálogos grandes `tusersol` (5,272 solicitantes), `maquinasnivel` (216 niveles con objetos anidados) y `maquinas`; esos irán en tablas propias en otra tarea.

## API de OSIS (ambiente QA)

- **URL base:** `https://apiqas.akdsysnet.com/api/` (todas las rutas son relativas a ella).
- **Compañía:** AMSYS siempre usa `idCia = "01"`.
- **Solo se usa QA por ahora.** No hay restricciones de red (IPs/VPN).
- Las respuestas de los catálogos son **arreglos JSON planos, sin paginación**.

### Autenticación

`POST usuario/verifica`, `Content-Type: application/json`

```json
{ "usuario": "amsysqas", "clave": "<desde configuración segura>", "flag": 0 }
```

- `flag: 0` devuelve solo el token (lo que necesitamos). `flag: 1` agrega un objeto `user`; no usarlo.
- Éxito: `{ "token": "eyJ0eXAiOiJKV1Qi..." }` → JWT HS256 con vigencia de **30 días** (claim `exp`).
- Error de credenciales: `{ "message": "Credenciales Incorrectas" }`. Detectar éxito por la presencia de `token`, no por `message`.
- **No existe endpoint de refresh**: renovar es volver a llamar al login. En la consola basta con un login por ejecución.
- Enviar el token en las demás llamadas en la cabecera **`Authorization: <token>`, tal cual, SIN prefijo `Bearer`**.
- No hace falta la cookie `connect.sid` que aparece en Postman.

### Formato de errores

Todas las APIs responden errores como `{ "message": "<texto>" }`: **400** para validación, **404** para recurso inexistente, y se espera **401** si el token no es válido o venció. En un 401, hacer login de nuevo **una sola vez** y reintentar.

### Catálogos (datos verificados en QA el 05/12/2026)

| Tipo (clave interna) | Ruta | Campo código | Campo descripción | Campo descripción EN | Registros en QA | Estado inicial |
|---|---|---|---|---|---|---|
| `PRIORIDAD` | `mantto/tprioridad` | `idTprioridad` | `descriTprioridadES` | `descriTprioridadEN` | 5 | habilitado |
| `CAUSA_FALLA` | `mantto/tcaufalla` | `idTcaufalla` | `descriTcaufallaES` | `descriTcaufallaEN` | 14 | habilitado |
| `TIPO_MANTENIMIENTO` | `mantto/tipomantto` | `idTipomantto` | `descriTipomanttoES` | `descriTipomanttoEN` | 8 | habilitado |
| `CENTRO_COSTO` | `mantto/centrocosto/{idCia}` | `idCencosto` | `descriCencosto` | — | 192 | habilitado |
| `CLASE_OT` | `mantto/tclaseot` | `idTclaseot` | `descriTclaseotES` | `descriTclaseotEN` | 21 | deshabilitado |
| `NATURALEZA_FALLA` | `mantto/tnatfalla` | `idTnatfalla` | `descriTnatfallaES` | `descriTnatfallaEN` | 5 | deshabilitado |
| `CLASIFICACION_NIVEL` | `mantto/tclasnivel` | `idClasnivel` | `descriClasnivelES` | `descriClasnivelEN` | 16 | deshabilitado |
| `UBICACION` | `mantto/tubicacion/{idCia}` | `idUbicacion` | `descriUbicacionES` | `descriUbicacionEN` | 99 | deshabilitado |
| `EQUIPO_TRABAJO` | `mantto/tequipotrab` | `idEquipotrabajo` | `descriEquipotrabajoES` | `descriEquipotrabajoEN` | 4 | deshabilitado |
| `GRUPO_PLANEAMIENTO` | `mantto/tgrupoplan` | `idGrupoplaneamiento` | `descriGrupoplaneamientoES` | `descriGrupoplaneamientoEN` | 2 | deshabilitado |
| `ALMACEN` | `mantto/talmacen/{idCia}` | `idAlmacen` | `descriAlmacen` | — | 105 | deshabilitado |

Atención: en la colección Postman de OSIS los nombres de `tclaseot`, `tusersol` y `tipomantto` están intercambiados. **Manda la ruta**, no el nombre de Postman (ya verificado con las respuestas).

### Ejemplos de respuesta (QA)

`GET mantto/tprioridad` (llega desordenado):
```json
[
  { "idTprioridad": "005", "descriTprioridadES": "PROXIMO MES", "descriTprioridadEN": "NEXT MONTH" },
  { "idTprioridad": "001", "descriTprioridadES": "MAQUINA PARADA", "descriTprioridadEN": "MACHINE DOWN" },
  { "idTprioridad": "002", "descriTprioridadES": "DENTRO DE 24 HORAS", "descriTprioridadEN": "WITHIN 24 HOURS" },
  { "idTprioridad": "003", "descriTprioridadES": "EN ESTA SEMANA", "descriTprioridadEN": "THIS WEEK" },
  { "idTprioridad": "004", "descriTprioridadES": "PROXIMA PARADA", "descriTprioridadEN": "NEXT SHUT DOWN" }
]
```

`GET mantto/tcaufalla` (extracto; desde `005` la descripción EN viene en español):
```json
[
  { "idTcaufalla": "001", "descriTcaufallaES": "FATIGA DE MATERIAL", "descriTcaufallaEN": "FATIGUE MATERIAL" },
  { "idTcaufalla": "003", "descriTcaufallaES": "DESGASTE PREMATURO", "descriTcaufallaEN": "BREAKAGE" },
  { "idTcaufalla": "005", "descriTcaufallaES": "CORTO CIRCUITO", "descriTcaufallaEN": "CORTO CIRCUITO" },
  { "idTcaufalla": "014", "descriTcaufallaES": "CONTAMINACION", "descriTcaufallaEN": "CONTAMINACION" }
]
```

`GET mantto/tipomantto`:
```json
[
  { "idTipomantto": "001", "descriTipomanttoES": "PREVENTIVO", "descriTipomanttoEN": "PREVENTIVE" },
  { "idTipomantto": "002", "descriTipomanttoES": "CORRECTIVO PROGRAMADO", "descriTipomanttoEN": "CORRECTIVO PROGRAMADO" },
  { "idTipomantto": "003", "descriTipomanttoES": "ROTURA", "descriTipomanttoEN": "BREAK DOWN" },
  { "idTipomantto": "004", "descriTipomanttoES": "SERVICIOS", "descriTipomanttoEN": "SERVICES" },
  { "idTipomantto": "005", "descriTipomanttoES": "GARANTIA", "descriTipomanttoEN": "WARRANTY" },
  { "idTipomantto": "006", "descriTipomanttoES": "MODIFICAR", "descriTipomanttoEN": "MODIFICATION" },
  { "idTipomantto": "007", "descriTipomanttoES": "OTRO", "descriTipomanttoEN": "OTHER" },
  { "idTipomantto": "008", "descriTipomanttoES": "CORRECTIVO NO PROGRAMADO", "descriTipomanttoEN": "CORRECTIVO NO PROGRAMADO" }
]
```

`GET mantto/centrocosto/01` (extracto; la descripción repite el código como prefijo):
```json
[
  { "idCencosto": "10AA1D0000", "descriCencosto": "10AA1D0000 - DIAMANTINA - ANGLO AMERICAN QUELLAVECO S.A." },
  { "idCencosto": "10AT1STBD02", "descriCencosto": "10AT1STBD02 - AK-D02 ANTAMINA - STAND BY" },
  { "idCencosto": "10MM6D0200", "descriCencosto": "10MM6D0200 - AK-D02 MANTENIMIENTO" },
  { "idCencosto": "10AT6WOR10", "descriCencosto": "10AT6WOR10 -   AK-WOR PUMP ANTAMINA - 010325-311225- CIA. MINERA ANTAMINA" }
]
```

`GET mantto/talmacen/01` (extracto; sin descripción EN, códigos alfanuméricos):
```json
[
  { "idAlmacen": "1002", "descriAlmacen": "Cautivas" },
  { "idAlmacen": "1014", "descriAlmacen": "Huarmey \"\"" },
  { "idAlmacen": "R003", "descriAlmacen": "ALMACEN REPARADOS ANTAMINA WW" }
]
```

Las demás tablas siguen el patrón `id<Tabla>` + `descri<Tabla>ES` + `descri<Tabla>EN`.

## Reglas de datos

- **Los códigos son texto**, nunca números: hay ceros a la izquierda (`001`, `00002915`) y alfanuméricos (`R003`, `10AT1STBD02`). Máximo observado: 11 caracteres.
- `descripcion` = descripción en **español** (o la única que exista), con `trim`. La EN se guarda solo como dato informativo (no es confiable).
- **Centro de costo:** quitar el prefijo `"<codigo> - "` de la descripción (puede haber espacios extra después del guion; usar trim). Si no empieza con el código, guardar tal cual.
- **Clase de OT:** el código `000` ("TODOS") es un valor de filtro, no una clase real: guardarlo, pero marcarlo para que no se ofrezca al crear OT (por ejemplo `seleccionable = false`).
- Prioridad llega desordenada: el listado para la UI ordena por código.
- No borrar nunca: un código que deja de venir se marca `activo = false` (puede estar referenciado en OT de AMSYS).
- Advertencia conocida: `centrocosto/01` y `talmacen/01` no traen todos los códigos que OSIS acepta (p. ej. `100100`, `0001`). Sincronizar lo que devuelve la API; está pendiente de aclarar con OSIS.

## Modelo de datos propuesto (PostgreSQL)

Ajusta tipos y nombres a la convención del repo, pero conserva la idea:

- `osis.catalogo_definicion` — una fila por catálogo: `tipo` (PK, p. ej. `PRIORIDAD`), `nombre`, `ruta` (con `{idCia}` como marcador), `campo_codigo`, `campo_descripcion`, `campo_descripcion_en` (nullable), `quitar_prefijo_codigo` (bool), `habilitado` (bool), `umbral_minimo_pct` (por defecto 50), `ultima_sync_ok` (timestamptz), `registros_ultima_sync` (int). **Sembrar las 11 filas de la tabla de catálogos** con su estado inicial.
- `osis.catalogo_valor` — PK (`tipo`, `codigo`): `descripcion`, `descripcion_en`, `seleccionable` (bool, default true), `activo` (bool), `fecha_creacion`, `fecha_actualizacion`, `fecha_ultima_vez_visto` (timestamptz). FK a `catalogo_definicion`. Índice por (`tipo`, `activo`).
- `osis.sync_log` — `id`, `tipo`, `inicio`, `fin`, `resultado` (OK / ERROR / ABORTADO), `recibidos`, `insertados`, `actualizados`, `desactivados`, `mensaje`.

## Algoritmo de sincronización

1. Leer los catálogos con `habilitado = true` (o uno específico si se pide).
2. Login una vez (`flag: 0`).
3. Para **cada catálogo, de forma aislada** (si uno falla, los demás siguen):
   1. `GET` a la ruta (reemplazando `{idCia}`), timeout 30 s; reintentos con backoff ante timeout/5xx (máx. 3); ante 401, relogin una vez.
   2. Mapear con los nombres de campo de la definición. Ignorar elementos sin código.
   3. **Protección:** si la respuesta no es un arreglo, viene vacía, o trae menos del `umbral_minimo_pct` % de los activos actuales, **abortar ese catálogo sin cambiar nada** y registrar `ABORTADO`.
   4. En **una transacción**: `INSERT ... ON CONFLICT (tipo, codigo) DO UPDATE` (reactivando si estaba inactivo), luego `UPDATE ... SET activo = false WHERE tipo = $1 AND activo AND codigo <> ALL($2)`.
   5. Actualizar `ultima_sync_ok` y `registros_ultima_sync`, y escribir en `sync_log`.
4. Nunca escribir en logs la clave ni el token.

## Ejecución

- **Consola** (`.exe`) para el Programador de tareas de Windows: sin argumentos sincroniza todos los habilitados; `--tipo PRIORIDAD` sincroniza uno. Código de salida `0` si todo OK, distinto de `0` si algún catálogo falló o se abortó.
- Incluir en el README el comando `schtasks` para crear la tarea diaria a las 02:00 (ejecutar aunque no haya sesión iniciada) y cómo revisar `osis.sync_log`.
- **Servicio en AMSYS** (reutilizable por la web y la consola):
  - `SincronizarAsync(tipo?)`
  - `ListarActivosAsync(tipo)` → solo activos y seleccionables, ordenados por código
  - `ExisteCodigoAsync(tipo, codigo)` → si no existe localmente, sincroniza ese catálogo **una vez** y vuelve a consultar (evitar resincronizar en bucle: como máximo una vez cada N minutos por catálogo)

## Configuración

Sección `Osis` (o la convención del repo): `BaseUrl`, `Usuario`, `Clave`, `IdCia` (`"01"`), `TimeoutSegundos`. **La clave no va en el repositorio**: leerla de variable de entorno o user-secrets/archivo fuera del repo. Pon un placeholder en el `appsettings` de ejemplo.

## Pruebas y criterios de aceptación

- Pruebas unitarias del mapeo y de la sincronización con un `HttpMessageHandler` simulado, usando como fixtures los ejemplos de este documento (incluido el prefijo de centro de costo, el `000` de clase OT y el orden desordenado de prioridad).
- Contra QA, la primera ejecución debe dejar activos: Prioridad **5**, Causa de falla **14**, Tipo de mantenimiento **8**, Centro de costo **192** (los números pueden variar si OSIS cambia datos).
- Una segunda ejecución sin cambios en OSIS: 0 insertados, 0 desactivados.
- Si un código desaparece de la respuesta: queda `activo = false`, no se borra.
- Respuesta vacía o error: el catálogo no cambia y queda `ABORTADO`/`ERROR` en `sync_log`.
- Habilitar un catálogo nuevo (p. ej. `UPDATE osis.catalogo_definicion SET habilitado = true WHERE tipo = 'UBICACION'`) funciona sin tocar código.

## Entregables

1. Migración o script SQL (esquema, tablas, índices y semilla de las 11 definiciones).
2. Código del cliente OSIS (login + GET con manejo de token y errores), del servicio de sincronización y de consulta/validación.
3. Proyecto de consola para el Programador de tareas.
4. Pruebas.
5. README breve: configuración, ejecución manual, tarea programada y cómo habilitar más catálogos.
