-- akdrilling: «Es overhaul» de la OT para OSIS (migración Osis_EsOverhaul). Idempotente.
-- Requiere akdrilling-Osis_SolicitudServicio.sql. ordentrabajo.osisesoverhaul (boolean, default false).
START TRANSACTION;


DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261218145015_Osis_EsOverhaul') THEN
    ALTER TABLE ordentrabajo ADD osisesoverhaul boolean NOT NULL DEFAULT FALSE;
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261218145015_Osis_EsOverhaul') THEN
    INSERT INTO "__EFMigrationsHistory" ("MigrationId", "ProductVersion")
    VALUES ('20261218145015_Osis_EsOverhaul', '8.0.11');
    END IF;
END $EF$;
COMMIT;

