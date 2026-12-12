-- akdrilling: campos de OSIS en la OT (migración OrdenTrabajo_CamposOsis). Idempotente.
-- Requiere Osis_Catalogos (akdrilling-Osis_Catalogos.sql). Ver legacy/planes/PLAN-AKDRILLING-OSIS-OT-CAMPOS.md
START TRANSACTION;


DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261209162701_OrdenTrabajo_CamposOsis') THEN
    ALTER TABLE ordentrabajo ADD osiscausafalla character varying(50);
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261209162701_OrdenTrabajo_CamposOsis') THEN
    ALTER TABLE ordentrabajo ADD osisclaseot character varying(50);
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261209162701_OrdenTrabajo_CamposOsis') THEN
    ALTER TABLE ordentrabajo ADD osisclasificacionnivel character varying(50);
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261209162701_OrdenTrabajo_CamposOsis') THEN
    ALTER TABLE ordentrabajo ADD osisequipotrabajo character varying(50);
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261209162701_OrdenTrabajo_CamposOsis') THEN
    ALTER TABLE ordentrabajo ADD osisgrupoplaneamiento character varying(50);
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261209162701_OrdenTrabajo_CamposOsis') THEN
    ALTER TABLE ordentrabajo ADD osisnaturalezafalla character varying(50);
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261209162701_OrdenTrabajo_CamposOsis') THEN
    ALTER TABLE ordentrabajo ADD osisubicacion character varying(50);
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261209162701_OrdenTrabajo_CamposOsis') THEN
    UPDATE osis.catalogo_definicion SET habilitado = true WHERE tipo IN ('CLASE_OT','CAUSA_FALLA','NATURALEZA_FALLA','CLASIFICACION_NIVEL','UBICACION','EQUIPO_TRABAJO','GRUPO_PLANEAMIENTO');
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261209162701_OrdenTrabajo_CamposOsis') THEN
    INSERT INTO "__EFMigrationsHistory" ("MigrationId", "ProductVersion")
    VALUES ('20261209162701_OrdenTrabajo_CamposOsis', '8.0.11');
    END IF;
END $EF$;
COMMIT;

