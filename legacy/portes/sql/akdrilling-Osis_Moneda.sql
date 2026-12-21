-- akdrilling: moneda de la OT para OSIS (migración Osis_Moneda). Idempotente.
-- Requiere akdrilling-Osis_EsOverhaul.sql. ordentrabajo.osismoneda (varchar(2), SO = soles por defecto, DO = dólares).
START TRANSACTION;


DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261221141222_Osis_Moneda') THEN
    ALTER TABLE ordentrabajo ADD osismoneda character varying(2) NOT NULL DEFAULT 'SO';
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261221141222_Osis_Moneda') THEN
    INSERT INTO "__EFMigrationsHistory" ("MigrationId", "ProductVersion")
    VALUES ('20261221141222_Osis_Moneda', '8.0.11');
    END IF;
END $EF$;
COMMIT;


