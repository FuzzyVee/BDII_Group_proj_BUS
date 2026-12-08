-- ===========================================================================================
-- ENTREGA 3 - P4_BDII5_BUS.sql  (script unico autosuficiente de la P4, sin @@)
-- Proyecto BDII [[BUSSESS]] - BDII5_BDII_5::BUS
-- ===========================================================================================
-- Encadena, en este orden y como ALUMNO:
--   1) BUS.sql      -> reconstruccion del esquema (tablas, restricciones, indices, vistas, triggers ET2)
--   2) Alters.sql   -> normalizacion de nombres de restricciones SYS_C%
--   3) Inserts.sql  -> carga de datos iniciales, pruebas ET2, MOVE/REBUILD, particiones, DBMS_STATS
--   4) Triggers.sql -> triggers ET3/P4 previos (auditoria de salario, INSTEAD OF)
--   5) P4_PLSQL.sql -> 6 procesos, 4 triggers DML y pruebas con restauracion
-- Reejecutable: BUS.sql elimina sus objetos al inicio.
-- ===========================================================================================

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
-- SIGUIENTE BLOQUE ENCADENADO
-- ===========================================================================================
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
-- SIGUIENTE BLOQUE ENCADENADO
-- ===========================================================================================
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

-- -------------------------------------------------------------------------------------------
-- ESTADISTICAS TRAS LA CARGA (enunciado P3)
-- Sin estadisticas el optimizador no estima bien y no puede compararse el
-- antes/despues de los indices. Se recogen tablas, indices y columnas.
-- -------------------------------------------------------------------------------------------
PROMPT Estadisticas del esquema tras la carga (DBMS_STATS)
BEGIN
    DBMS_STATS.GATHER_SCHEMA_STATS(USER, cascade => TRUE);
END;
/

COMMIT;

-- ===========================================================================================
-- SIGUIENTE BLOQUE ENCADENADO
-- ===========================================================================================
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
PROMPT T3 - Validacion de regla de negocio: solo buses operativos
PROMPT ============================================================
-- Regla con logica adicional a las restricciones declarativas: un viaje solo
-- puede asignarse a un bus en estado OPERATIVO. La FK garantiza que el bus
-- existe; el trigger valida ademas su estado y devuelve un error propio.
CREATE OR REPLACE TRIGGER trg_p4_validar_viaje
BEFORE INSERT ON Viaje
FOR EACH ROW
DECLARE
    v_estado Bus.Estado%TYPE;
BEGIN
    SELECT Estado INTO v_estado FROM Bus WHERE Matricula = :NEW.Matricula;

    IF v_estado <> 'OPERATIVO' THEN
        RAISE_APPLICATION_ERROR(-20030,
            'El bus ' || :NEW.Matricula || ' no esta operativo (' || v_estado || ')');
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20031,
            'El bus ' || :NEW.Matricula || ' no existe');
END;
/

PROMPT ============================================================
PROMPT Triggers ET3 creados y estado (deben estar ENABLED)
PROMPT ============================================================
SELECT trigger_name, table_name, triggering_event, status
FROM user_triggers
WHERE trigger_name LIKE 'TRG_P3%' OR trigger_name LIKE 'TRG_P4%'
ORDER BY trigger_name;

COMMIT;

