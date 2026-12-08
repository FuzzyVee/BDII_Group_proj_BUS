-- ===========================================================================================
-- ENTREGA 3 - Clusters.sql (P3: fichas F-CLU-01 y F-CLU-02)
-- Proyecto BDII [[BUSSESS]] - BDII5_BDII_5::BUS
-- ===========================================================================================
-- Ejecutar como ALUMNO, despues de Inserts.sql, dentro de Main_ALUMNO.sql.
-- Reejecutable: elimina antes las replicas _CL y los clusters si existen.
--
-- Clúster indexado de DOS tablas (el enunciado no exige crear dos clústeres;
-- aqui se crean dos para estudiar dos parejas distintas):
--   C1: Ruta + Ruta_PasaPor_Estacion       (clave IdRuta)
--   C2: Empleado + Conductor/Mecanico      (clave NumEmpleado)
--
-- Las tablas originales de BUS.sql NO se tocan: se comparan organizacion
-- heap y clúster. Por cada clúster:
--   1. crear clúster + indice + tablas copia con restricciones equivalentes
--   2. cargar las copias desde las originales
--   3. comprobar equivalencia (recuentos y diferencias en AMBOS sentidos)
--   4. dos operaciones distintas con plan sobre original y copia
--   5. una operacion valida y otra rechazada sobre las copias, restaurando
--   6. media y maximo de filas por clave del clúster
-- ===========================================================================================

SET ECHO ON;
SET FEEDBACK ON;
SET SERVEROUTPUT ON;
SET SQLBLANKLINES ON;
SET LINESIZE 300;
SET PAGESIZE 200;

-- ===========================================================================================
-- C1 · F-CLU-01 (JOIN por la clave del clúster)  y  F-CLU-02 (una sola tabla, otra clave)
-- ===========================================================================================

PROMPT ============================================================
PROMPT C1 · limpieza y creacion del cluster Ruta / Ruta_PasaPor_Estacion
PROMPT ============================================================
BEGIN EXECUTE IMMEDIATE 'DROP TABLE Ruta_PasaPor_Estacion_Cl'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE Ruta_Cl'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP CLUSTER cl_ruta_pasa'; EXCEPTION WHEN OTHERS THEN NULL; END;
/

CREATE CLUSTER cl_ruta_pasa (IdRuta NUMBER(10))
    SIZE 1024
    TABLESPACE ts_bus_datos;

-- El indice del cluster debe existir ANTES de insertar los datos.
CREATE INDEX idx_cl_ruta_pasa ON CLUSTER cl_ruta_pasa TABLESPACE ts_bus_datos;

CREATE TABLE Ruta_Cl (
    IdRuta          NUMBER(10)    NOT NULL,
    Origen_Destino  VARCHAR2(100) NOT NULL,
    TiempoEstimado  NUMBER(5)     NOT NULL,
    CONSTRAINT pk_ruta_cl PRIMARY KEY (IdRuta),
    CONSTRAINT ck_ruta_cl_tiempo CHECK (TiempoEstimado >= 0)
) CLUSTER cl_ruta_pasa(IdRuta);

CREATE TABLE Ruta_PasaPor_Estacion_Cl (
    IdRuta      NUMBER(10) NOT NULL,
    CodEstacion NUMBER(10) NOT NULL,
    Fecha       DATE NOT NULL,
    CONSTRAINT pk_rpe_cl PRIMARY KEY (IdRuta, CodEstacion, Fecha),
    -- La FK entre tablas copiadas apunta a la COPIA, no a la original:
    CONSTRAINT fk_rpe_cl_ruta FOREIGN KEY (IdRuta) REFERENCES Ruta_Cl(IdRuta)
) CLUSTER cl_ruta_pasa(IdRuta);

INSERT INTO Ruta_Cl (IdRuta, Origen_Destino, TiempoEstimado)
SELECT IdRuta, Origen_Destino, TiempoEstimado FROM Ruta;

