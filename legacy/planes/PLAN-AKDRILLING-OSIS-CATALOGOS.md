# Plan: sincronización de catálogos de OSIS (akdrilling)

> Creado el 2026-12-08. Rama legacy `akdrilling` (último commit `3b9f084`). **Sólo akdrilling.**
> Estado: **implementado el 2026-12-09, commit `43cdb06`** (rama `akdrilling`, sin push) (ver sección 8). Falta probar contra OSIS QA
> (no se tiene la clave), aplicar en el servidor y probar Prioridad en el navegador.
> Origen: prompt «sincronización de catálogos de OSIS en AMSYS» (API QA `apiqas.akdsysnet.com`).

## 1. Lo que hay en el repo (verificado)

| Tema | Hallazgo | Consecuencia |
|---|---|---|
| Stack | .NET 8, EF Core 8 + Npgsql 8.0.11, capas Entidades → Configuraciones → Contextos → Repositorios → Servicios (interfaces) → Logicas | Seguir las mismas capas |
| BD / migraciones | 97 migraciones EF en `AMSYS.Contextos/Migrations`; todo en esquema `public`; scripts SQL idempotentes por rama en `legacy/portes/sql/akdrilling-*.sql` | Migración EF **y** script `akdrilling-Osis_Catalogos.sql` |
| Configuración | `appsettings.json` versionado con secretos (SendGrid, correo, token WhatsApp en código). `AppSettings` en Utilitarios vía `IOptions` | La clave de OSIS **no** va ahí: variable de entorno `Osis__Clave` |
| HTTP | Sólo un `new HttpClient()` en `Aviso.Controller.cs`. No hay `IHttpClientFactory` | Cliente tipado nuevo (`Microsoft.Extensions.Http`, paquete oficial) |
| Logging | `ILogger<T>` de Microsoft; sin Serilog | Igual; la consola registra a consola + `osis.sync_log` |
| Procesos de fondo | `AMSYS.DemonApp` es un script ad-hoc de carga Excel (rutas fijas) | **No reutilizarlo**: proyecto de consola nuevo |
| Pruebas | **No existe proyecto de pruebas** | Crear `AMSYS.Pruebas` (xUnit) |
| Catálogos locales | **Ya existen** `Prioridad`, `CausaFalla`, `TipoMantenimiento`, `CentroCosto` (Administración) y `Almacen` (Logística), todos por `EmpresaId` con `Id int`. `OrdenTrabajo` tiene FK `PrioridadId`, `TipoMantenimientoId`, `CentroCostoId`; `Aviso` tiene `PrioridadId`. `Prioridad` **no tiene `Codigo`** y tiene `HorasAtencion`/`DespuesDelDia` | Ver decisión D1: el diseño del prompt crea un catálogo **paralelo** que los formularios de OT no usan |
| OT ↔ externo | `OrdenTrabajo.CodigoExterno` ya existe | Útil a futuro (relación OT AMSYS ↔ OSIS, fuera de alcance) |
| `CausaFalla` | Se relaciona con `Confiabilidad`, **no** con OT ni Aviso | Para enviarla a OSIS hará falta un campo en OT (fuera de alcance, anotarlo) |

## 2. Mejoras sobre el prompt

1. **Relación con los catálogos que ya tiene AMSYS (D1).** Sin esto, la OT seguiría guardando `PrioridadId` local y al enviar a OSIS no habría código. Propuesta: `osis.*` es el espejo fiel (como pide el prompt) **más** una proyección opcional a la tabla local (`centrocosto.codigo = idCencosto`, etc.) por `EmpresaId`, para que formularios, reportes y OT existentes funcionen sin cambios.
2. **Reglas como datos, no código.** El `000` de Clase de OT va como columna `codigos_no_seleccionables text[]` en la definición, igual que `quitar_prefijo_codigo`. Así ningún catálogo necesita código propio.
3. **`datos jsonb`** en `catalogo_valor` con el elemento crudo: si mañana un catálogo trae más campos, ya están guardados sin resincronizar ni cambiar código.
4. **Validación no estricta para Centro de costo y Almacén.** OSIS acepta códigos que su propia API no lista (`100100`, `0001`): validar estricto rechazaría OT válidas. Columna `validacion_estricta bool` (false para esos dos hasta aclarar con OSIS); en modo no estricto `ExisteCodigoAsync` advierte pero no bloquea.
5. **Contadores reales.** `DO UPDATE ... WHERE (descripcion, descripcion_en, activo, datos) IS DISTINCT FROM (...)`: la 2.ª ejecución da 0 actualizados, no 192. Insertados vs actualizados con `xmax = 0`. `fecha_ultima_vez_visto` se actualiza aparte (siempre).
6. **Concurrencia.** Consola 02:00 + «sincronizar ahora» + `ExisteCodigoAsync` pueden coincidir: `pg_try_advisory_xact_lock(hashtext('osis:'||tipo))` por catálogo; si está tomado, se omite (no falla).
7. **Límite de resincronización en BD, no en memoria.** Columna `ultimo_intento_sync`; así el límite «una vez cada N minutos» vale para la web y la consola a la vez y sobrevive reinicios del IIS.
8. **Umbral en la primera carga.** Si hay 0 activos, el umbral no aplica (si no, nunca carga). Respuesta vacía siempre aborta.
9. **Códigos duplicados en la respuesta**: se detectan y se registra advertencia (gana el último); códigos con `trim`, sin cambiar mayúsculas.
10. **Token en la web**: caché en memoria hasta `exp` − 1 día (se lee el claim sin validar firma); en la consola, un login por ejecución. 401 → relogin una vez.
11. **Hora de Lima**: `schtasks /ST 02:00` usa la hora del servidor; el README indica verificar `tzutil /g` = `SA Pacific Standard Time`.
12. **Códigos de salida**: `0` todo OK, `1` algún catálogo ERROR/ABORTADO, `2` configuración o login fallido (nada se sincronizó).
13. **Logs de la consola bajo el Programador**: la salida se pierde; el README propone `cmd /c ... >> C:\Logs\osis-sync.log 2>&1`, y `osis.sync_log` es la fuente oficial.
14. **Aviso (fuera de alcance)**: `appsettings.json` de la rama tiene secretos versionados (SendGrid, correo, token de WhatsApp en `Aviso.Controller.cs`). Rotar en otra tarea (igual que MC-00 de eulen).

