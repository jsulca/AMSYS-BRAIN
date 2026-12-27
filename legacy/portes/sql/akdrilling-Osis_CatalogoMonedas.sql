-- akdrilling: catálogo MONEDA de OSIS (migración Osis_CatalogoMonedas). Idempotente.
-- Requiere akdrilling-Osis_Aprobadores.sql. Siembra soles y dólares; las demás llegan con AMSYS.OsisSync.exe --tipo MONEDA.
START TRANSACTION;


DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261227182715_Osis_CatalogoMonedas') THEN
    INSERT INTO osis.catalogo_definicion
        (tipo, nombre, ruta, campo_codigo, campo_descripcion, campo_descripcion_en,
         quitar_prefijo_codigo, codigos_no_seleccionables, validacion_estricta, destino_amsys, habilitado)
    VALUES
        ('MONEDA', 'Moneda', 'sistema/moneda/listar', 'Codigo', 'Descripcion', NULL, false, '{}', true, NULL, true)
    ON CONFLICT (tipo) DO NOTHING;

    INSERT INTO osis.catalogo_valor (tipo, codigo, descripcion)
    VALUES ('MONEDA', 'SO', 'SOLES'), ('MONEDA', 'DO', 'DOLARES AMERICANOS')
    ON CONFLICT (tipo, codigo) DO NOTHING;
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261227182715_Osis_CatalogoMonedas') THEN
    INSERT INTO "__EFMigrationsHistory" ("MigrationId", "ProductVersion")
    VALUES ('20261227182715_Osis_CatalogoMonedas', '8.0.11');
    END IF;
END $EF$;
COMMIT;