INSERT INTO Ruta_PasaPor_Estacion_Cl (IdRuta, CodEstacion, Fecha)
SELECT IdRuta, CodEstacion, Fecha FROM Ruta_PasaPor_Estacion;

COMMIT;

PROMPT Definicion en el diccionario (USER_CLUSTERS, USER_TABLES, USER_INDEXES, USER_CONSTRAINTS):
SELECT cluster_name, tablespace_name FROM user_clusters WHERE cluster_name = 'CL_RUTA_PASA';
SELECT table_name, cluster_name FROM user_tables WHERE cluster_name = 'CL_RUTA_PASA' ORDER BY table_name;
SELECT index_name, table_name FROM user_indexes WHERE index_name = 'IDX_CL_RUTA_PASA';
SELECT table_name, constraint_name, constraint_type FROM user_constraints
WHERE table_name IN ('RUTA_CL', 'RUTA_PASAPOR_ESTACION_CL') ORDER BY table_name, constraint_type;

PROMPT Equivalencia originales / copias (recuentos):
SELECT 'RUTA original' origen, COUNT(*) filas FROM Ruta
UNION ALL SELECT 'RUTA_Cl copia', COUNT(*) FROM Ruta_Cl
UNION ALL SELECT 'RPE original', COUNT(*) FROM Ruta_PasaPor_Estacion
UNION ALL SELECT 'RPE_Cl copia', COUNT(*) FROM Ruta_PasaPor_Estacion_Cl;

PROMPT Equivalencia originales / copias (diferencias en ambos sentidos, deben ser 0):
SELECT 'RUTA orig - copia' AS diferencia, COUNT(*) AS filas FROM (
    SELECT IdRuta, Origen_Destino, TiempoEstimado FROM Ruta
    MINUS
    SELECT IdRuta, Origen_Destino, TiempoEstimado FROM Ruta_Cl)
UNION ALL
SELECT 'RUTA copia - orig', COUNT(*) FROM (
    SELECT IdRuta, Origen_Destino, TiempoEstimado FROM Ruta_Cl
    MINUS
    SELECT IdRuta, Origen_Destino, TiempoEstimado FROM Ruta)
UNION ALL
SELECT 'RPE orig - copia', COUNT(*) FROM (
    SELECT IdRuta, CodEstacion, Fecha FROM Ruta_PasaPor_Estacion
    MINUS
    SELECT IdRuta, CodEstacion, Fecha FROM Ruta_PasaPor_Estacion_Cl)
UNION ALL
SELECT 'RPE copia - orig', COUNT(*) FROM (
    SELECT IdRuta, CodEstacion, Fecha FROM Ruta_PasaPor_Estacion_Cl
    MINUS
    SELECT IdRuta, CodEstacion, Fecha FROM Ruta_PasaPor_Estacion);

PROMPT Distribucion: media y maximo de filas por clave del cluster (IdRuta):
SELECT ROUND(AVG(cnt), 2) AS media, MAX(cnt) AS maximo
FROM (SELECT IdRuta, COUNT(*) cnt FROM Ruta_PasaPor_Estacion GROUP BY IdRuta);

PROMPT --- F-CLU-01: JOIN por la clave del cluster (original) ===
EXPLAIN PLAN FOR
SELECT r.Origen_Destino, e.CodEstacion, e.Fecha
FROM Ruta r
JOIN Ruta_PasaPor_Estacion e ON e.IdRuta = r.IdRuta
WHERE r.IdRuta = 101;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

PROMPT --- F-CLU-01: mismo JOIN sobre las tablas del cluster ===
EXPLAIN PLAN FOR
SELECT r.Origen_Destino, e.CodEstacion, e.Fecha
FROM Ruta_Cl r
JOIN Ruta_PasaPor_Estacion_Cl e ON e.IdRuta = r.IdRuta
WHERE r.IdRuta = 101;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

PROMPT Comprobacion F-CLU-01: mismos resultados original y copia:
SELECT 'original' AS origen, COUNT(*) AS filas FROM (
    SELECT r.Origen_Destino, e.CodEstacion, e.Fecha
    FROM Ruta r JOIN Ruta_PasaPor_Estacion e ON e.IdRuta = r.IdRuta
    WHERE r.IdRuta = 101)