-- ===========================================================================================
-- SIGUIENTE BLOQUE ENCADENADO
-- ===========================================================================================
-- ===========================================================================================
-- ENTREGA 3 - P4_PLSQL.sql  (P4: PL/SQL, cursores y triggers sobre el esquema BUS)
-- Proyecto BDII [[BUSSESS]] - BDII5_BDII_5::BUS
-- ===========================================================================================
-- REQUISITO: esquema BUS ya cargado como ALUMNO (@@BUS.sql o P3_BDII5_BUS.sql).
-- Reejecutable: elimina antes triggers, procesos y tablas auxiliares de la P4.
--
-- Contenido (identificadores de ficha de la memoria):
--   F-PL-01 pr_vender_billete        PROCEDURE  cursor explicito c_bus_operativo
--   F-PL-02 fn_ingresos_ruta         FUNCTION   cursor implicito (SELECT INTO)
--   F-PL-03 pr_subir_pasajero        PROCEDURE  cursor explicito c_viaje
--   F-PL-04 pr_aumentar_salario      PROCEDURE  cursor explicito c_empleados FOR UPDATE
--   F-PL-05 fn_bus_mas_viajes        FUNCTION   cursor explicito c_ranking
--   F-PL-06 pr_revisar_buses         PROCEDURE  cursor explicito c_buses
--   F-TRG-01 trg_p4_viaje_bus_operativo   BEFORE INSERT/UPDATE  (validacion)
--   F-TRG-02 trg_p4_bono_caducado         BEFORE UPDATE         (validacion)
--   F-TRG-03 trg_p4_audita_billete        AFTER INSERT/DELETE   (accion automatica)
--   F-TRG-04 trg_p4_bus_borrado          BEFORE DELETE         (validacion)
-- Total cursores: 6 (5 explicitos + 1 implicito); 1 con FOR UPDATE.
-- Los procesos NO hacen COMMIT: la confirmacion corresponde a quien los invoca.
-- ===========================================================================================

SET ECHO ON
SET FEEDBACK ON
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 200
SET SQLBLANKLINES ON

-- -------------------------------------------------------------------------------------------
-- 0. LIMPIEZA (funciona tambien en la primera ejecucion)
-- -------------------------------------------------------------------------------------------
BEGIN
    FOR r IN (SELECT trigger_name FROM user_triggers WHERE trigger_name LIKE 'TRG_P4%') LOOP
        EXECUTE IMMEDIATE 'DROP TRIGGER ' || r.trigger_name;
    END LOOP;
END;
/

BEGIN
    FOR r IN (SELECT object_name, object_type FROM user_objects
              WHERE object_name IN ('PR_VENDER_BILLETE','FN_INGRESOS_RUTA','PR_SUBIR_PASAJERO',
                                    'PR_AUMENTAR_SALARIO','FN_BUS_MAS_VIAJES','PR_REVISAR_BUSES')
                AND object_type IN ('PROCEDURE','FUNCTION')) LOOP
        EXECUTE IMMEDIATE 'DROP ' || r.object_type || ' ' || r.object_name;
    END LOOP;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE Auditoria_P4_Bus PURGE';
EXCEPTION
    WHEN OTHERS THEN NULL;
END;
/

-- Comprobacion de que el esquema base existe.
DECLARE
    v NUMBER;
BEGIN
    SELECT COUNT(*) INTO v FROM user_tables WHERE table_name = 'VIAJE';
    IF v = 0 THEN
        RAISE_APPLICATION_ERROR(-20100, 'Falta el esquema BUS: ejecuta BUS.sql o P3_BDII5_BUS.sql antes.');
    END IF;
END;
/