## 3. Decisiones (tomadas por el propietario el 2026-12-09)

- **D1 = a**: copia fiel en `osis.catalogo_valor` (una sola tabla genérica para todos los catálogos de OSIS, incluidos los que AMSYS no maneja) **más** traspaso a las tablas de AMSYS que ya existen (`destino_amsys`: `prioridad`, `tipomantenimiento`, `centrocosto`; `almacen` al habilitarlo).
- **D2 = a**: sólo el servicio `IOsisCatalogoServicio` registrado en la web, sin pantalla.
- **D3**: `IdCia = "01"`. El `EmpresaId` de AMSYS va en `Osis:EmpresaId` (**confirmar en el servidor**; la carga masiva de `AMSYS.DemonApp` usó `2`).
- **Causa de falla se omite**: queda registrada pero deshabilitada y sin destino (en AMSYS no está ligada a OT).
- **`prioridad.codigo`** nuevo, opcional (`varchar(20)`), con campo en Nuevo/Editar, columna y filtro en la lista y aviso de código repetido (como Tipo de mantenimiento).

## 4. Archivos (si D1 = a)

**Entidades** — `AMSYS.Entidades/Osis/`: `OsisCatalogoDefinicion.cs`, `OsisCatalogoValor.cs`, `OsisSyncLog.cs`, `OsisResultadoSync.cs` (enum OK/ERROR/ABORTADO), `Dtos/ResumenSincronizacion.cs`, `Dtos/ValidacionCodigo.cs`.
**Configuraciones** — `AMSYS.Configuraciones/Osis/*.Config.cs` con `ToTable("...", "osis")`.
**Contextos** — 3 `DbSet` en `AMSYSContexto` + migración `Osis_Catalogos` (esquema, tablas, índice `(tipo, activo)`, semilla de 11 definiciones con `InsertData`); + `Prioridad.Codigo varchar(20) null` si D1 = a.
**Utilitarios** — `OsisSettings.cs` (`BaseUrl`, `Usuario`, `Clave`, `IdCia`, `TimeoutSegundos`, `MinutosEntreResincronizaciones`, `EmpresaId`).
**Servicios** — `Osis/IOsisCatalogoServicio.cs`: `SincronizarAsync(string? tipo)`, `ListarActivosAsync(tipo)`, `ExisteCodigoAsync(tipo, codigo)`.
**Logicas** — `Osis/OsisCliente.cs` (login, GET con reintentos 3× backoff ante timeout/5xx, relogin ante 401, nunca registra clave ni token), `Osis/OsisMapeador.cs` (puro: JSON → valores según definición), `Osis/OsisCatalogoLogica.cs` (protección, transacción, upsert `unnest`, desactivación, bitácora), `Osis/OsisProyeccion.cs` (D1 = a; por tipo, conserva `HorasAtencion` y demás campos locales), `Osis/OsisExtensiones.cs` (`AddOsis(configuration)`).
**Consola nueva** — `AMSYS.OsisSync/` (`Program.cs`, `appsettings.json` con placeholder, `--tipo X`). Se agrega a `AMSYS.sln`.
**WebAdmin** — `Program.cs`: `services.AddOsis(configuration)`; `appsettings.json`: sección `Osis` con `Clave` vacía.
**Pruebas** — `AMSYS.Pruebas/` (xUnit): mapeo (prefijo de centro de costo con espacios extra, `000` no seleccionable, prioridad desordenada → listado por código, EN ausente, elementos sin código), cliente con `HttpMessageHandler` falso (login sin `Bearer`, 401 → relogin único, 5xx → reintentos, `{message}`), reglas de protección (vacío, no arreglo, < umbral, primera carga). Upsert real contra PostgreSQL: prueba manual con el script contra copia local (Docker 5433, como en oterra).
**README** — `AMSYS.OsisSync/README.md`: configuración (`setx /M Osis__Clave ...`), ejecución manual, `schtasks /Create /TN "AMSYS OSIS Sync" /SC DAILY /ST 02:00 /RU SYSTEM ...`, consultas de `osis.sync_log`, habilitar un catálogo con `UPDATE`.
**Brain** — `legacy/portes/sql/akdrilling-Osis_Catalogos.sql` (idempotente, `dotnet ef migrations script --idempotent`), bitácora en `clientes/akdrilling.md`, `ESTADO.md`.