UNION ALL
SELECT 'cluster', COUNT(*) FROM (
    SELECT r.Origen_Destino, e.CodEstacion, e.Fecha
    FROM Ruta_Cl r JOIN Ruta_PasaPor_Estacion_Cl e ON e.IdRuta = r.IdRuta
    WHERE r.IdRuta = 101);

PROMPT --- F-CLU-02: operacion menos favorable, una sola tabla por otra clave (original) ===
EXPLAIN PLAN FOR
SELECT CodEstacion, Fecha
FROM Ruta_PasaPor_Estacion
WHERE CodEstacion = 100;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

PROMPT --- F-CLU-02: misma operacion sobre la tabla del cluster ===
EXPLAIN PLAN FOR
SELECT CodEstacion, Fecha
FROM Ruta_PasaPor_Estacion_Cl
WHERE CodEstacion = 100;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

PROMPT Comprobacion F-CLU-02: mismos resultados original y copia:
SELECT 'original' AS origen, COUNT(*) AS filas FROM Ruta_PasaPor_Estacion WHERE CodEstacion = 100
UNION ALL
SELECT 'cluster', COUNT(*) FROM Ruta_PasaPor_Estacion_Cl WHERE CodEstacion = 100;

PROMPT --- Operacion VALIDA sobre las copias (se deshace con ROLLBACK) ===
INSERT INTO Ruta_Cl (IdRuta, Origen_Destino, TiempoEstimado) VALUES (102, 'Santiago - Vigo', 60);
INSERT INTO Ruta_PasaPor_Estacion_Cl (IdRuta, CodEstacion, Fecha)
VALUES (102, 100, DATE '2026-02-02');
SELECT 'RUTA_Cl' AS copia, COUNT(*) AS filas FROM Ruta_Cl
UNION ALL SELECT 'RPE_Cl', COUNT(*) FROM Ruta_PasaPor_Estacion_Cl;

PROMPT --- Operacion RECHAZADA sobre las copias (FK inexistente, se espera ORA-02291) ===
BEGIN
    INSERT INTO Ruta_PasaPor_Estacion_Cl (IdRuta, CodEstacion, Fecha)
    VALUES (999, 100, DATE '2026-02-02');
    DBMS_OUTPUT.PUT_LINE('ERROR: se permitio una ruta inexistente');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('OK FK rechazada: ' || SQLERRM);
END;
/

ROLLBACK;
PROMPT Tras ROLLBACK, las copias vuelven al estado inicial:
SELECT 'RUTA_Cl' AS copia, COUNT(*) AS filas FROM Ruta_Cl
UNION ALL SELECT 'RPE_Cl', COUNT(*) FROM Ruta_PasaPor_Estacion_Cl;

-- ===========================================================================================
-- C2 · ficha adicional: Empleado + Conductor + Mecanico (clave NumEmpleado)
-- ===========================================================================================

PROMPT ============================================================
PROMPT C2 · cluster Empleado / Conductor / Mecanico
PROMPT ============================================================
BEGIN EXECUTE IMMEDIATE 'DROP TABLE Mecanico_Cl'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE Conductor_Cl'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP TABLE Empleado_Cl'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP CLUSTER cl_empleado_sub'; EXCEPTION WHEN OTHERS THEN NULL; END;
/

CREATE CLUSTER cl_empleado_sub (NumEmpleado NUMBER(10))
    SIZE 1024
    TABLESPACE ts_bus_datos;

CREATE INDEX idx_cl_empleado_sub ON CLUSTER cl_empleado_sub TABLESPACE ts_bus_datos;

CREATE TABLE Empleado_Cl (
    NumEmpleado            NUMBER(10) NOT NULL,
    Nombre                 VARCHAR2(50) NOT NULL,
    Salario                NUMBER(10) NOT NULL,
    NumEmpleado_Supervisor NUMBER(10),
    TipoEmpleado           VARCHAR2(20),
    CONSTRAINT pk_empleado_cl PRIMARY KEY (NumEmpleado)
) CLUSTER cl_empleado_sub(NumEmpleado);