-- Tabla auxiliar para la accion automatica de F-TRG-03.
CREATE TABLE Auditoria_P4_Bus (
    IdAuditoria  NUMBER(10) GENERATED ALWAYS AS IDENTITY
                 CONSTRAINT pk_auditoria_p4 PRIMARY KEY,
    Tabla        VARCHAR2(30) NOT NULL,
    Evento       VARCHAR2(10) NOT NULL,
    Clave        VARCHAR2(60),
    Detalle      VARCHAR2(200),
    FechaCambio  TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos;

-- -------------------------------------------------------------------------------------------
-- 1. PROCESOS ALMACENADOS
-- -------------------------------------------------------------------------------------------

-- ============================================================
-- F-PL-01 | PR_VENDER_BILLETE (PROCEDURE)
-- Vende un billete para un bus OPERATIVO.
-- Cursores: c_bus_operativo (EXPLICITO).
-- Parametros: p_cod_billete IN, p_matricula IN, p_resultado OUT.
-- Errores: -20011 bus inexistente, -20012 bus no operativo; duplicado capturado.
-- ============================================================
CREATE OR REPLACE PROCEDURE pr_vender_billete (
    p_cod_billete IN  NUMBER,
    p_matricula   IN  VARCHAR2,
    p_resultado   OUT VARCHAR2
) IS
    CURSOR c_bus_operativo (p_mat VARCHAR2) IS
        SELECT Matricula, Estado, NVL(Plaza, 0) AS Plazas
          FROM Bus
         WHERE Matricula = p_mat;
    v_bus c_bus_operativo%ROWTYPE;
BEGIN
    OPEN c_bus_operativo(p_matricula);
    FETCH c_bus_operativo INTO v_bus;
    IF c_bus_operativo%NOTFOUND THEN
        CLOSE c_bus_operativo;
        RAISE_APPLICATION_ERROR(-20011, 'El bus ' || p_matricula || ' no existe.');
    END IF;
    CLOSE c_bus_operativo;

    IF NVL(v_bus.Estado, 'DESCONOCIDO') <> 'OPERATIVO' THEN
        RAISE_APPLICATION_ERROR(-20012, 'El bus ' || p_matricula || ' no esta OPERATIVO (' || v_bus.Estado || ').');
    END IF;

    INSERT INTO Billete (CodBillete, Matricula_Bus) VALUES (p_cod_billete, p_matricula);
    p_resultado := 'OK: billete ' || p_cod_billete || ' vendido para ' || p_matricula;
EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
        p_resultado := 'ERROR: el billete ' || p_cod_billete || ' ya existe';
    WHEN OTHERS THEN
        IF c_bus_operativo%ISOPEN THEN CLOSE c_bus_operativo; END IF;
        RAISE;
END;
/

-- ============================================================
-- F-PL-02 | FN_INGRESOS_RUTA (FUNCTION)
-- Devuelve los ingresos historicos de una ruta (Viaje_Particionado + Viaje).
-- Cursores: SELECT INTO (IMPLICITO).
-- Parametros: p_id_ruta IN. Devuelve NUMBER (0 si no hay datos).
-- ============================================================
CREATE OR REPLACE FUNCTION fn_ingresos_ruta (
    p_id_ruta IN NUMBER
) RETURN NUMBER IS
    v_total NUMBER := 0;
BEGIN
    SELECT NVL(SUM(vp.Precio), 0)
      INTO v_total
      FROM Viaje_Particionado vp
      JOIN Viaje v ON v.IdViaje = vp.IdViaje
     WHERE v.IdRuta = p_id_ruta;
    RETURN v_total;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN 0;
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('fn_ingresos_ruta: error inesperado -> ' || SQLERRM);
        RETURN -1;
END;
/

-- ============================================================
-- F-PL-03 | PR_SUBIR_PASAJERO (PROCEDURE)
-- Registra un pasajero en un viaje comprobando la capacidad del bus.
-- Cursores: c_viaje (EXPLICITO) + COUNT INTO (IMPLICITO).
-- Parametros: p_id_viaje IN, p_id_cliente IN, p_mensaje OUT.
-- Errores: -20021 viaje inexistente, -20022 bus lleno; duplicado capturado.
-- ============================================================
CREATE OR REPLACE PROCEDURE pr_subir_pasajero (
    p_id_viaje   IN  NUMBER,
    p_id_cliente IN  NUMBER,
    p_mensaje    OUT VARCHAR2
) IS
    CURSOR c_viaje (p_id NUMBER) IS
        SELECT v.IdViaje, b.Matricula, NVL(b.Plaza, 0) AS Plazas
          FROM Viaje v
          JOIN Bus b ON b.Matricula = v.Matricula
         WHERE v.IdViaje = p_id;
    v_viaje    c_viaje%ROWTYPE;
    v_ocupadas NUMBER;
BEGIN
    OPEN c_viaje(p_id_viaje);
    FETCH c_viaje INTO v_viaje;
    IF c_viaje%NOTFOUND THEN
        CLOSE c_viaje;
        RAISE_APPLICATION_ERROR(-20021, 'El viaje ' || p_id_viaje || ' no existe.');
    END IF;
    CLOSE c_viaje;

    SELECT COUNT(*) INTO v_ocupadas
      FROM Viaje_Lleva_Pasajero
     WHERE IdViaje = p_id_viaje;

    IF v_ocupadas >= v_viaje.Plazas THEN
        RAISE_APPLICATION_ERROR(-20022, 'Bus lleno: ' || v_ocupadas || '/' || v_viaje.Plazas || ' plazas.');
    END IF;

    INSERT INTO Viaje_Lleva_Pasajero (IdViaje, IdCliente)
    VALUES (p_id_viaje, p_id_cliente);

    p_mensaje := 'OK: pasajero ' || p_id_cliente || ' sube al viaje ' || p_id_viaje ||
                 ' (' || (v_ocupadas + 1) || '/' || v_viaje.Plazas || ')';
EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
        p_mensaje := 'ERROR: el pasajero ya estaba en ese viaje';
    WHEN OTHERS THEN
        IF c_viaje%ISOPEN THEN CLOSE c_viaje; END IF;
        RAISE;
END;
/

-- ============================================================
-- F-PL-04 | PR_AUMENTAR_SALARIO (PROCEDURE)
-- Sube el salario de un tipo de empleado con cursor FOR UPDATE.
-- Cursores: c_empleados (EXPLICITO, FOR UPDATE OF Salario) + WHERE CURRENT OF.
-- Parametros: p_tipo IN, p_porcentaje IN, p_afectados OUT.
-- Errores: -20031 porcentaje fuera de (0, 100].
-- ============================================================
CREATE OR REPLACE PROCEDURE pr_aumentar_salario (
    p_tipo       IN  VARCHAR2,
    p_porcentaje IN  NUMBER,
    p_afectados  OUT NUMBER
) IS
    CURSOR c_empleados (p_tipo_emp VARCHAR2) IS
        SELECT NumEmpleado, Nombre, Salario
          FROM Empleado
         WHERE TipoEmpleado = p_tipo_emp
         FOR UPDATE OF Salario;
    v_emp c_empleados%ROWTYPE;
BEGIN
    p_afectados := 0;

    IF p_porcentaje IS NULL OR p_porcentaje <= 0 OR p_porcentaje > 100 THEN
        RAISE_APPLICATION_ERROR(-20031, 'Porcentaje fuera de rango (0, 100]: ' || p_porcentaje);
    END IF;

    OPEN c_empleados(p_tipo);
    LOOP
        FETCH c_empleados INTO v_emp;
        EXIT WHEN c_empleados%NOTFOUND;

        UPDATE Empleado
           SET Salario = ROUND(v_emp.Salario * (1 + p_porcentaje / 100), 2)
         WHERE CURRENT OF c_empleados;

        p_afectados := p_afectados + 1;
    END LOOP;
    CLOSE c_empleados;

    IF p_afectados = 0 THEN
        DBMS_OUTPUT.PUT_LINE('Aviso: no hay empleados del tipo ' || p_tipo);
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        IF c_empleados%ISOPEN THEN CLOSE c_empleados; END IF;
        RAISE;
END;
/

-- ============================================================
-- F-PL-05 | FN_BUS_MAS_VIAJES (FUNCTION)
-- Devuelve la matricula del bus con mas viajes.
-- Cursores: c_ranking (EXPLICITO).
-- Devuelve VARCHAR2 (NULL si no hay viajes).
-- ============================================================
CREATE OR REPLACE FUNCTION fn_bus_mas_viajes RETURN VARCHAR2 IS
    CURSOR c_ranking IS
        SELECT Matricula, COUNT(*) AS NumViajes
          FROM Viaje
         GROUP BY Matricula
         ORDER BY COUNT(*) DESC, Matricula;
    v_rank c_ranking%ROWTYPE;
BEGIN
    OPEN c_ranking;
    FETCH c_ranking INTO v_rank;
    IF c_ranking%NOTFOUND THEN
        CLOSE c_ranking;
        RETURN NULL;
    END IF;
    CLOSE c_ranking;
    RETURN v_rank.Matricula;
EXCEPTION
    WHEN OTHERS THEN
        IF c_ranking%ISOPEN THEN CLOSE c_ranking; END IF;
        RETURN NULL;
END;
/

-- ============================================================
-- F-PL-06 | PR_REVISAR_BUSES (PROCEDURE)
-- Recorre los buses y muestra su estado y numero de viajes.
-- Cursores: c_buses (EXPLICITO).
-- Sin parametros. Solo lectura.
-- ============================================================
CREATE OR REPLACE PROCEDURE pr_revisar_buses IS
    CURSOR c_buses IS
        SELECT b.Matricula, NVL(b.Estado, 'DESCONOCIDO') AS Estado, COUNT(v.IdViaje) AS NumViajes
          FROM Bus b
          LEFT JOIN Viaje v ON v.Matricula = b.Matricula
         GROUP BY b.Matricula, b.Estado
         ORDER BY b.Matricula;
    v_bus   c_buses%ROWTYPE;
    v_total NUMBER := 0;
BEGIN
    OPEN c_buses;
    LOOP
        FETCH c_buses INTO v_bus;
        EXIT WHEN c_buses%NOTFOUND;
        DBMS_OUTPUT.PUT_LINE(RPAD(v_bus.Matricula, 12) || ' estado=' || RPAD(v_bus.Estado, 12) ||
                             ' viajes=' || v_bus.NumViajes);
        v_total := v_total + v_bus.NumViajes;
    END LOOP;
    CLOSE c_buses;
    DBMS_OUTPUT.PUT_LINE('Total viajes contados: ' || v_total);
EXCEPTION
    WHEN OTHERS THEN
        IF c_buses%ISOPEN THEN CLOSE c_buses; END IF;
        RAISE;
END;
/

-- -------------------------------------------------------------------------------------------
-- 2. TRIGGERS DML
-- -------------------------------------------------------------------------------------------

-- ============================================================
-- F-TRG-01 | TRG_P4_VIAJE_BUS_OPERATIVO
-- BEFORE INSERT OR UPDATE OF Matricula ON Viaje, por fila.
-- Regla: no puede existir un viaje con un bus inexistente o no operativo.
-- Errores: -20041 no operativo, -20042 inexistente.
-- ============================================================
CREATE OR REPLACE TRIGGER trg_p4_viaje_bus_operativo
BEFORE INSERT OR UPDATE OF Matricula ON Viaje
FOR EACH ROW
DECLARE
    v_estado Bus.Estado%TYPE;
BEGIN
    SELECT Estado INTO v_estado
      FROM Bus
     WHERE Matricula = :NEW.Matricula;

    IF NVL(v_estado, 'DESCONOCIDO') <> 'OPERATIVO' THEN
        RAISE_APPLICATION_ERROR(-20041, 'El bus ' || :NEW.Matricula || ' no esta OPERATIVO.');
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20042, 'El bus ' || :NEW.Matricula || ' no existe.');
END;
/

