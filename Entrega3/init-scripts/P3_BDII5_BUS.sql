-- ===========================================================================================
-- ENTREGA 3 - P3_BDII5_BUS.sql  (script unico autosuficiente, sin @@)
-- Proyecto BDII [[BUSSESS]] - BDII5_BDII_5::BUS
-- ===========================================================================================
-- Version de UN SOLO FICHERO de Main_ALUMNO.sql: mismo orden de ejecucion
-- (BUS -> Alters -> Inserts -> Indices -> Clusters -> VistasMaterializadas ->
-- Triggers -> Verificacion), pero sin includes @@ALUMNO/... para poder
-- lanzarlo en cualquier cliente (SQL*Plus, SQLcl, SQL Developer, hoja SQL).
--
-- REQUISITO: conectado como ALUMNO y con el paso de administracion hecho
-- (tablespaces ts_bus_* y privilegios del usuario ALUMNO -> SYS/Main_SYS.sql).
--
-- Reejecutable: se puede lanzar dos veces seguidas sin limpieza manual.
-- ===========================================================================================

SPOOL OFF
SET ECHO ON
SET FEEDBACK ON
SET SQLBLANKLINES ON
SET SERVEROUTPUT ON
SET LINESIZE 300
SET PAGESIZE 300


SHOW CON_NAME;
SHOW USER;
SET ECHO ON;
SET FEEDBACK ON;
SET SQLBLANKLINES ON;
SET SERVEROUTPUT ON;
SET LINESIZE 200;
SET PAGESIZE 100;
WHENEVER SQLERROR EXIT SQL.SQLCODE;

-- -------------------------------------------------------------------------------------------
-- 0. LIMPIEZA DE OBJETOS PREVIOS
-- Se incluyen los nombres antiguos (BUS_LLEVAPOR_PASAJERO) para poder migrar sin conflictos.
-- -------------------------------------------------------------------------------------------
BEGIN
    FOR r IN (
        SELECT table_name
        FROM user_tables
        WHERE table_name IN (
            'VIAJE_PARTICIONADO',
            'PROVEEDOR_SUMINISTRA_PIEZA',
            'MECANICO_REPARA_BUS', 'VIAJE_LLEVA_PASAJERO', 'BUS_LLEVAPOR_PASAJERO',
            'RUTA_PASAPOR_ESTACION', 'DEPENDIENTE_TRABAJA_GASOLINERA',
            'BONO', 'CARNET', 'DOCUMENTO_EMPLEADO', 'DOCUMENTO_BUS', 'PIEZA', 'PROVEEDOR',
            'BILLETE', 'VIAJE', 'BUS', 'RUTA', 'ESTACION_TELEFONO', 'ESTACION',
            'GASOLINERA', 'EMPRESA', 'PASAJERO', 'CLIENTE', 'MECANICO',
            'TALLER', 'CONDUCTOR', 'DEPENDIENTE', 'GERENTE', 'EMPLEADO'
        )
    ) LOOP
        EXECUTE IMMEDIATE 'DROP TABLE ' || r.table_name || ' CASCADE CONSTRAINTS PURGE';
    END LOOP;
END;
/

-- Elimina vistas antiguas para evitar definiciones obsoletas.
BEGIN
    FOR r IN (
        SELECT view_name
        FROM user_views
        WHERE view_name IN ('V_RESUMEN_VIAJES_BUS', 'V_PASAJEROS', 'V_PASAJEROS_ACTIVOS', 'V_PASAJERO_COMPLETA')
    ) LOOP
        EXECUTE IMMEDIATE 'DROP VIEW ' || r.view_name;
    END LOOP;
END;
/

-- -------------------------------------------------------------------------------------------
-- 0b. LIMPIEZA DE OBJETOS ET3 (P3/P4)
-- Necesario para que el script pueda ejecutarse dos veces seguidas: las MVs
-- dependen de las tablas base y las replicas _CL de los clusters, asi que se
-- eliminan ANTES que las tablas del bloque 0.
-- -------------------------------------------------------------------------------------------
BEGIN
    FOR r IN (
        SELECT mview_name
        FROM user_mviews
        WHERE mview_name IN ('MV_RESUMEN_VIAJES_BUS_P3', 'MV_VIAJES_POR_MES')
    ) LOOP
        EXECUTE IMMEDIATE 'DROP MATERIALIZED VIEW ' || r.mview_name;
    END LOOP;
END;
/

BEGIN
    FOR r IN (
        SELECT table_name
        FROM user_tables
        WHERE table_name IN (
            'RUTA_CL', 'RUTA_PASAPOR_ESTACION_CL',
            'EMPLEADO_CL', 'CONDUCTOR_CL', 'MECANICO_CL',
            'AUDITORIA_EMPLEADO_SALARIO'
        )
    ) LOOP
        EXECUTE IMMEDIATE 'DROP TABLE ' || r.table_name || ' CASCADE CONSTRAINTS PURGE';
    END LOOP;
END;
/

BEGIN
    FOR r IN (
        SELECT cluster_name
        FROM user_clusters
        WHERE cluster_name IN ('CL_RUTA_PASA', 'CL_EMPLEADO_SUB')
    ) LOOP
        EXECUTE IMMEDIATE 'DROP CLUSTER ' || r.cluster_name || ' INCLUDING TABLES';
    END LOOP;
END;
/

----------------------------------------------------------------------------------------------
-- 1. ENTIDADES FUERTES Y ESPECIALIZACIONES
----------------------------------------------------------------------------------------------

