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
SELECT cluster_name, tablespace_name, status
FROM user_clusters
WHERE cluster_name IN ('CL_RUTA_PASA', 'CL_EMPLEADO_SUB')
ORDER BY cluster_name;

SELECT table_name, cluster_name
FROM user_tables
WHERE cluster_name IS NOT NULL
ORDER BY table_name;