-- ============================================================
-- F-TRG-02 | TRG_P4_BONO_CADUCADO
-- BEFORE UPDATE OF Saldo ON Bono, por fila, cuando el saldo aumenta.
-- Regla: un bono caducado no se puede recargar.
-- Error: -20043.
-- ============================================================
CREATE OR REPLACE TRIGGER trg_p4_bono_caducado
BEFORE UPDATE OF Saldo ON Bono
FOR EACH ROW
WHEN (NEW.Saldo > NVL(OLD.Saldo, 0))
BEGIN
    IF :OLD.FechaCaducidad IS NOT NULL AND :OLD.FechaCaducidad < SYSDATE THEN
        RAISE_APPLICATION_ERROR(-20043, 'No se puede recargar un bono caducado (cliente ' ||
                                        :OLD.IdCliente || ', bono ' || :OLD.NumBono || ').');
    END IF;
END;
/

-- ============================================================
-- F-TRG-03 | TRG_P4_AUDITA_BILLETE
-- AFTER INSERT OR DELETE ON Billete, por fila. Accion automatica:
-- registra el alta/baja en Auditoria_P4_Bus.
-- ============================================================
CREATE OR REPLACE TRIGGER trg_p4_audita_billete
AFTER INSERT OR DELETE ON Billete
FOR EACH ROW
BEGIN
    IF INSERTING THEN
        INSERT INTO Auditoria_P4_Bus (Tabla, Evento, Clave, Detalle)
        VALUES ('BILLETE', 'INSERT', TO_CHAR(:NEW.CodBillete), 'Bus ' || :NEW.Matricula_Bus);
    ELSE
        INSERT INTO Auditoria_P4_Bus (Tabla, Evento, Clave, Detalle)
        VALUES ('BILLETE', 'DELETE', TO_CHAR(:OLD.CodBillete), 'Bus ' || :OLD.Matricula_Bus);
    END IF;
