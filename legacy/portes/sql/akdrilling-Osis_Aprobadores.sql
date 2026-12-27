-- akdrilling: catálogo APROBADOR de OSIS (migración Osis_Aprobadores). Idempotente.
-- Requiere akdrilling-Osis_Moneda.sql. Registra APROBADOR (tusersol con VerAprobadores=true) y corrige la ruta de
-- USUARIO_SOLICITANTE (OSIS exige ahora la compañía). Después: AMSYS.OsisSync.exe --tipo APROBADOR, para llenar la lista.
START TRANSACTION;


DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261227181715_Osis_Aprobadores') THEN
    INSERT INTO osis.catalogo_definicion
        (tipo, nombre, ruta, campo_codigo, campo_descripcion, campo_descripcion_en,
         quitar_prefijo_codigo, codigos_no_seleccionables, validacion_estricta, destino_amsys, habilitado)
    VALUES
        ('APROBADOR', 'Aprobador', 'mantto/tusersol/{idCia}?VerAprobadores=true', 'idUsersol', 'descriUsersol', NULL, false, '{}', true, NULL, true)
    ON CONFLICT (tipo) DO NOTHING;

    UPDATE osis.catalogo_definicion
    SET ruta = 'mantto/tusersol/{idCia}', nombre = 'Usuario solicitante'
    WHERE tipo = 'USUARIO_SOLICITANTE' AND ruta = 'mantto/tusersol';
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261227181715_Osis_Aprobadores') THEN
    INSERT INTO "__EFMigrationsHistory" ("MigrationId", "ProductVersion")
    VALUES ('20261227181715_Osis_Aprobadores', '8.0.11');
    END IF;
END $EF$;
COMMIT;