CREATE TABLE Empleado (
    NumEmpleado NUMBER(10) NOT NULL,
    Nombre VARCHAR2(50) NOT NULL,
    Salario NUMBER(10) NOT NULL,
    NumEmpleado_Supervisor NUMBER(10),
    TipoEmpleado VARCHAR2(20), -- 20 para admitir 'DEPENDIENTE' (11 caracteres)
    CONSTRAINT pk_empleado PRIMARY KEY (NumEmpleado) USING INDEX TABLESPACE ts_bus_indices,
    CONSTRAINT fk_empleado_supervisor FOREIGN KEY (NumEmpleado_Supervisor)
        REFERENCES Empleado(NumEmpleado),
    CONSTRAINT ck_empleado_salario CHECK (Salario > 0),
    CONSTRAINT ck_empleado_tipo CHECK (TipoEmpleado IN ('GERENTE','DEPENDIENTE','CONDUCTOR','MECANICO'))
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos;

CREATE TABLE Gerente (
    NumEmpleado NUMBER(10) NOT NULL,
    CONSTRAINT pk_gerente PRIMARY KEY (NumEmpleado) USING INDEX TABLESPACE ts_bus_indices,
    CONSTRAINT fk_gerente_empleado FOREIGN KEY (NumEmpleado)
        REFERENCES Empleado(NumEmpleado) ON DELETE CASCADE
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos;

CREATE TABLE Dependiente (
    NumEmpleado NUMBER(10) NOT NULL,
    CONSTRAINT pk_dependiente PRIMARY KEY (NumEmpleado) USING INDEX TABLESPACE ts_bus_indices,
    CONSTRAINT fk_dependiente_empleado FOREIGN KEY (NumEmpleado)
        REFERENCES Empleado(NumEmpleado) ON DELETE CASCADE
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos;

CREATE TABLE Conductor (
    NumEmpleado NUMBER(10) NOT NULL,
    CONSTRAINT pk_conductor PRIMARY KEY (NumEmpleado) USING INDEX TABLESPACE ts_bus_indices,
    CONSTRAINT fk_conductor_empleado FOREIGN KEY (NumEmpleado)
        REFERENCES Empleado(NumEmpleado) ON DELETE CASCADE
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos;

CREATE TABLE Taller (
    CodTaller NUMBER(10) NOT NULL,
    Telefono VARCHAR2(15),
    Direccion VARCHAR2(100),
    CONSTRAINT pk_taller PRIMARY KEY (CodTaller) USING INDEX TABLESPACE ts_bus_indices
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos;

CREATE TABLE Mecanico (
    NumEmpleado NUMBER(10) NOT NULL,
    CodTaller NUMBER(10) NOT NULL,
    CONSTRAINT pk_mecanico PRIMARY KEY (NumEmpleado) USING INDEX TABLESPACE ts_bus_indices,
    CONSTRAINT fk_mecanico_empleado FOREIGN KEY (NumEmpleado)
        REFERENCES Empleado(NumEmpleado) ON DELETE CASCADE,
    CONSTRAINT fk_mecanico_taller FOREIGN KEY (CodTaller)
        REFERENCES Taller(CodTaller)
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos;

CREATE TABLE Cliente (
    IdCliente NUMBER(10) NOT NULL,
    EmailContacto VARCHAR2(100),
    TipoCliente VARCHAR2(10),
    CONSTRAINT pk_cliente PRIMARY KEY (IdCliente) USING INDEX TABLESPACE ts_bus_indices,
    CONSTRAINT ck_cliente_tipo CHECK (TipoCliente IN ('PASAJERO','EMPRESA'))
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos;

CREATE TABLE Pasajero (
    IdCliente NUMBER(10) NOT NULL,
    Nombre VARCHAR2(50),
    Apellidos VARCHAR2(100),
    FechaNacimiento DATE,
    NombreCompleto VARCHAR2(151) GENERATED ALWAYS AS (Nombre || ' ' || Apellidos),
    CONSTRAINT pk_pasajero PRIMARY KEY (IdCliente) USING INDEX TABLESPACE ts_bus_indices,
    CONSTRAINT fk_pasajero_cliente FOREIGN KEY (IdCliente)
        REFERENCES Cliente(IdCliente) ON DELETE CASCADE
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos;

CREATE TABLE Empresa (
    IdCliente NUMBER(10) NOT NULL,
    NombreEmpresa VARCHAR2(50),
    DireccionFiscal VARCHAR2(100),
    CONSTRAINT pk_empresa PRIMARY KEY (IdCliente) USING INDEX TABLESPACE ts_bus_indices,
    CONSTRAINT fk_empresa_cliente FOREIGN KEY (IdCliente)
        REFERENCES Cliente(IdCliente) ON DELETE CASCADE
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos;

CREATE TABLE Gasolinera (
    CodGasolinera NUMBER(10) NOT NULL,
    CONSTRAINT pk_gasolinera PRIMARY KEY (CodGasolinera) USING INDEX TABLESPACE ts_bus_indices
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos;

CREATE TABLE Estacion (
    CodEstacion NUMBER(10) NOT NULL,
    CodGasolinera NUMBER(10),
    Ubicacion VARCHAR2(100),
    CONSTRAINT pk_estacion PRIMARY KEY (CodEstacion) USING INDEX TABLESPACE ts_bus_indices,
    CONSTRAINT fk_estacion_gasolinera FOREIGN KEY (CodGasolinera)
        REFERENCES Gasolinera(CodGasolinera)
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos;

CREATE TABLE Estacion_Telefono (
    CodEstacion NUMBER(10) NOT NULL,
    Telefono VARCHAR2(15) NOT NULL,
    CONSTRAINT pk_estacion_telefono PRIMARY KEY (CodEstacion, Telefono) USING INDEX TABLESPACE ts_bus_indices,
    CONSTRAINT fk_estacion_tfno FOREIGN KEY (CodEstacion)
        REFERENCES Estacion(CodEstacion) ON DELETE CASCADE
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos;

CREATE TABLE Ruta (
    IdRuta NUMBER(10) NOT NULL,
    Origen_Destino VARCHAR2(100) NOT NULL,
    TiempoEstimado NUMBER(5) NOT NULL,
    CONSTRAINT pk_ruta PRIMARY KEY (IdRuta) USING INDEX TABLESPACE ts_bus_indices,
    CONSTRAINT ck_ruta_tiempo CHECK (TiempoEstimado >= 0)
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos;

CREATE TABLE Bus (
    Matricula VARCHAR2(10) NOT NULL,
    Matricula_Sustituto VARCHAR2(10),
    NumEmpleado_Conductor NUMBER(10) NOT NULL,
    Modelo VARCHAR2(50),
    Estado VARCHAR2(20),
    plaza NUMBER(3),
    CONSTRAINT pk_bus PRIMARY KEY (Matricula) USING INDEX TABLESPACE ts_bus_indices,
    CONSTRAINT uk_bus_sustituto UNIQUE (Matricula_Sustituto)
        USING INDEX TABLESPACE ts_bus_indices,
    CONSTRAINT fk_bus_sustituto FOREIGN KEY (Matricula_Sustituto)
        REFERENCES Bus(Matricula),
    CONSTRAINT fk_bus_conductor FOREIGN KEY (NumEmpleado_Conductor)
        REFERENCES Conductor(NumEmpleado),
    CONSTRAINT ck_bus_estado CHECK (Estado IN ('OPERATIVO','EN REPARACION','FUERA DE SERVICIO')),
    CONSTRAINT ck_bus_plaza CHECK (plaza > 0),
    CONSTRAINT ck_bus_no_autosustituto CHECK (Matricula_Sustituto IS NULL OR Matricula_Sustituto <> Matricula)
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos;

CREATE TABLE Viaje (
    IdViaje NUMBER(10) GENERATED ALWAYS AS IDENTITY,
    Matricula VARCHAR2(10) NOT NULL,
    IdRuta NUMBER(10) NOT NULL,
    FechaHoraSalida TIMESTAMP NOT NULL,
    CONSTRAINT pk_viaje PRIMARY KEY (IdViaje) USING INDEX TABLESPACE ts_bus_indices,
    CONSTRAINT fk_viaje_bus FOREIGN KEY (Matricula) REFERENCES Bus(Matricula),
    CONSTRAINT fk_viaje_ruta FOREIGN KEY (IdRuta) REFERENCES Ruta(IdRuta)
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos;

CREATE TABLE Billete (
    CodBillete NUMBER(10) NOT NULL,
    Matricula_Bus VARCHAR2(10) NOT NULL,
    CONSTRAINT pk_billete PRIMARY KEY (CodBillete) USING INDEX TABLESPACE ts_bus_indices,
    CONSTRAINT fk_billete_bus FOREIGN KEY (Matricula_Bus) REFERENCES Bus(Matricula)
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos;

CREATE TABLE Proveedor (
    CIFProveedor VARCHAR2(9) NOT NULL,
    NomeProveedor VARCHAR2(50),
    CONSTRAINT pk_proveedor PRIMARY KEY (CIFProveedor) USING INDEX TABLESPACE ts_bus_indices
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos;

CREATE TABLE Pieza (
    CodPieza NUMBER(10) NOT NULL,
    Descripcion VARCHAR2(200),
    CONSTRAINT pk_pieza PRIMARY KEY (CodPieza) USING INDEX TABLESPACE ts_bus_indices
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos;

----------------------------------------------------------------------------------------------
-- 2. ENTIDADES DEBILES
----------------------------------------------------------------------------------------------

CREATE TABLE Carnet (
    NumEmpleado_Conductor NUMBER(10) NOT NULL,
    TipoCarnet VARCHAR2(10) NOT NULL,
    FechaCaducidad DATE,
    CONSTRAINT pk_carnet PRIMARY KEY (NumEmpleado_Conductor, TipoCarnet) USING INDEX TABLESPACE ts_bus_indices,
    CONSTRAINT fk_carnet_conductor FOREIGN KEY (NumEmpleado_Conductor)
        REFERENCES Conductor(NumEmpleado) ON DELETE CASCADE
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos;

CREATE TABLE Bono (
    IdCliente NUMBER(10) NOT NULL,
    NumBono NUMBER(10) NOT NULL,
    FechaCaducidad DATE,
    Saldo NUMBER(10),
    TipoBono VARCHAR2(20),
    DistanciaValidez NUMBER(10),
    CONSTRAINT pk_bono PRIMARY KEY (IdCliente, NumBono) USING INDEX TABLESPACE ts_bus_indices,
    CONSTRAINT fk_bono_cliente FOREIGN KEY (IdCliente)
        REFERENCES Cliente(IdCliente) ON DELETE CASCADE,
    CONSTRAINT ck_bono_saldo CHECK (Saldo > 0)
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos;

----------------------------------------------------------------------------------------------
-- 3. RELACIONES Y ENTIDADES ASOCIATIVAS
----------------------------------------------------------------------------------------------

CREATE TABLE Dependiente_Trabaja_Gasolinera (
    NumEmpleado_Dependiente NUMBER(10) NOT NULL,
    CodGasolinera NUMBER(10) NOT NULL,
    NumEmpleado_Gerente NUMBER(10),
    FechaInicio DATE DEFAULT SYSDATE,
    CONSTRAINT pk_dtg PRIMARY KEY (NumEmpleado_Dependiente) USING INDEX TABLESPACE ts_bus_indices,
    CONSTRAINT fk_dtg_dependiente FOREIGN KEY (NumEmpleado_Dependiente)
        REFERENCES Dependiente(NumEmpleado) ON DELETE CASCADE,
    CONSTRAINT fk_dtg_gasolinera FOREIGN KEY (CodGasolinera)
        REFERENCES Gasolinera(CodGasolinera),
    CONSTRAINT fk_dtg_gerente FOREIGN KEY (NumEmpleado_Gerente)
        REFERENCES Gerente(NumEmpleado)
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos;

CREATE TABLE Ruta_PasaPor_Estacion (
    IdRuta NUMBER(10) NOT NULL,
    CodEstacion NUMBER(10) NOT NULL,
    Fecha DATE DEFAULT SYSDATE NOT NULL,
    CONSTRAINT pk_ruta_pasa_estacion PRIMARY KEY (IdRuta, CodEstacion, Fecha) USING INDEX TABLESPACE ts_bus_indices,
    CONSTRAINT fk_pasa_estacion FOREIGN KEY (CodEstacion)
        REFERENCES Estacion(CodEstacion),
    CONSTRAINT fk_pasa_ruta FOREIGN KEY (IdRuta)
        REFERENCES Ruta(IdRuta)
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos;

CREATE TABLE Viaje_Lleva_Pasajero (
    IdViaje NUMBER(10) NOT NULL,
    IdCliente NUMBER(10) NOT NULL,
    CONSTRAINT pk_viaje_lleva_pasajero PRIMARY KEY (IdViaje, IdCliente) USING INDEX TABLESPACE ts_bus_indices,
    CONSTRAINT fk_lleva_viaje FOREIGN KEY (IdViaje)
        REFERENCES Viaje(IdViaje) ON DELETE CASCADE,
    CONSTRAINT fk_lleva_pasajero FOREIGN KEY (IdCliente)
        REFERENCES Pasajero(IdCliente) ON DELETE CASCADE
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos;

CREATE TABLE Mecanico_Repara_Bus (
    NumEmpleado_Mecanico NUMBER(10) NOT NULL,
    Matricula_Bus VARCHAR2(10) NOT NULL,
    FechaReparacion TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
    CONSTRAINT pk_mecanico_repara_bus PRIMARY KEY (NumEmpleado_Mecanico, Matricula_Bus, FechaReparacion) USING INDEX TABLESPACE ts_bus_indices,
    CONSTRAINT fk_repara_mecanico FOREIGN KEY (NumEmpleado_Mecanico)
        REFERENCES Mecanico(NumEmpleado),
    CONSTRAINT fk_repara_bus FOREIGN KEY (Matricula_Bus)
        REFERENCES Bus(Matricula)
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos;

CREATE TABLE Proveedor_Suministra_Pieza (
    CIFProveedor VARCHAR2(9) NOT NULL,
    CodPieza NUMBER(10) NOT NULL,
    CodTaller NUMBER(10) NOT NULL,
    Precio NUMBER(10),
    FechaSuministro DATE DEFAULT SYSTIMESTAMP NOT NULL,
    Cantidad NUMBER(5),
    CONSTRAINT pk_proveedor_suministra_pieza PRIMARY KEY (CIFProveedor, CodPieza, CodTaller, FechaSuministro) USING INDEX TABLESPACE ts_bus_indices,
    CONSTRAINT fk_sum_proveedor FOREIGN KEY (CIFProveedor)
        REFERENCES Proveedor(CIFProveedor),
    CONSTRAINT fk_sum_pieza FOREIGN KEY (CodPieza)
        REFERENCES Pieza(CodPieza),
    CONSTRAINT fk_sum_taller FOREIGN KEY (CodTaller)
        REFERENCES Taller(CodTaller),
    CONSTRAINT ck_sum_precio CHECK (Precio > 0),
    CONSTRAINT ck_sum_cantidad CHECK (Cantidad > 0)
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos;

----------------------------------------------------------------------------------------------
-- 4. ENTIDADES DOCUMENTALES (ET3 - BLOB en ts_bus_BLOB)
----------------------------------------------------------------------------------------------

CREATE TABLE Documento_Bus (
    IdDocumento NUMBER(10) NOT NULL,
    Matricula VARCHAR2(10) NOT NULL,
    TipoDocumento VARCHAR2(30),
    Contenido BLOB,
    FechaSubida TIMESTAMP DEFAULT SYSTIMESTAMP,
    CONSTRAINT pk_documento_bus PRIMARY KEY (IdDocumento) USING INDEX TABLESPACE ts_bus_indices,
    CONSTRAINT fk_doc_bus FOREIGN KEY (Matricula)
        REFERENCES Bus(Matricula) ON DELETE CASCADE
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos
LOB (Contenido) STORE AS SECUREFILE (
    TABLESPACE ts_bus_BLOB
    ENABLE STORAGE IN ROW
    CHUNK 8192
    NOCACHE
    LOGGING
);

-- Documentacion personal de los trabajadores. Los datos relacionales de la
-- ficha del empleado siguen en ts_bus_datos; el contenido binario (DNI,
-- contrato, nomina, titulo, certificado, foto) se aisla en ts_bus_BLOB.
CREATE TABLE Documento_Empleado (
    IdDocumento NUMBER(10) NOT NULL,
    NumEmpleado NUMBER(10) NOT NULL,
    TipoDocumento VARCHAR2(30) NOT NULL,
    NombreFichero VARCHAR2(200) NOT NULL,
    MimeType VARCHAR2(100),
    Contenido BLOB NOT NULL,
    FechaSubida TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
    CONSTRAINT pk_documento_empleado PRIMARY KEY (IdDocumento)
        USING INDEX TABLESPACE ts_bus_indices,
    CONSTRAINT fk_doc_empleado FOREIGN KEY (NumEmpleado)
        REFERENCES Empleado(NumEmpleado) ON DELETE CASCADE,
    CONSTRAINT ck_doc_empleado_tipo
        CHECK (TipoDocumento IN ('DNI','CONTRATO','NOMINA','TITULO','CERTIFICADO','FOTO'))
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos
LOB (Contenido) STORE AS SECUREFILE (
    TABLESPACE ts_bus_BLOB
    ENABLE STORAGE IN ROW
    CHUNK 8192
    NOCACHE
    LOGGING
);

----------------------------------------------------------------------------------------------
-- 5. TABLA PARTICIONADA (ET3 - datos historicos)
----------------------------------------------------------------------------------------------

CREATE TABLE Viaje_Particionado (
    IdViaje NUMBER(10) NOT NULL,
    Matricula VARCHAR2(10) NOT NULL,
    FechaSalida DATE NOT NULL,
    Precio NUMBER(6,2),
    CONSTRAINT pk_viaje_particionado PRIMARY KEY (IdViaje, FechaSalida)
        USING INDEX TABLESPACE ts_bus_indices
)
SEGMENT CREATION IMMEDIATE
PARTITION BY RANGE (FechaSalida) (
    PARTITION p_2024 VALUES LESS THAN (TO_DATE('2025-01-01','YYYY-MM-DD')) TABLESPACE ts_bus_datos,
    PARTITION p_2025 VALUES LESS THAN (TO_DATE('2026-01-01','YYYY-MM-DD')) TABLESPACE ts_bus_datos,
    PARTITION p_2026 VALUES LESS THAN (TO_DATE('2027-01-01','YYYY-MM-DD')) TABLESPACE ts_bus_datos,
    PARTITION p_historico VALUES LESS THAN (MAXVALUE) TABLESPACE ts_bus_hist
);

----------------------------------------------------------------------------------------------
-- 6. INDICES (todos en ts_bus_indices)
----------------------------------------------------------------------------------------------

CREATE INDEX idx_empleado_nombre ON Empleado(Nombre) TABLESPACE ts_bus_indices;
CREATE INDEX idx_empleado_supervisor ON Empleado(NumEmpleado_Supervisor) TABLESPACE ts_bus_indices;
CREATE INDEX idx_mecanico_taller ON Mecanico(CodTaller) TABLESPACE ts_bus_indices;
CREATE INDEX idx_estacion_gasolinera ON Estacion(CodGasolinera) TABLESPACE ts_bus_indices;
CREATE INDEX idx_ruta_origen_destino ON Ruta(Origen_Destino) TABLESPACE ts_bus_indices;
CREATE INDEX idx_bus_conductor ON Bus(NumEmpleado_Conductor) TABLESPACE ts_bus_indices;
CREATE INDEX idx_viaje_fecha ON Viaje(FechaHoraSalida) TABLESPACE ts_bus_indices;
CREATE INDEX idx_viaje_bus ON Viaje(Matricula) TABLESPACE ts_bus_indices;
CREATE INDEX idx_viaje_ruta ON Viaje(IdRuta) TABLESPACE ts_bus_indices;
CREATE INDEX idx_billete_bus ON Billete(Matricula_Bus) TABLESPACE ts_bus_indices;
CREATE INDEX idx_dtg_gasolinera ON Dependiente_Trabaja_Gasolinera(CodGasolinera) TABLESPACE ts_bus_indices;
CREATE INDEX idx_dtg_gerente ON Dependiente_Trabaja_Gasolinera(NumEmpleado_Gerente) TABLESPACE ts_bus_indices;
CREATE INDEX idx_rpe_estacion ON Ruta_PasaPor_Estacion(CodEstacion) TABLESPACE ts_bus_indices;
CREATE INDEX idx_vlp_pasajero ON Viaje_Lleva_Pasajero(IdCliente) TABLESPACE ts_bus_indices;
CREATE INDEX idx_mrb_bus ON Mecanico_Repara_Bus(Matricula_Bus) TABLESPACE ts_bus_indices;
CREATE INDEX idx_psp_pieza ON Proveedor_Suministra_Pieza(CodPieza) TABLESPACE ts_bus_indices;
CREATE INDEX idx_psp_taller ON Proveedor_Suministra_Pieza(CodTaller) TABLESPACE ts_bus_indices;
CREATE INDEX idx_documento_bus ON Documento_Bus(Matricula) TABLESPACE ts_bus_indices;
CREATE INDEX idx_documento_empleado ON Documento_Empleado(NumEmpleado) TABLESPACE ts_bus_indices;
CREATE INDEX idx_viaje_part_fecha ON Viaje_Particionado(FechaSalida) TABLESPACE ts_bus_indices;

----------------------------------------------------------------------------------------------
-- 7. VISTAS
----------------------------------------------------------------------------------------------

CREATE OR REPLACE VIEW v_resumen_viajes_bus AS
SELECT b.Matricula,
       r.IdRuta,
       v.IdViaje,
       v.FechaHoraSalida,
       COUNT(DISTINCT l.IdCliente) AS Total_Pasajeros
FROM Bus b
JOIN Viaje v ON b.Matricula = v.Matricula
JOIN Ruta r ON v.IdRuta = r.IdRuta
LEFT JOIN Viaje_Lleva_Pasajero l ON v.IdViaje = l.IdViaje
GROUP BY b.Matricula, r.IdRuta, v.IdViaje, v.FechaHoraSalida;

CREATE OR REPLACE VIEW v_pasajeros AS
SELECT IdCliente, Nombre, Apellidos, FechaNacimiento, NombreCompleto
FROM Pasajero;

----------------------------------------------------------------------------------------------
-- 8. TRIGGERS DE EXCLUSION (especializaciones disjuntas)
----------------------------------------------------------------------------------------------

CREATE OR REPLACE TRIGGER trg_conductor_exclusivo
BEFORE INSERT OR UPDATE ON Conductor
FOR EACH ROW
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count FROM Gerente WHERE NumEmpleado = :NEW.NumEmpleado;
    IF v_count > 0 THEN
        RAISE_APPLICATION_ERROR(-20001, 'El empleado ya es Gerente: especializacion disjunta.');
    END IF;
    SELECT COUNT(*) INTO v_count FROM Dependiente WHERE NumEmpleado = :NEW.NumEmpleado;
    IF v_count > 0 THEN
        RAISE_APPLICATION_ERROR(-20002, 'El empleado ya es Dependiente: especializacion disjunta.');
    END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_gerente_exclusivo
BEFORE INSERT OR UPDATE ON Gerente
FOR EACH ROW
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count FROM Conductor WHERE NumEmpleado = :NEW.NumEmpleado;
    IF v_count > 0 THEN
        RAISE_APPLICATION_ERROR(-20003, 'El empleado ya es Conductor: especializacion disjunta.');
    END IF;
    SELECT COUNT(*) INTO v_count FROM Dependiente WHERE NumEmpleado = :NEW.NumEmpleado;
    IF v_count > 0 THEN
        RAISE_APPLICATION_ERROR(-20004, 'El empleado ya es Dependiente: especializacion disjunta.');
    END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_dependiente_exclusivo
BEFORE INSERT OR UPDATE ON Dependiente
FOR EACH ROW
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count FROM Conductor WHERE NumEmpleado = :NEW.NumEmpleado;
    IF v_count > 0 THEN
        RAISE_APPLICATION_ERROR(-20005, 'El empleado ya es Conductor: especializacion disjunta.');
    END IF;
    SELECT COUNT(*) INTO v_count FROM Gerente WHERE NumEmpleado = :NEW.NumEmpleado;
    IF v_count > 0 THEN
        RAISE_APPLICATION_ERROR(-20006, 'El empleado ya es Gerente: especializacion disjunta.');
    END IF;
END;
/

----------------------------------------------------------------------------------------------
-- 9. COMENTARIOS DE DICCIONARIO (visibles en USER_TAB_COMMENTS)
----------------------------------------------------------------------------------------------

COMMENT ON TABLE Empleado IS 'Datos laborales comunes de todo el personal.';
COMMENT ON TABLE Gerente IS 'Especializacion disjunta de Empleado con funciones de direccion.';
COMMENT ON TABLE Dependiente IS 'Especializacion disjunta de Empleado que trabaja en una gasolinera.';
COMMENT ON TABLE Conductor IS 'Especializacion disjunta de Empleado habilitado para conducir.';
COMMENT ON TABLE Taller IS 'Taller de mantenimiento de la red de autobuses.';
COMMENT ON TABLE Mecanico IS 'Especializacion solapada de Empleado asignada a un taller.';
COMMENT ON TABLE Cliente IS 'Cliente persona fisica o empresa.';
COMMENT ON TABLE Pasajero IS 'Categoria disjunta de Cliente para personas fisicas.';
COMMENT ON TABLE Empresa IS 'Categoria disjunta de Cliente para personas juridicas.';
COMMENT ON TABLE Gasolinera IS 'Empresa suministradora de combustible.';
COMMENT ON TABLE Estacion IS 'Parada de la red de autobuses.';
COMMENT ON TABLE Estacion_Telefono IS 'Telefonos de contacto de una estacion (atributo multivalorado).';
COMMENT ON TABLE Ruta IS 'Trayecto con origen, destino y tiempo estimado.';
COMMENT ON TABLE Bus IS 'Autobus de la flota.';
COMMENT ON TABLE Viaje IS 'Servicio concreto de un bus sobre una ruta.';
COMMENT ON TABLE Billete IS 'Titulo de transporte emitido para un bus.';
COMMENT ON TABLE Proveedor IS 'Empresa que suministra piezas.';
COMMENT ON TABLE Pieza IS 'Repuesto o material de mantenimiento.';
COMMENT ON TABLE Carnet IS 'Carnet profesional de un conductor (entidad debil).';
COMMENT ON TABLE Bono IS 'Bono de transporte de un cliente (entidad debil).';
COMMENT ON TABLE Dependiente_Trabaja_Gasolinera IS 'Asignacion de dependiente a gasolinera y gerente supervisor.';
COMMENT ON TABLE Ruta_PasaPor_Estacion IS 'Estaciones por las que pasa cada ruta.';
COMMENT ON TABLE Viaje_Lleva_Pasajero IS 'Pasajeros que viajan en cada viaje (N:M).';
COMMENT ON TABLE Mecanico_Repara_Bus IS 'Historial de reparaciones de buses por mecanicos.';
COMMENT ON TABLE Proveedor_Suministra_Pieza IS 'Relacion ternaria de suministro de piezas a talleres.';
COMMENT ON TABLE Documento_Bus IS 'Documentacion digital asociada a un bus (LOB en ts_bus_BLOB).';
COMMENT ON TABLE Documento_Empleado IS 'Documentacion personal de un trabajador (LOB en ts_bus_BLOB).';
COMMENT ON TABLE Viaje_Particionado IS 'Historico de viajes particionado por rango de fecha.';

----------------------------------------------------------------------------------------------
-- 10. VERIFICACION DEL DICCIONARIO DE DATOS
----------------------------------------------------------------------------------------------

PROMPT ============================================================
PROMPT Tablas, tablespaces y estado
PROMPT ============================================================
SELECT table_name, tablespace_name, status
FROM user_tables
ORDER BY table_name;

PROMPT ============================================================
PROMPT Indices y tablespaces
PROMPT ============================================================
SELECT index_name, table_name, tablespace_name, status
FROM user_indexes
ORDER BY table_name, index_name;

PROMPT ============================================================
PROMPT Particiones de Viaje_Particionado
PROMPT ============================================================
SELECT table_name, partition_name, tablespace_name, num_rows
FROM user_tab_partitions
WHERE table_name = 'VIAJE_PARTICIONADO'
ORDER BY partition_position;

PROMPT ============================================================
PROMPT Columnas LOB y su tablespace
PROMPT ============================================================
SELECT table_name, column_name, segment_name, tablespace_name, chunk, cache
FROM user_lobs
ORDER BY table_name, column_name;

PROMPT ============================================================
PROMPT Segmentos LOB ubicados en ts_bus_BLOB
PROMPT ============================================================
SELECT segment_name, segment_type, tablespace_name, bytes, blocks, extents
FROM user_segments
WHERE tablespace_name = 'TS_BUS_BLOB'
ORDER BY segment_name;

PROMPT ============================================================
PROMPT Restricciones
PROMPT ============================================================
SELECT table_name, constraint_name, constraint_type, status
FROM user_constraints
ORDER BY table_name, constraint_type, constraint_name;

COMMIT;

-- ===========================================================================================
-- ENTREGA 3 (base ET3) - NORMALIZACION DE NOMBRES DE RESTRICCIONES
-- Proyecto BDII [[BUSSESS]] - BDII5_BDII_5::BUS
-- ===========================================================================================
-- Ejecutar como ALUMNO despues de BUS.sql.
--
-- En esta entrega todas las PK/UK/FK/CHECK se crean con nombre explicito
-- (pk_*, uk_*, fk_*, ck_*), por lo que este script no deberia encontrar
-- ninguna restriccion autogenerada SYS_C%. Se mantiene como red de seguridad
-- para esquemas antiguos o creados sin nombres.
-- ===========================================================================================

SET ECHO ON;
SET FEEDBACK ON;
SET SERVEROUTPUT ON;

DECLARE
    v_sql     VARCHAR2(500);
    v_new     VARCHAR2(128);
    v_exists  NUMBER;
    v_changes NUMBER := 0;
BEGIN
    FOR r IN (
        SELECT table_name, constraint_name, constraint_type
        FROM user_constraints
        WHERE constraint_name LIKE 'SYS_C%'
          AND constraint_type IN ('P', 'U')
        ORDER BY table_name, constraint_type
    ) LOOP
        IF r.constraint_type = 'P' THEN
            v_new := 'PK_' || SUBSTR(r.table_name, 1, 26);
        ELSE
            v_new := 'UK_' || SUBSTR(r.table_name, 1, 26);
        END IF;

        -- Evitar colisiones si el nombre ya existe en el esquema.
        SELECT COUNT(*) INTO v_exists
        FROM user_constraints
        WHERE constraint_name = v_new;

        IF v_exists = 0 THEN
            v_sql := 'ALTER TABLE "' || r.table_name || '" RENAME CONSTRAINT "' ||
                     r.constraint_name || '" TO "' || v_new || '"';
            DBMS_OUTPUT.PUT_LINE('Ejecutando: ' || v_sql);
            EXECUTE IMMEDIATE v_sql;
            v_changes := v_changes + 1;
        ELSE
            DBMS_OUTPUT.PUT_LINE('Omitido ' || r.constraint_name ||
                                 ': ya existe ' || v_new);
        END IF;
    END LOOP;

    IF v_changes = 0 THEN
        DBMS_OUTPUT.PUT_LINE('No hay restricciones SYS_C% que renombrar.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Restricciones renombradas: ' || v_changes);
    END IF;
END;
/

-- ET3: las sentencias ALTER SYSTEM se han movido a
-- ../SYS/ConfiguracionSistema.sql (las ejecuta SYS en Main_SYS.sql);
-- ALUMNO no tiene privilegio para modificar parametros del sistema.

PROMPT ============================================================
PROMPT Restricciones autogeneradas restantes (deberia estar vacio)
PROMPT ============================================================
SELECT table_name, constraint_name, constraint_type
FROM user_constraints
WHERE constraint_name LIKE 'SYS_C%'
  -- Los NOT NULL siempre los nombra Oracle (SYS_C%): no son nombres pendientes.
  AND NOT (constraint_type = 'C' AND search_condition_vc LIKE '%IS NOT NULL')
ORDER BY table_name;

COMMIT;

-- ===========================================================================================
-- CAPTURA 04 - CARGA DE DATOS, PRUEBAS Y REUBICACION FISICA
-- Proyecto BDII [[BUSSESS]] - BDII5_BDII_5::BUS
-- ===========================================================================================
-- Ejecutar como ALUMNO despues de BUS.sql.
-- ===========================================================================================

SET ECHO ON;
SET FEEDBACK ON;
SET SQLBLANKLINES ON;
SET SERVEROUTPUT ON;
SET LINESIZE 500;
SET PAGESIZE 300;
WHENEVER SQLERROR EXIT SQL.SQLCODE;

-- -------------------------------------------------------------------------------------------
--  MAPA DE EXTENSIONES ANTES DE LA CARGA (evidencia para la memoria)
-- -------------------------------------------------------------------------------------------
-- ==========================
PROMPT Mapa de extensiones ANTES de la carga
-- ==================================================================================================
SELECT tablespace_name, segment_name, segment_type, bytes, blocks, extents
FROM user_segments
WHERE tablespace_name LIKE 'TS_BUS%'
ORDER BY tablespace_name, segment_type, segment_name;

-- -------------------------------------------------------------------------------------------
-- CARGA DE DATOS VALIDOS
-- -------------------------------------------------------------------------------------------

-- Empleados: 1 conductor, 2 gerente, 3 dependiente, 4 mecanico, 5 empleado base
INSERT INTO Empleado (NumEmpleado, Nombre, Salario, NumEmpleado_Supervisor, TipoEmpleado)
VALUES (1, 'Carlos Gomez', 2500, NULL, 'CONDUCTOR');
INSERT INTO Empleado (NumEmpleado, Nombre, Salario, NumEmpleado_Supervisor, TipoEmpleado)
VALUES (2, 'Marta Lopez', 3200, NULL, 'GERENTE');
INSERT INTO Empleado (NumEmpleado, Nombre, Salario, NumEmpleado_Supervisor, TipoEmpleado)
VALUES (3, 'Luis Perez', 1800, 2, 'DEPENDIENTE');
INSERT INTO Empleado (NumEmpleado, Nombre, Salario, NumEmpleado_Supervisor, TipoEmpleado)
VALUES (4, 'Ana Torres', 2200, NULL, 'MECANICO');
INSERT INTO Empleado (NumEmpleado, Nombre, Salario, NumEmpleado_Supervisor, TipoEmpleado)
VALUES (5, 'Pedro Diaz', 2000, 2, NULL);

INSERT INTO Conductor (NumEmpleado) VALUES (1);
INSERT INTO Gerente (NumEmpleado) VALUES (2);
INSERT INTO Dependiente (NumEmpleado) VALUES (3);

INSERT INTO Taller (CodTaller, Telefono, Direccion)
VALUES (1, '+34981123456', 'Poligono Industrial, Santiago');

INSERT INTO Mecanico (NumEmpleado, CodTaller) VALUES (4, 1);

INSERT INTO Carnet (NumEmpleado_Conductor, TipoCarnet, FechaCaducidad)
VALUES (1, 'D1', TO_DATE('2030-12-31','YYYY-MM-DD'));

INSERT INTO Gasolinera (CodGasolinera) VALUES (10);

INSERT INTO Estacion (CodEstacion, CodGasolinera, Ubicacion)
VALUES (100, 10, 'Estacion Central, Santiago');
INSERT INTO Estacion (CodEstacion, CodGasolinera, Ubicacion)
VALUES (101, NULL, 'Parada Aeropuerto');

INSERT INTO Estacion_Telefono (CodEstacion, Telefono) VALUES (100, '981123456');
INSERT INTO Estacion_Telefono (CodEstacion, Telefono) VALUES (100, '981654321');

INSERT INTO Ruta (IdRuta, Origen_Destino, TiempoEstimado)
VALUES (101, 'Santiago - A Coruna', 45);

INSERT INTO Bus (Matricula, Matricula_Sustituto, NumEmpleado_Conductor, Modelo, Estado, plaza)
VALUES ('1234-ABC', NULL, 1, 'Volvo 9700', 'OPERATIVO', 55);
INSERT INTO Bus (Matricula, Matricula_Sustituto, NumEmpleado_Conductor, Modelo, Estado, plaza)
VALUES ('5678-DEF', '1234-ABC', 1, 'Mercedes Tourismo', 'OPERATIVO', 50);

INSERT INTO Cliente (IdCliente, EmailContacto, TipoCliente)
VALUES (50, 'juan.perez@email.com', 'PASAJERO');
INSERT INTO Cliente (IdCliente, EmailContacto, TipoCliente)
VALUES (60, 'compras@empresa.com', 'EMPRESA');

INSERT INTO Pasajero (IdCliente, Nombre, Apellidos, FechaNacimiento)
VALUES (50, 'Juan', 'Perez Garcia', TO_DATE('1998-05-15','YYYY-MM-DD'));

INSERT INTO Empresa (IdCliente, NombreEmpresa, DireccionFiscal)
VALUES (60, 'Transportes Galicia S.L.', 'Rua Nova 10, Santiago');

INSERT INTO Bono (IdCliente, NumBono, FechaCaducidad, Saldo, TipoBono, DistanciaValidez)
VALUES (50, 1, TO_DATE('2027-12-31','YYYY-MM-DD'), 50, 'MENSUAL', 100);

INSERT INTO Dependiente_Trabaja_Gasolinera
    (NumEmpleado_Dependiente, CodGasolinera, NumEmpleado_Gerente, FechaInicio)
VALUES (3, 10, 2, TO_DATE('2025-01-15','YYYY-MM-DD'));

INSERT INTO Ruta_PasaPor_Estacion (IdRuta, CodEstacion, Fecha)
VALUES (101, 100, TO_DATE('2026-01-01','YYYY-MM-DD'));

INSERT INTO Proveedor (CIFProveedor, NomeProveedor) VALUES ('A12345678', 'Repuestos Bus');
INSERT INTO Pieza (CodPieza, Descripcion) VALUES (500, 'Filtro de aceite');
INSERT INTO Proveedor_Suministra_Pieza
    (CIFProveedor, CodPieza, CodTaller, Precio, FechaSuministro, Cantidad)
VALUES ('A12345678', 500, 1, 12.50, TO_DATE('2026-01-10','YYYY-MM-DD'), 20);

INSERT INTO Documento_Bus (IdDocumento, Matricula, TipoDocumento, Contenido, FechaSubida)
VALUES (1, '1234-ABC', 'ITV', HEXTORAW('4954562032303236'), SYSTIMESTAMP);

-- -------------------------------------------------------------------------------------------
-- DOCUMENTACION PERSONAL DE TRABAJADORES (BLOB en ts_bus_BLOB)
-- -------------------------------------------------------------------------------------------
INSERT INTO Documento_Empleado
    (IdDocumento, NumEmpleado, TipoDocumento, NombreFichero, MimeType, Contenido, FechaSubida)
VALUES
    (1, 1, 'DNI', 'dni_carlos.pdf', 'application/pdf',
     HEXTORAW('255044462D312E340A25C3A4C3B6C3BC'), SYSTIMESTAMP);

INSERT INTO Documento_Empleado
    (IdDocumento, NumEmpleado, TipoDocumento, NombreFichero, MimeType, Contenido, FechaSubida)
VALUES
    (2, 1, 'FOTO', 'foto_carlos.jpg', 'image/jpeg',
     HEXTORAW('FFD8FFE000104A46494600010100000100010000'), SYSTIMESTAMP);

INSERT INTO Documento_Empleado
    (IdDocumento, NumEmpleado, TipoDocumento, NombreFichero, MimeType, Contenido, FechaSubida)
VALUES
    (3, 2, 'CONTRATO', 'contrato_marta.pdf', 'application/pdf',
     HEXTORAW('255044462D312E340A25454F46'), SYSTIMESTAMP);

INSERT INTO Documento_Empleado
    (IdDocumento, NumEmpleado, TipoDocumento, NombreFichero, MimeType, Contenido, FechaSubida)
VALUES
    (4, 4, 'TITULO', 'titulo_mecanico_ana.pdf', 'application/pdf',
     HEXTORAW('255044462D312E340A2525454F46'), SYSTIMESTAMP);

-- Documento de mayor tamano (128 KB) para que Oracle lo almacene fuera de la
-- fila y cree extensiones propias en ts_bus_BLOB.
DECLARE
    v_blob  BLOB;
    v_chunk RAW(32767) := UTL_RAW.CAST_TO_RAW(RPAD('BUS', 32767, 'X'));
BEGIN
    INSERT INTO Documento_Empleado
        (IdDocumento, NumEmpleado, TipoDocumento, NombreFichero, MimeType, Contenido, FechaSubida)
    VALUES
        (5, 3, 'NOMINA', 'nomina_luis_2026.pdf', 'application/pdf',
         EMPTY_BLOB(), SYSTIMESTAMP)
    RETURNING Contenido INTO v_blob;

    FOR i IN 1..4 LOOP
        DBMS_LOB.WRITEAPPEND(v_blob, UTL_RAW.LENGTH(v_chunk), v_chunk);
    END LOOP;
END;
/

-- -------------------------------------------------------------------------------------------
--  VIAJES (IdViaje es GENERATED ALWAYS AS IDENTITY: no se inserta explicitamente)
-- -------------------------------------------------------------------------------------------
DECLARE
    v_id_viaje NUMBER(10);
BEGIN
    INSERT INTO Viaje (Matricula, IdRuta, FechaHoraSalida)
    VALUES ('1234-ABC', 101, TIMESTAMP '2026-02-01 08:30:00')
    RETURNING IdViaje INTO v_id_viaje;

    INSERT INTO Viaje_Lleva_Pasajero (IdViaje, IdCliente) VALUES (v_id_viaje, 50);
END;
/

DECLARE
    v_id_viaje NUMBER(10);
BEGIN
    INSERT INTO Viaje (Matricula, IdRuta, FechaHoraSalida)
    VALUES ('5678-DEF', 101, TIMESTAMP '2026-02-01 10:00:00')
    RETURNING IdViaje INTO v_id_viaje;

    INSERT INTO Viaje_Lleva_Pasajero (IdViaje, IdCliente) VALUES (v_id_viaje, 50);
END;
/

INSERT INTO Billete (CodBillete, Matricula_Bus) VALUES (9001, '1234-ABC');
INSERT INTO Billete (CodBillete, Matricula_Bus) VALUES (9002, '5678-DEF');

-- -------------------------------------------------------------------------------------------
-- VOLUMEN PARA EL ANALISIS P3
-- El enunciado exige "al menos una tabla de detalle utilizada en el analisis
-- con 10.000 filas". Se cargan 10.000 viajes extra en Viaje (tabla de detalle
-- de la ficha I1) de forma REPETIBLE: mismo INSERT..SELECT determinista en
-- cada reconstruccion de la carga (2 buses alternos, fechas repartidas entre
-- 2025 y 2026 para poder filtrar pocas o muchas filas).
-- -------------------------------------------------------------------------------------------
INSERT INTO Viaje (Matricula, IdRuta, FechaHoraSalida)
SELECT CASE WHEN MOD(LEVEL, 2) = 0 THEN '1234-ABC' ELSE '5678-DEF' END,
       101,
       TIMESTAMP '2025-01-01 00:00:00' + NUMTODSINTERVAL(LEVEL * 30, 'MINUTE')
FROM dual
CONNECT BY LEVEL <= 10000;

SELECT COUNT(*) AS viajes_totales FROM Viaje;

INSERT INTO Mecanico_Repara_Bus (NumEmpleado_Mecanico, Matricula_Bus, FechaReparacion)
VALUES (4, '1234-ABC', TIMESTAMP '2026-01-20 09:00:00');

-- -------------------------------------------------------------------------------------------
-- HISTORICO PARTICIONADO (una fila por cada particion: p_2024, p_2025, p_2026 y p_historico)
-- -------------------------------------------------------------------------------------------
INSERT INTO Viaje_Particionado (IdViaje, Matricula, FechaSalida, Precio)
VALUES (1, '1234-ABC', TO_DATE('2025-06-15','YYYY-MM-DD'), 12.50);
INSERT INTO Viaje_Particionado (IdViaje, Matricula, FechaSalida, Precio)
VALUES (2, '5678-DEF', TO_DATE('2026-03-10','YYYY-MM-DD'), 15.00);
INSERT INTO Viaje_Particionado (IdViaje, Matricula, FechaSalida, Precio)
VALUES (3, '1234-ABC', TO_DATE('2024-11-02','YYYY-MM-DD'), 10.00);
INSERT INTO Viaje_Particionado (IdViaje, Matricula, FechaSalida, Precio)
VALUES (4, '5678-DEF', TO_DATE('2030-01-01','YYYY-MM-DD'), 20.00);

COMMIT;

-- -------------------------------------------------------------------------------------------
-- CONSULTAS DE COMPROBACION
-- -------------------------------------------------------------------------------------------
-- ==============================================================
PROMPT Viajes cargados y pasajeros
-- ==============================================================
SELECT v.IdViaje, v.Matricula, v.IdRuta, v.FechaHoraSalida, l.IdCliente
FROM Viaje v
LEFT JOIN Viaje_Lleva_Pasajero l ON v.IdViaje = l.IdViaje
ORDER BY v.IdViaje;

-- ==============================================================
PROMPT Distribucion de filas por particion
-- ==============================================================
SELECT partition_name, tablespace_name, num_rows
FROM user_tab_partitions
WHERE table_name = 'VIAJE_PARTICIONADO'
ORDER BY partition_position;

SELECT 'p_2024' AS particion, COUNT(*) AS filas FROM Viaje_Particionado PARTITION (p_2024)
UNION ALL
SELECT 'p_2025', COUNT(*) FROM Viaje_Particionado PARTITION (p_2025)
UNION ALL
SELECT 'p_2026', COUNT(*) FROM Viaje_Particionado PARTITION (p_2026)
UNION ALL
SELECT 'p_historico', COUNT(*) FROM Viaje_Particionado PARTITION (p_historico);

-- ==============================================================
PROMPT Vistas
-- ==============================================================
SELECT * FROM v_resumen_viajes_bus ORDER BY IdViaje;
SELECT * FROM v_pasajeros;

-- -------------------------------------------------------------------------------------------
-- PRUEBAS NEGATIVAS (cada bloque debe fallar con el error esperado)
-- -------------------------------------------------------------------------------------------
-- ==============================================================
PROMPT Pruebas negativas: se esperan errores controlados
-- ==============================================================

-- 5.1 Salario no positivo -> ORA-02290 (ck_empleado_salario)
BEGIN
    INSERT INTO Empleado (NumEmpleado, Nombre, Salario, TipoEmpleado)
    VALUES (99, 'Invalido', 0, 'CONDUCTOR');
    DBMS_OUTPUT.PUT_LINE('ERROR: se permitio un salario no positivo');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('OK salario: ' || SQLERRM);
END;
/

-- 5.2 Saldo de bono no positivo -> ORA-02290 (ck_bono_saldo)
BEGIN
    INSERT INTO Bono (IdCliente, NumBono, Saldo, TipoBono)
    VALUES (50, 99, 0, 'MENSUAL');
    DBMS_OUTPUT.PUT_LINE('ERROR: se permitio un saldo no positivo');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('OK bono: ' || SQLERRM);
END;
/

-- 5.3 Especializacion disjunta -> ORA-20001 (trigger)
BEGIN
    INSERT INTO Conductor (NumEmpleado) VALUES (2);
    DBMS_OUTPUT.PUT_LINE('ERROR: se permitio un conductor que ya era gerente');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('OK disjunta: ' || SQLERRM);
END;
/

-- 5.4 FK inexistente -> ORA-02291
BEGIN
    INSERT INTO Viaje (Matricula, IdRuta, FechaHoraSalida)
    VALUES ('9999-ZZZ', 101, TIMESTAMP '2026-02-01 12:00:00');
    DBMS_OUTPUT.PUT_LINE('ERROR: se permitio un viaje con bus inexistente');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('OK FK viaje: ' || SQLERRM);
END;
/

-- 5.5 Duplicado de PK -> ORA-00001
BEGIN
    INSERT INTO Taller (CodTaller, Telefono) VALUES (1, '000');
    DBMS_OUTPUT.PUT_LINE('ERROR: se permitio un taller duplicado');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('OK PK taller: ' || SQLERRM);
END;
/

ROLLBACK;

-- -------------------------------------------------------------------------------------------
-- 6. ADMINISTRACION FISICA: MOVE / REBUILD
-- -------------------------------------------------------------------------------------------
-- ==============================================================
PROMPT Reubicacion de tabla y reconstruccion de indices
-- ==============================================================

-- Mover la tabla principal al tablespace de datos (consolida extensiones).
ALTER TABLE Empleado MOVE TABLESPACE ts_bus_datos;

-- Reconstruir los indices afectados por el MOVE.
ALTER INDEX pk_empleado REBUILD TABLESPACE ts_bus_indices;
ALTER INDEX idx_empleado_nombre REBUILD TABLESPACE ts_bus_indices;
ALTER INDEX idx_empleado_supervisor REBUILD TABLESPACE ts_bus_indices;

-- Mover la particion de 2024 al tablespace de historicos.
ALTER TABLE Viaje_Particionado MOVE PARTITION p_2024 TABLESPACE ts_bus_hist UPDATE INDEXES;

-- Reconstruir el indice global de la tabla particionada.
ALTER INDEX idx_viaje_part_fecha REBUILD TABLESPACE ts_bus_indices;

-- ==============================================================
PROMPT Estado final de tablas e indices
-- ==============================================================
SELECT table_name, tablespace_name, status
FROM user_tables
ORDER BY table_name;

SELECT index_name, table_name, tablespace_name, status
FROM user_indexes
ORDER BY table_name, index_name;

SELECT table_name, partition_name, tablespace_name
FROM user_tab_partitions
WHERE table_name = 'VIAJE_PARTICIONADO'
ORDER BY partition_position;

-- ==============================================================
PROMPT Mapa de extensiones DESPUES de la carga
-- ==============================================================
SELECT tablespace_name, segment_name, segment_type, bytes, blocks, extents
FROM user_segments
WHERE tablespace_name LIKE 'TS_BUS%'
ORDER BY tablespace_name, segment_type, segment_name;

-- ==============================================================
PROMPT Documentos personales cargados y tamaño real del BLOB
-- ==============================================================
SELECT d.IdDocumento,
       d.NumEmpleado,
       d.TipoDocumento,
       d.NombreFichero,
       d.MimeType,
       DBMS_LOB.GETLENGTH(d.Contenido) AS Bytes_Contenido
FROM Documento_Empleado d
ORDER BY d.IdDocumento;

-- ==============================================================
PROMPT Evidencia: columnas LOB y su tablespace (USER_LOBS)
-- ==============================================================
SELECT table_name, column_name, segment_name, tablespace_name, chunk, cache
FROM user_lobs
ORDER BY table_name, column_name;

-- ==============================================================
PROMPT Evidencia: segmentos fisicos en TS_BUS_BLOB (USER_SEGMENTS)
-- ==============================================================
SELECT segment_name, segment_type, tablespace_name, bytes, blocks, extents
FROM user_segments
WHERE tablespace_name = 'TS_BUS_BLOB'
ORDER BY segment_name;

COMMIT;

-- ===========================================================================================
-- ENTREGA 3 - Indices.sql (P3: indices candidatos de optimizacion)
-- Proyecto BDII [[BUSSESS]] - BDII5_BDII_5::BUS
-- ===========================================================================================
-- Ejecutar como ALUMNO, despues de Inserts.sql, dentro de Main_ALUMNO.sql.
--
-- Cada bloque: DROP IF EXISTS + CREATE + plan de la consulta tipo + stats.
-- Reejecutable sin limpieza manual. Los indices base de la ET2 (20) ya se
-- crean en BUS.sql; estos son los candidatos NUEVOS de las fichas P3:
--   Ficha I1: Viaje(Matricula, FechaHoraSalida)  -- compuesto (bus + periodo)
--   Ficha I2: Pasajero(UPPER(Nombre), UPPER(Apellidos)) -- funcional
--   Ficha I3: Documento_Empleado(NumEmpleado, TipoDocumento) -- compuesto
--   Ficha I4: Bus(Estado) -- se crea, se mide y se DESCARTA (baja cardinalidad)
--
-- OJO (antes/despues de la memoria): sin volumen de datos y sin
-- DBMS_STATS el plan elegido es TABLE ACCESS FULL aunque exista el indice.
-- ===========================================================================================

SET ECHO ON;
SET FEEDBACK ON;
SET SERVEROUTPUT ON;
SET LINESIZE 300;
SET PAGESIZE 200;

PROMPT ============================================================
PROMPT Ficha I1 - Viajes de un bus en un periodo (compuesto)
PROMPT ============================================================
BEGIN EXECUTE IMMEDIATE 'DROP INDEX idx_p3_viaje_bus_fecha';
EXCEPTION WHEN OTHERS THEN NULL; END;
/

CREATE INDEX idx_p3_viaje_bus_fecha
    ON Viaje(Matricula, FechaHoraSalida)
    TABLESPACE ts_bus_indices;

BEGIN DBMS_STATS.GATHER_INDEX_STATS(USER, 'IDX_P3_VIAJE_BUS_FECHA'); END;
/

EXPLAIN PLAN FOR
SELECT IdViaje, Matricula, FechaHoraSalida
FROM Viaje
WHERE Matricula = '1234-ABC'
  AND FechaHoraSalida >= TIMESTAMP '2026-01-01 00:00:00'
  AND FechaHoraSalida <  TIMESTAMP '2027-01-01 00:00:00';

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

PROMPT ============================================================
PROMPT Ficha I2 - Busqueda de pasajero sin distinguir mayusculas (funcional)
PROMPT ============================================================
BEGIN EXECUTE IMMEDIATE 'DROP INDEX idx_p3_pasajero_nombre_up';
EXCEPTION WHEN OTHERS THEN NULL; END;
/

CREATE INDEX idx_p3_pasajero_nombre_up
    ON Pasajero(UPPER(Nombre), UPPER(Apellidos))
    TABLESPACE ts_bus_indices;

BEGIN DBMS_STATS.GATHER_INDEX_STATS(USER, 'IDX_P3_PASAJERO_NOMBRE_UP'); END;
/

EXPLAIN PLAN FOR
SELECT IdCliente, Nombre, Apellidos
FROM Pasajero
WHERE UPPER(Apellidos) = UPPER('Perez Garcia')
  AND UPPER(Nombre)    = UPPER('Juan');

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

PROMPT ============================================================
PROMPT Ficha I3 - Documentos de un empleado y un tipo (compuesto)
PROMPT ============================================================
BEGIN EXECUTE IMMEDIATE 'DROP INDEX idx_p3_doc_emp_tipo';
EXCEPTION WHEN OTHERS THEN NULL; END;
/

CREATE INDEX idx_p3_doc_emp_tipo
    ON Documento_Empleado(NumEmpleado, TipoDocumento)
    TABLESPACE ts_bus_indices;

BEGIN DBMS_STATS.GATHER_INDEX_STATS(USER, 'IDX_P3_DOC_EMP_TIPO'); END;
/

EXPLAIN PLAN FOR
SELECT IdDocumento, NombreFichero
FROM Documento_Empleado
WHERE NumEmpleado = 1
  AND TipoDocumento = 'DNI';

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

PROMPT ============================================================
PROMPT Ficha I4 - RECHAZADO: Bus(Estado). Se crea solo para medirlo en la
PROMPT ficha (Estado tiene 3 valores: selectividad ~33%, no compensa el
PROMPT coste en INSERT/UPDATE) y se elimina. NO queda en el esquema final.
PROMPT ============================================================
BEGIN EXECUTE IMMEDIATE 'DROP INDEX idx_p3_bus_estado';
EXCEPTION WHEN OTHERS THEN NULL; END;
/

CREATE INDEX idx_p3_bus_estado
    ON Bus(Estado)
    TABLESPACE ts_bus_indices;

BEGIN DBMS_STATS.GATHER_INDEX_STATS(USER, 'IDX_P3_BUS_ESTADO'); END;
/

EXPLAIN PLAN FOR
SELECT Matricula, Estado FROM Bus WHERE Estado = 'OPERATIVO';

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

BEGIN EXECUTE IMMEDIATE 'DROP INDEX idx_p3_bus_estado';
EXCEPTION WHEN OTHERS THEN NULL; END;
/

PROMPT ============================================================
PROMPT Indices P3 aceptados (idx_p3_bus_estado descartado a proposito)
PROMPT ============================================================
SELECT index_name, table_name, tablespace_name, status, num_rows
FROM user_indexes
WHERE index_name LIKE 'IDX_P3%'
ORDER BY index_name;

COMMIT;

-- ===========================================================================================
-- ENTREGA 3 - Clusters.sql (P3: clusters de analisis)
-- Proyecto BDII [[BUSSESS]] - BDII5_BDII_5::BUS
-- ===========================================================================================
-- Ejecutar como ALUMNO, despues de Inserts.sql, dentro de Main_ALUMNO.sql.
-- Reejecutable: elimina antes las replicas _CL y los clusters si existen.
--
-- Replica (copia) en cluster de dos parejas que se consultan juntas:
--   Ficha C1: Ruta + Ruta_PasaPor_Estacion  (clave IdRuta)
--             "el recorrido de una ruta con sus estaciones"
--   Ficha C2: Empleado + Conductor/Mecanico (clave NumEmpleado)
--             "la ficha de un empleado con su especializacion"
-- Las tablas originales de BUS.sql NO se tocan: asi la ficha puede comparar
-- planes/coste sin romper el esquema entregado. La decision final
-- (sustituir o no) queda justificada en la memoria con estas mediciones.
-- Nota: actualizar la clave de un cluster es carisimo; IdRuta y NumEmpleado
-- son claves que no cambian, por eso son candidatas.
-- ===========================================================================================

SET ECHO ON;
SET FEEDBACK ON;
SET SERVEROUTPUT ON;
SET LINESIZE 300;
SET PAGESIZE 200;

PROMPT ============================================================
PROMPT Ficha C1 - Cluster Ruta / Ruta_PasaPor_Estacion
PROMPT ============================================================
BEGIN EXECUTE IMMEDIATE 'DROP TABLE Ruta_PasaPor_Estacion_Cl';
EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE Ruta_Cl';
EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP CLUSTER cl_ruta_pasa';
EXCEPTION WHEN OTHERS THEN NULL; END;
/

CREATE CLUSTER cl_ruta_pasa (IdRuta NUMBER(10))
    SIZE 1024
    TABLESPACE ts_bus_datos;

CREATE TABLE Ruta_Cl (
    IdRuta          NUMBER(10)    NOT NULL,
    Origen_Destino  VARCHAR2(100) NOT NULL,
    TiempoEstimado  NUMBER(5)     NOT NULL
) CLUSTER cl_ruta_pasa(IdRuta);

CREATE TABLE Ruta_PasaPor_Estacion_Cl (
    IdRuta      NUMBER(10) NOT NULL,
    CodEstacion NUMBER(10) NOT NULL,
    Fecha       DATE
) CLUSTER cl_ruta_pasa(IdRuta);

CREATE INDEX idx_cl_ruta_pasa ON CLUSTER cl_ruta_pasa;

INSERT INTO Ruta_Cl (IdRuta, Origen_Destino, TiempoEstimado)
SELECT IdRuta, Origen_Destino, TiempoEstimado FROM Ruta;

INSERT INTO Ruta_PasaPor_Estacion_Cl (IdRuta, CodEstacion, Fecha)
SELECT IdRuta, CodEstacion, Fecha FROM Ruta_PasaPor_Estacion;

COMMIT;

PROMPT Consulta tipo de la ficha: recorrido completo de una ruta
EXPLAIN PLAN FOR
SELECT r.Origen_Destino, e.CodEstacion, e.Fecha
FROM Ruta_Cl r
JOIN Ruta_PasaPor_Estacion_Cl e ON e.IdRuta = r.IdRuta
WHERE r.IdRuta = 101;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

PROMPT ============================================================
PROMPT Ficha C2 - Cluster Empleado / Conductor / Mecanico
PROMPT ============================================================
BEGIN EXECUTE IMMEDIATE 'DROP TABLE Mecanico_Cl';
EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE Conductor_Cl';
EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE Empleado_Cl';
EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP CLUSTER cl_empleado_sub';
EXCEPTION WHEN OTHERS THEN NULL; END;
/

CREATE CLUSTER cl_empleado_sub (NumEmpleado NUMBER(10))
    SIZE 1024
    TABLESPACE ts_bus_datos;

CREATE TABLE Empleado_Cl (
    NumEmpleado           NUMBER(10)   NOT NULL,
    Nombre                VARCHAR2(50) NOT NULL,
    Salario               NUMBER(10)   NOT NULL,
    NumEmpleado_Supervisor NUMBER(10),
    TipoEmpleado          VARCHAR2(20)
) CLUSTER cl_empleado_sub(NumEmpleado);

CREATE TABLE Conductor_Cl (
    NumEmpleado NUMBER(10) NOT NULL
) CLUSTER cl_empleado_sub(NumEmpleado);

CREATE TABLE Mecanico_Cl (
    NumEmpleado NUMBER(10) NOT NULL,
    CodTaller   NUMBER(10) NOT NULL
) CLUSTER cl_empleado_sub(NumEmpleado);

CREATE INDEX idx_cl_empleado_sub ON CLUSTER cl_empleado_sub;

INSERT INTO Empleado_Cl (NumEmpleado, Nombre, Salario, NumEmpleado_Supervisor, TipoEmpleado)
SELECT NumEmpleado, Nombre, Salario, NumEmpleado_Supervisor, TipoEmpleado FROM Empleado;

INSERT INTO Conductor_Cl (NumEmpleado)
SELECT NumEmpleado FROM Conductor;

INSERT INTO Mecanico_Cl (NumEmpleado, CodTaller)
SELECT NumEmpleado, CodTaller FROM Mecanico;

COMMIT;

PROMPT Consulta tipo de la ficha: empleado con su rol de conductor/mecanico
EXPLAIN PLAN FOR
SELECT e.NumEmpleado, e.Nombre, c.NumEmpleado AS es_conductor,
       m.CodTaller AS taller_si_mecanico
FROM Empleado_Cl e
LEFT JOIN Conductor_Cl c ON c.NumEmpleado = e.NumEmpleado
LEFT JOIN Mecanico_Cl  m ON m.NumEmpleado = e.NumEmpleado
WHERE e.NumEmpleado = 1;

SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

PROMPT ============================================================
PROMPT Clusters creados y tablas que los usan
PROMPT ============================================================
SELECT cluster_name, tablespace_name
FROM user_clusters
WHERE cluster_name IN ('CL_RUTA_PASA', 'CL_EMPLEADO_SUB')
ORDER BY cluster_name;

SELECT table_name, cluster_name
FROM user_tables
WHERE cluster_name IS NOT NULL
ORDER BY table_name;

-- ===========================================================================================
-- ENTREGA 3 - VistasMaterializadas.sql (P3: MVs de analisis)
-- Proyecto BDII [[BUSSESS]] - BDII5_BDII_5::BUS
-- ===========================================================================================
-- Ejecutar como ALUMNO, despues de Inserts.sql, dentro de Main_ALUMNO.sql.
-- Reejecutable: DROP MATERIALIZED VIEW IF EXISTS (via excepcion) + CREATE.
-- Al terminar deja AMBAS MVs refrescadas (BUILD IMMEDIATE + REFRESH 'C'),
-- como exige el enunciado P3 ("las vistas materializadas actualizadas").
-- La prueba de obsolescencia (insertar sin refrescar) NO va aqui: esta en
-- Pruebas.sql, separada, y restaura los datos al terminar.
--
--   Ficha MV1: mv_resumen_viajes_bus_p3 -- la agregada v_resumen_viajes_bus
--              de la ET2 materializada. COUNT(DISTINCT) no admite fast
--              refresh fiable -> REFRESH COMPLETE ON DEMAND.
--   Ficha MV2: mv_viajes_por_mes -- viajes e ingresos por mes desde
--              Viaje_Particionado (ya particionada). ON DEMAND: el dato
--              historico cambia poco y se asume cierto desfase.
-- ===========================================================================================

SET ECHO ON;
SET FEEDBACK ON;
SET SERVEROUTPUT ON;
SET LINESIZE 300;
SET PAGESIZE 200;

PROMPT ============================================================
PROMPT Ficha MV1 - Resumen de viajes por bus/ruta (materializa v_resumen_*)
PROMPT ============================================================
BEGIN EXECUTE IMMEDIATE 'DROP MATERIALIZED VIEW mv_resumen_viajes_bus_p3';
EXCEPTION WHEN OTHERS THEN NULL; END;
/

CREATE MATERIALIZED VIEW mv_resumen_viajes_bus_p3
    TABLESPACE ts_bus_datos
    BUILD IMMEDIATE
    REFRESH COMPLETE ON DEMAND
AS
SELECT b.Matricula,
       r.IdRuta,
       v.IdViaje,
       v.FechaHoraSalida,
       COUNT(DISTINCT l.IdCliente) AS total_pasajeros
FROM Bus b
JOIN Viaje v ON b.Matricula = v.Matricula
JOIN Ruta r  ON v.IdRuta = r.IdRuta
LEFT JOIN Viaje_Lleva_Pasajero l ON v.IdViaje = l.IdViaje
GROUP BY b.Matricula, r.IdRuta, v.IdViaje, v.FechaHoraSalida;

PROMPT ============================================================
PROMPT Ficha MV2 - Viajes e ingresos por mes (desde la particionada)
PROMPT ============================================================
BEGIN EXECUTE IMMEDIATE 'DROP MATERIALIZED VIEW mv_viajes_por_mes';
EXCEPTION WHEN OTHERS THEN NULL; END;
/

CREATE MATERIALIZED VIEW mv_viajes_por_mes
    TABLESPACE ts_bus_datos
    BUILD IMMEDIATE
    REFRESH COMPLETE ON DEMAND
AS
SELECT TO_CHAR(FechaSalida, 'YYYY-MM') AS mes,
       COUNT(*)                        AS num_viajes,
       SUM(Precio)                     AS ingresos,
       COUNT(DISTINCT Matricula)       AS buses_distintos
FROM Viaje_Particionado
GROUP BY TO_CHAR(FechaSalida, 'YYYY-MM');

PROMPT ============================================================
PROMPT Refresco final: la entrega debe dejar las MVs actualizadas
PROMPT ============================================================
BEGIN
    DBMS_MVIEW.REFRESH('MV_RESUMEN_VIAJES_BUS_P3', 'C');
    DBMS_MVIEW.REFRESH('MV_VIAJES_POR_MES', 'C');
END;
/

PROMPT ============================================================
PROMPT Estado de las MVs (STALENESS = FRESH tras el refresco) y contenido
PROMPT ============================================================
SELECT mview_name, staleness, last_refresh_type, last_refresh_date
FROM user_mviews
WHERE mview_name IN ('MV_RESUMEN_VIAJES_BUS_P3', 'MV_VIAJES_POR_MES')
ORDER BY mview_name;

SELECT * FROM mv_resumen_viajes_bus_p3 ORDER BY IdViaje;
SELECT mes, num_viajes, ingresos, buses_distintos
FROM mv_viajes_por_mes ORDER BY mes;

COMMIT;

-- ===========================================================================================
-- ENTREGA 3 - Triggers.sql (preparacion P4: PL/SQL y triggers)
-- Proyecto BDII [[BUSSESS]] - BDII5_BDII_5::BUS
-- ===========================================================================================
-- Ejecutar como ALUMNO, despues de Inserts.sql, dentro de Main_ALUMNO.sql.
-- Reejecutable: CREATE OR REPLACE TRIGGER/VIEW y tabla de auditoria con
-- DROP IF EXISTS previo. Los triggers de disjuncion de la ET2 ya estan en
-- BUS.sql (trg_conductor_exclusivo, trg_gerente_exclusivo,
-- trg_dependiente_exclusivo); aqui van los dos patrones nuevos de la P4:
--
--   T1 AFTER UPDATE OF Salario -> auditoria en tabla propia.
--      En la carga (Inserts.sql) todavia NO existe: no dispara en la carga,
--      solo en UPDATEs posteriores. WHEN evita auditar cambios sin efecto.
--   T2 INSTEAD OF sobre v_pasajero_completa (Cliente JOIN Pasajero):
--      una vista con JOIN no es actualizable sin ayuda; el trigger reparte
--      cada operacion entre Cliente (padre) y Pasajero (hijo).
-- ===========================================================================================

SET ECHO ON;
SET FEEDBACK ON;
SET SERVEROUTPUT ON;
SET LINESIZE 300;
SET PAGESIZE 200;

PROMPT ============================================================
PROMPT T1 - Auditoria de cambios de salario
PROMPT ============================================================
BEGIN EXECUTE IMMEDIATE 'DROP TABLE Auditoria_Empleado_Salario';
EXCEPTION WHEN OTHERS THEN NULL; END;
/

CREATE TABLE Auditoria_Empleado_Salario (
    IdAuditoria      NUMBER(10) GENERATED ALWAYS AS IDENTITY
                     CONSTRAINT pk_auditoria_salario PRIMARY KEY,
    NumEmpleado      NUMBER(10) NOT NULL,
    SalarioAnterior  NUMBER(10),
    SalarioNuevo     NUMBER(10),
    FechaCambio      TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos;

CREATE OR REPLACE TRIGGER trg_p3_auditoria_salario
AFTER UPDATE OF Salario ON Empleado
FOR EACH ROW
WHEN (OLD.Salario <> NEW.Salario)
BEGIN
    INSERT INTO Auditoria_Empleado_Salario
        (NumEmpleado, SalarioAnterior, SalarioNuevo)
    VALUES
        (:NEW.NumEmpleado, :OLD.Salario, :NEW.Salario);
END;
/

PROMPT ============================================================
PROMPT T2 - Vista completa de pasajero + triggers INSTEAD OF
PROMPT ============================================================
CREATE OR REPLACE VIEW v_pasajero_completa AS
SELECT c.IdCliente, c.EmailContacto, c.TipoCliente,
       p.Nombre, p.Apellidos, p.FechaNacimiento, p.NombreCompleto
FROM Cliente c
JOIN Pasajero p ON p.IdCliente = c.IdCliente;

CREATE OR REPLACE TRIGGER trg_p3_pasajero_insert
INSTEAD OF INSERT ON v_pasajero_completa
FOR EACH ROW
BEGIN
    INSERT INTO Cliente (IdCliente, EmailContacto, TipoCliente)
    VALUES (:NEW.IdCliente, :NEW.EmailContacto,
            NVL(:NEW.TipoCliente, 'PASAJERO'));

    INSERT INTO Pasajero (IdCliente, Nombre, Apellidos, FechaNacimiento)
    VALUES (:NEW.IdCliente, :NEW.Nombre, :NEW.Apellidos, :NEW.FechaNacimiento);
END;
/

CREATE OR REPLACE TRIGGER trg_p3_pasajero_update
INSTEAD OF UPDATE ON v_pasajero_completa
FOR EACH ROW
BEGIN
    UPDATE Cliente
       SET EmailContacto = :NEW.EmailContacto,
           TipoCliente   = :NEW.TipoCliente
     WHERE IdCliente = :OLD.IdCliente;

    UPDATE Pasajero
       SET Nombre          = :NEW.Nombre,
           Apellidos       = :NEW.Apellidos,
           FechaNacimiento = :NEW.FechaNacimiento
     WHERE IdCliente = :OLD.IdCliente;
END;
/

CREATE OR REPLACE TRIGGER trg_p3_pasajero_delete
INSTEAD OF DELETE ON v_pasajero_completa
FOR EACH ROW
BEGIN
    DELETE FROM Pasajero WHERE IdCliente = :OLD.IdCliente;
    DELETE FROM Cliente  WHERE IdCliente = :OLD.IdCliente;
END;
/

PROMPT ============================================================
PROMPT Triggers ET3 creados y estado (deben estar ENABLED)
PROMPT ============================================================
SELECT trigger_name, table_name, triggering_event, status
FROM user_triggers
WHERE trigger_name LIKE 'TRG_P3%'
ORDER BY trigger_name;

COMMIT;

-- ===========================================================================================
-- ENTREGA 3 - Verificacion.sql (cierre de Main_ALUMNO: estado del diccionario)
-- Proyecto BDII [[BUSSESS]] - BDII5_BDII_5::BUS
-- ===========================================================================================
-- Ejecutar como ALUMNO, al final de Main_ALUMNO.sql. Solo CONSULTA el
-- diccionario: no crea ni borra nada. Es la evidencia de cierre de la P3:
-- tablas por tablespace, indices P3, clusters, MVs refrescadas, triggers
-- activos y ausencia de restricciones autogeneradas SYS_C%.
-- ===========================================================================================

SET ECHO ON;
SET FEEDBACK ON;
SET SERVEROUTPUT ON;
SET LINESIZE 300;
SET PAGESIZE 300;

PROMPT ============================================================
PROMPT Tablas por tablespace (datos vs BLOB)
PROMPT ============================================================
SELECT tablespace_name, COUNT(*) AS tablas
FROM user_tables
GROUP BY tablespace_name
ORDER BY tablespace_name;

PROMPT ============================================================
PROMPT Indices de la ET3 (IDX_P3%) y del cluster
PROMPT ============================================================
SELECT index_name, table_name, tablespace_name, status
FROM user_indexes
WHERE index_name LIKE 'IDX_P3%' OR index_name LIKE 'IDX_CL%'
ORDER BY index_name;

PROMPT ============================================================
PROMPT Clusters de analisis y sus tablas
PROMPT ============================================================
SELECT cluster_name FROM user_clusters
WHERE cluster_name IN ('CL_RUTA_PASA', 'CL_EMPLEADO_SUB');

SELECT table_name, cluster_name
FROM user_tables
WHERE cluster_name IS NOT NULL
ORDER BY table_name;

PROMPT ============================================================
PROMPT Vistas materializadas (STALENESS debe ser FRESH)
PROMPT ============================================================
SELECT mview_name, staleness, last_refresh_date
FROM user_mviews
WHERE mview_name IN ('MV_RESUMEN_VIAJES_BUS_P3', 'MV_VIAJES_POR_MES')
ORDER BY mview_name;

PROMPT ============================================================
PROMPT Triggers de la ET2 (BUS.sql) y de la ET3 (Triggers.sql)
PROMPT ============================================================
SELECT trigger_name, table_name, status
FROM user_triggers
ORDER BY trigger_name;

PROMPT ============================================================
PROMPT Restricciones autogeneradas restantes (deberia estar vacio)
PROMPT ============================================================
SELECT table_name, constraint_name, constraint_type
FROM user_constraints
WHERE constraint_name LIKE 'SYS_C%'
  -- Los NOT NULL siempre los nombra Oracle (SYS_C%): no son nombres pendientes.
  AND NOT (constraint_type = 'C' AND search_condition_vc LIKE '%IS NOT NULL')
ORDER BY table_name;

PROMPT ============================================================
PROMPT FIN DE LA VERIFICACION ET3
PROMPT ============================================================