END;
/

-- ============================================================
-- F-TRG-04 | TRG_P4_BUS_BORRADO
-- BEFORE DELETE ON Bus, por fila.
-- Regla: no se borra un bus que tenga viajes o billetes.
-- Error: -20044.
-- ============================================================
CREATE OR REPLACE TRIGGER trg_p4_bus_borrado
BEFORE DELETE ON Bus
FOR EACH ROW
DECLARE
    v_viajes   NUMBER;
    v_billetes NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_viajes   FROM Viaje   WHERE Matricula = :OLD.Matricula;
    SELECT COUNT(*) INTO v_billetes FROM Billete WHERE Matricula_Bus = :OLD.Matricula;

    IF v_viajes + v_billetes > 0 THEN
        RAISE_APPLICATION_ERROR(-20044, 'El bus ' || :OLD.Matricula ||
            ' tiene datos asociados (viajes=' || v_viajes || ', billetes=' || v_billetes || ').');
    END IF;
END;
/

-- -------------------------------------------------------------------------------------------
-- 3. PRUEBAS (bloque anonimo; al final ROLLBACK y comprobacion de restauracion)
-- -------------------------------------------------------------------------------------------
DECLARE
    v_msg VARCHAR2(300);
    v_num NUMBER;
    v_txt VARCHAR2(60);
    v_ant NUMBER;
    v_sal NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('==================== PRUEBAS P4 ====================');

    -- -------- F-PL-01 --------
    DBMS_OUTPUT.PUT_LINE('---- F-PL-01 pr_vender_billete ----');
    pr_vender_billete(9100, '1234-ABC', v_msg);
    DBMS_OUTPUT.PUT_LINE('Caso valido: ' || v_msg);
    SELECT COUNT(*) INTO v_num FROM Billete WHERE CodBillete = 9100;
    DBMS_OUTPUT.PUT_LINE('Billetes 9100 en tabla: ' || v_num || ' (esperado 1)');

    pr_vender_billete(9100, '1234-ABC', v_msg);
    DBMS_OUTPUT.PUT_LINE('Caso duplicado: ' || v_msg);

    BEGIN
        pr_vender_billete(9101, '9999-ZZZ', v_msg);
        DBMS_OUTPUT.PUT_LINE('ERROR: no se detecto el bus inexistente');
    EXCEPTION WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Caso excepcion (bus inexistente): ' || SQLERRM);
    END;
    SELECT COUNT(*) INTO v_num FROM Billete WHERE CodBillete = 9101;
    DBMS_OUTPUT.PUT_LINE('Billetes 9101 en tabla: ' || v_num || ' (esperado 0)');

    -- -------- F-PL-02 --------
    DBMS_OUTPUT.PUT_LINE('---- F-PL-02 fn_ingresos_ruta ----');
    DBMS_OUTPUT.PUT_LINE('Ingresos ruta 101: ' || fn_ingresos_ruta(101) || ' (esperado 57.5)');
    DBMS_OUTPUT.PUT_LINE('Ingresos ruta 999: ' || fn_ingresos_ruta(999) || ' (esperado 0)');

    -- -------- F-PL-03 --------
    DBMS_OUTPUT.PUT_LINE('---- F-PL-03 pr_subir_pasajero ----');
    pr_subir_pasajero(3, 50, v_msg);
    DBMS_OUTPUT.PUT_LINE('Caso valido: ' || v_msg);
    SELECT COUNT(*) INTO v_num FROM Viaje_Lleva_Pasajero WHERE IdViaje = 3;
    DBMS_OUTPUT.PUT_LINE('Pasajeros del viaje 3: ' || v_num || ' (esperado 1)');

    pr_subir_pasajero(3, 50, v_msg);
    DBMS_OUTPUT.PUT_LINE('Caso duplicado: ' || v_msg);

    BEGIN
        pr_subir_pasajero(999999, 50, v_msg);
        DBMS_OUTPUT.PUT_LINE('ERROR: no se detecto el viaje inexistente');
    EXCEPTION WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Caso excepcion (viaje inexistente): ' || SQLERRM);
    END;

    -- -------- F-PL-04 --------
    DBMS_OUTPUT.PUT_LINE('---- F-PL-04 pr_aumentar_salario ----');
    SELECT Salario INTO v_ant FROM Empleado WHERE NumEmpleado = 1;
    pr_aumentar_salario('CONDUCTOR', 10, v_num);
    SELECT Salario INTO v_sal FROM Empleado WHERE NumEmpleado = 1;
    DBMS_OUTPUT.PUT_LINE('Afectados: ' || v_num || ' (esperado 1); salario ' || v_ant || ' -> ' || v_sal);
    SELECT COUNT(*) INTO v_num FROM Auditoria_Empleado_Salario WHERE NumEmpleado = 1;
    DBMS_OUTPUT.PUT_LINE('Filas de auditoria de salario del empleado 1: ' || v_num || ' (esperado 1)');

    BEGIN
        pr_aumentar_salario('CONDUCTOR', 0, v_num);
        DBMS_OUTPUT.PUT_LINE('ERROR: no se detecto el porcentaje invalido');
    EXCEPTION WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Caso excepcion (porcentaje 0): ' || SQLERRM);
    END;

    -- -------- F-PL-05 --------
    DBMS_OUTPUT.PUT_LINE('---- F-PL-05 fn_bus_mas_viajes ----');
    DBMS_OUTPUT.PUT_LINE('Bus con mas viajes: ' || fn_bus_mas_viajes() || ' (esperado 1234-ABC)');

    -- -------- F-PL-06 --------
    DBMS_OUTPUT.PUT_LINE('---- F-PL-06 pr_revisar_buses ----');
    pr_revisar_buses();

    -- -------- F-TRG-01 --------
    DBMS_OUTPUT.PUT_LINE('---- F-TRG-01 viaje con bus operativo ----');
    INSERT INTO Viaje (Matricula, IdRuta, FechaHoraSalida)
    VALUES ('1234-ABC', 101, TIMESTAMP '2026-06-01 09:00:00');
    DBMS_OUTPUT.PUT_LINE('Caso valido: viaje insertado');
    BEGIN
        INSERT INTO Viaje (Matricula, IdRuta, FechaHoraSalida)
        VALUES ('9999-ZZZ', 101, TIMESTAMP '2026-06-01 09:00:00');
        DBMS_OUTPUT.PUT_LINE('ERROR: no se detecto el bus inexistente');
    EXCEPTION WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Caso rechazado (bus inexistente): ' || SQLERRM);
    END;

    -- -------- F-TRG-02 --------
    DBMS_OUTPUT.PUT_LINE('---- F-TRG-02 recarga de bono caducado ----');
    INSERT INTO Bono (IdCliente, NumBono, FechaCaducidad, Saldo, TipoBono, DistanciaValidez)
    VALUES (50, 999, DATE '2020-01-01', 10, 'MENSUAL', 5);
    BEGIN
        UPDATE Bono SET Saldo = Saldo + 10 WHERE IdCliente = 50 AND NumBono = 999;
        DBMS_OUTPUT.PUT_LINE('ERROR: no se detecto el bono caducado');
    EXCEPTION WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Caso rechazado (bono caducado): ' || SQLERRM);
    END;
    UPDATE Bono SET Saldo = Saldo + 10 WHERE IdCliente = 50 AND NumBono = 1;
    DBMS_OUTPUT.PUT_LINE('Caso valido: bono vigente recargado');

    -- -------- F-TRG-03 --------
    DBMS_OUTPUT.PUT_LINE('---- F-TRG-03 auditoria automatica de billetes ----');
    SELECT COUNT(*) INTO v_num FROM Auditoria_P4_Bus WHERE Tabla = 'BILLETE' AND Clave = '9100';
    DBMS_OUTPUT.PUT_LINE('Auditorias del billete 9100 tras el alta: ' || v_num || ' (esperado 1)');
    DELETE FROM Billete WHERE CodBillete = 9100;
    SELECT COUNT(*) INTO v_num FROM Auditoria_P4_Bus WHERE Tabla = 'BILLETE' AND Clave = '9100';
    DBMS_OUTPUT.PUT_LINE('Auditorias del billete 9100 tras el borrado: ' || v_num || ' (esperado 2)');

    -- -------- F-TRG-04 --------
    DBMS_OUTPUT.PUT_LINE('---- F-TRG-04 borrado de bus con datos ----');
    BEGIN
        DELETE FROM Bus WHERE Matricula = '1234-ABC';
        DBMS_OUTPUT.PUT_LINE('ERROR: no se detecto el bus con datos');
    EXCEPTION WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Caso rechazado (bus con datos): ' || SQLERRM);
    END;
    INSERT INTO Bus (Matricula, NumEmpleado_Conductor, Modelo, Estado, Plaza)
    VALUES ('TEST-001', 1, 'Bus de prueba', 'OPERATIVO', 10);
    DELETE FROM Bus WHERE Matricula = 'TEST-001';
    DBMS_OUTPUT.PUT_LINE('Caso valido: bus sin datos borrado');

    -- -------- restauracion --------
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('---- Restauracion (ROLLBACK) ----');
    SELECT COUNT(*) INTO v_num FROM Billete;
    DBMS_OUTPUT.PUT_LINE('Billetes tras ROLLBACK: ' || v_num || ' (esperado 2)');
    SELECT Salario INTO v_num FROM Empleado WHERE NumEmpleado = 1;
    DBMS_OUTPUT.PUT_LINE('Salario del empleado 1 tras ROLLBACK: ' || v_num || ' (esperado 2500)');
    SELECT COUNT(*) INTO v_num FROM Bono;
    DBMS_OUTPUT.PUT_LINE('Bonos tras ROLLBACK: ' || v_num || ' (esperado 1)');
    SELECT COUNT(*) INTO v_num FROM Cliente;
    DBMS_OUTPUT.PUT_LINE('Clientes tras ROLLBACK: ' || v_num || ' (esperado 2)');
    SELECT COUNT(*) INTO v_num FROM Auditoria_P4_Bus;
    DBMS_OUTPUT.PUT_LINE('Auditorias P4 tras ROLLBACK: ' || v_num || ' (esperado 0)');

    DBMS_OUTPUT.PUT_LINE('==================== FIN PRUEBAS P4 ====================');
END;
/

-- Red de seguridad: si el bloque anterior abortara, los datos de prueba no quedan.
ROLLBACK;

-- -------------------------------------------------------------------------------------------
-- 4. CIERRE: estado de los objetos P4 (deben estar VALID)
-- -------------------------------------------------------------------------------------------
PROMPT ============================================================
PROMPT Objetos P4 y su estado
PROMPT ============================================================
SELECT object_name, object_type, status
FROM user_objects
WHERE object_name IN ('PR_VENDER_BILLETE','FN_INGRESOS_RUTA','PR_SUBIR_PASAJERO',
                      'PR_AUMENTAR_SALARIO','FN_BUS_MAS_VIAJES','PR_REVISAR_BUSES')
ORDER BY object_name;

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name LIKE 'TRG_P4%'
ORDER BY object_name;

PROMPT ============================================================
PROMPT Errores de compilacion (deberia estar vacio)
PROMPT ============================================================
SELECT name, type, line, position, text
FROM user_errors
ORDER BY name, sequence;

COMMIT;

-- ===========================================================================================
-- SIGUIENTE BLOQUE ENCADENADO
-- ===========================================================================================
