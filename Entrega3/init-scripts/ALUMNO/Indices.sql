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
