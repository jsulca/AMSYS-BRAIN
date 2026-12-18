-- akdrilling: solicitudes de servicio a OSIS (migración Osis_SolicitudServicio). Idempotente.
-- Requiere akdrilling-Osis_Servicios.sql. osis.pedido: tipo (MATERIAL/SERVICIO), proveedor, número y respuesta de la
-- solicitud; osis.pedido_item: material opcional, programacionservicio_id (FK SET NULL) y servicio_id, con un CHECK.
START TRANSACTION;


DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261218134716_Osis_SolicitudServicio') THEN
    ALTER TABLE osis.pedido_item ALTER COLUMN ordentrabajomaterial_id DROP NOT NULL;
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261218134716_Osis_SolicitudServicio') THEN
    ALTER TABLE osis.pedido_item ALTER COLUMN material_id DROP NOT NULL;
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261218134716_Osis_SolicitudServicio') THEN
    ALTER TABLE osis.pedido_item ADD programacionservicio_id integer;
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261218134716_Osis_SolicitudServicio') THEN
    ALTER TABLE osis.pedido_item ADD servicio_id integer;
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261218134716_Osis_SolicitudServicio') THEN
    ALTER TABLE osis.pedido ADD numero_solicitud character varying(30);
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261218134716_Osis_SolicitudServicio') THEN
    ALTER TABLE osis.pedido ADD proveedor_codigo character varying(20);
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261218134716_Osis_SolicitudServicio') THEN
    ALTER TABLE osis.pedido ADD proveedor_nombre character varying(300);
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261218134716_Osis_SolicitudServicio') THEN
    ALTER TABLE osis.pedido ADD respuesta_solicitud jsonb;
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261218134716_Osis_SolicitudServicio') THEN
    ALTER TABLE osis.pedido ADD tipo character varying(20) NOT NULL DEFAULT 'MATERIAL';
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261218134716_Osis_SolicitudServicio') THEN
    CREATE INDEX ix_pedido_item_programacionservicio ON osis.pedido_item (programacionservicio_id);
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261218134716_Osis_SolicitudServicio') THEN
    ALTER TABLE osis.pedido_item ADD CONSTRAINT "FK_pedido_item_programacionservicio_programacionservicio_id" FOREIGN KEY (programacionservicio_id) REFERENCES programacionservicio (id) ON DELETE SET NULL;
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261218134716_Osis_SolicitudServicio') THEN
    ALTER TABLE osis.pedido_item ADD CONSTRAINT ck_pedido_item_material_o_servicio
        CHECK (material_id IS NOT NULL OR servicio_id IS NOT NULL);
    END IF;
END $EF$;

DO $EF$
BEGIN
    IF NOT EXISTS(SELECT 1 FROM "__EFMigrationsHistory" WHERE "MigrationId" = '20261218134716_Osis_SolicitudServicio') THEN
    INSERT INTO "__EFMigrationsHistory" ("MigrationId", "ProductVersion")
    VALUES ('20261218134716_Osis_SolicitudServicio', '8.0.11');
    END IF;
END $EF$;
COMMIT;

