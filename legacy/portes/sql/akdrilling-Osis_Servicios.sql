-- akdrilling: catálogo SERVICIO de OSIS (migración Osis_Servicios). Idempotente.
-- Requiere akdrilling-Osis_Pedidos.sql. Registra el catálogo (maestro de materiales con SoloServicios=true, paginado),
-- habilitado: la sincronización diaria y el botón de Administración > Servicios alimentan la tabla servicio
-- (codigopersonalizado = código S… de OSIS). Requiere el código de la web y de AMSYS.OsisSync con paginación.
START TRANSACTION;


DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261218131458_Osis_Servicios') THEN
    INSERT INTO osis.catalogo_definicion
        (tipo, nombre, ruta, campo_codigo, campo_descripcion, campo_descripcion_en,
         quitar_prefijo_codigo, codigos_no_seleccionables, validacion_estricta, destino_amsys, habilitado)
    VALUES
        ('SERVICIO', 'Servicio', 'compras/material/listar-paginado/{idCia}/{pagina}/100?SoloServicios=true&OrdenarPor=Descripcion',
         'Codigo', 'Descripcion', NULL, false, '{}', true, 'servicio', true)
    ON CONFLICT (tipo) DO NOTHING;
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261218131458_Osis_Servicios') THEN
    INSERT INTO "__EFMigrationsHistory" ("MigrationId", "ProductVersion")
    VALUES ('20261218131458_Osis_Servicios', '8.0.11');
    END IF;
END $EF$;
COMMIT;