CREATE TABLE Conductor_Cl (
    NumEmpleado NUMBER(10) NOT NULL,
    CONSTRAINT pk_conductor_cl PRIMARY KEY (NumEmpleado),
    CONSTRAINT fk_conductor_cl FOREIGN KEY (NumEmpleado) REFERENCES Empleado_Cl(NumEmpleado)
) CLUSTER cl_empleado_sub(NumEmpleado);

CREATE TABLE Mecanico_Cl (
    NumEmpleado NUMBER(10) NOT NULL,
    CodTaller   NUMBER(10) NOT NULL,
    CONSTRAINT pk_mecanico_cl PRIMARY KEY (NumEmpleado),
    CONSTRAINT fk_mecanico_cl FOREIGN KEY (NumEmpleado) REFERENCES Empleado_Cl(NumEmpleado)
) CLUSTER cl_empleado_sub(NumEmpleado);

INSERT INTO Empleado_Cl (NumEmpleado, Nombre, Salario, NumEmpleado_Supervisor, TipoEmpleado)
SELECT NumEmpleado, Nombre, Salario, NumEmpleado_Supervisor, TipoEmpleado FROM Empleado;

INSERT INTO Conductor_Cl (NumEmpleado) SELECT NumEmpleado FROM Conductor;

INSERT INTO Mecanico_Cl (NumEmpleado, CodTaller) SELECT NumEmpleado, CodTaller FROM Mecanico;

COMMIT;

PROMPT Equivalencia originales / copias (diferencias en ambos sentidos, deben ser 0):
SELECT 'EMPLEADO orig - copia' AS diferencia, COUNT(*) AS filas FROM (
    SELECT NumEmpleado, Nombre, Salario, NumEmpleado_Supervisor, TipoEmpleado FROM Empleado
    MINUS
    SELECT NumEmpleado, Nombre, Salario, NumEmpleado_Supervisor, TipoEmpleado FROM Empleado_Cl)
UNION ALL
SELECT 'EMPLEADO copia - orig', COUNT(*) FROM (
    SELECT NumEmpleado, Nombre, Salario, NumEmpleado_Supervisor, TipoEmpleado FROM Empleado_Cl
    MINUS
    SELECT NumEmpleado, Nombre, Salario, NumEmpleado_Supervisor, TipoEmpleado FROM Empleado)
UNION ALL
SELECT 'CONDUCTOR orig - copia', COUNT(*) FROM (
    SELECT NumEmpleado FROM Conductor MINUS SELECT NumEmpleado FROM Conductor_Cl)
UNION ALL
SELECT 'CONDUCTOR copia - orig', COUNT(*) FROM (
    SELECT NumEmpleado FROM Conductor_Cl MINUS SELECT NumEmpleado FROM Conductor)
UNION ALL
SELECT 'MECANICO orig - copia', COUNT(*) FROM (
    SELECT NumEmpleado, CodTaller FROM Mecanico MINUS SELECT NumEmpleado, CodTaller FROM Mecanico_Cl)
UNION ALL
SELECT 'MECANICO copia - orig', COUNT(*) FROM (
    SELECT NumEmpleado, CodTaller FROM Mecanico_Cl MINUS SELECT NumEmpleado, CodTaller FROM Mecanico);

PROMPT --- Consulta tipo C2: empleado con su rol de conductor/mecanico (original) ===
EXPLAIN PLAN FOR
SELECT e.NumEmpleado, e.Nombre, c.NumEmpleado AS es_conductor,
       m.CodTaller AS taller_si_mecanico
FROM Empleado e
LEFT JOIN Conductor c ON c.NumEmpleado = e.NumEmpleado
LEFT JOIN Mecanico  m ON m.NumEmpleado = e.NumEmpleado
WHERE e.NumEmpleado = 1;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

PROMPT --- Consulta tipo C2 sobre las tablas del cluster ===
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
