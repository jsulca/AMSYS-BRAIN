-- akdrilling: almacén de OSIS en la OT (migración OrdenTrabajo_OsisAlmacen). Idempotente.
-- Requiere akdrilling-OrdenTrabajo_CamposOsis.sql. Copia el catálogo ALMACEN sólo a osis.catalogo_valor (sin tocar la tabla almacen).
START TRANSACTION;


DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261209185717_OrdenTrabajo_OsisAlmacen') THEN
    ALTER TABLE ordentrabajo ADD osisalmacen character varying(50);
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261209185717_OrdenTrabajo_OsisAlmacen') THEN
    UPDATE osis.catalogo_definicion SET habilitado = true, destino_amsys = NULL WHERE tipo = 'ALMACEN';
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261209185717_OrdenTrabajo_OsisAlmacen') THEN
    INSERT INTO "__EFMigrationsHistory" ("MigrationId", "ProductVersion")
    VALUES ('20261209185717_OrdenTrabajo_OsisAlmacen', '8.0.11');
    END IF;
END $EF$;
COMMIT;