## 5. Modelo (resumen)

- `osis.catalogo_definicion`: `tipo` PK, `nombre`, `ruta`, `campo_codigo`, `campo_descripcion`, `campo_descripcion_en`, `quitar_prefijo_codigo`, `codigos_no_seleccionables text[]`, `validacion_estricta`, `habilitado`, `umbral_minimo_pct` (50), `ultima_sync_ok`, `ultimo_intento_sync`, `registros_ultima_sync`.
- `osis.catalogo_valor`: PK (`tipo`, `codigo`), `descripcion`, `descripcion_en`, `datos jsonb`, `seleccionable`, `activo`, `fecha_creacion`, `fecha_actualizacion`, `fecha_ultima_vez_visto`; FK a definición; índice (`tipo`, `activo`).
- `osis.sync_log`: `id` identity, `tipo`, `inicio`, `fin`, `resultado`, `recibidos`, `insertados`, `actualizados`, `desactivados`, `mensaje`; índice (`tipo`, `inicio desc`).

## 6. Orden de trabajo

1. Entidades + configuración + migración + script SQL → aplicar en copia local.
2. `OsisMapeador` + pruebas.
3. `OsisCliente` + pruebas con handler falso.
4. `OsisCatalogoLogica` (sync, listar, validar) + pruebas de protección.
5. Proyección a tablas locales (si D1 = a).
6. Consola + README; registro en WebAdmin.
7. Ejecución contra QA: 5 / 14 / 8 / 192; 2.ª ejecución 0/0; habilitar `UBICACION` con `UPDATE`.
8. Commit en `akdrilling` (sin push), bitácora y `ESTADO.md`.

## 7. Fuera de alcance (recordatorio)

Crear/modificar OT en OSIS, tabla OT AMSYS ↔ OT OSIS (una OT AMSYS → varias OT OSIS), `tusersol`, `maquinasnivel`, `maquinas`, campo de causa de falla en OT, rotación de secretos existentes.

## 8. Implementación (2026-12-09, rama `akdrilling`, commit `43cdb06`, sin push)

- Migración `20261209045946_Osis_Catalogos` (esquema `osis`, 3 tablas, índices, semilla de 11 definiciones con `ON CONFLICT DO NOTHING`, `prioridad.codigo`). Script idempotente `legacy/portes/sql/akdrilling-Osis_Catalogos.sql` (requiere `Material_AgregarNroParte`), probado dos veces seguidas sin error.
- Código: `AMSYS.Entidades/Osis`, `AMSYS.Configuraciones/Osis`, `AMSYS.Repositorios/Osis` (SQL de upsert con `unnest`, desactivación, traspaso a tablas AMSYS, candado `pg_advisory_xact_lock` por catálogo), `AMSYS.Servicios/Osis`, `AMSYS.Logicas/Osis` (cliente HTTP tipado con caché de token, mapeador, protección, lógica, `AddOsis`), `AMSYS.Utilitarios/OsisSettings.cs`. Paquetes nuevos en Logicas: `Microsoft.Extensions.Http`, `Microsoft.Extensions.Options.ConfigurationExtensions` (8.x).
- Consola `AMSYS.OsisSync` (README con `setx`, `schtasks`, consultas de la bitácora). Códigos de salida 0/1/2 probados.
- Pruebas `AMSYS.Pruebas` (xUnit): 53 unitarias + 1 de integración con PostgreSQL (se activa con `AMSYS_PRUEBAS_PG`), las 54 en verde contra un PostgreSQL 16 desechable en Docker con las 98 migraciones aplicadas.
- La clave **no** está en el repo: `Osis__Clave` (variable de entorno). `appsettings.json` de WebAdmin y de la consola llevan la sección `Osis` con la clave vacía y `EmpresaId: 0`.

Pendientes: ejecutar contra OSIS QA (esperado 5 / 8 / 192), confirmar `EmpresaId`, aplicar el script en el servidor, publicar la consola y crear la tarea, prueba de Prioridad en el navegador, push. La clave para probar en local está en user-secrets de `AMSYS.OsisSync` (nunca en `appsettings.json`).
