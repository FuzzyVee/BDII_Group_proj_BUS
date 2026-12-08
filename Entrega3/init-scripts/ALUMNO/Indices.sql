-- ===========================================================================================
-- ENTREGA 3 - Indices.sql (P3: las cuatro fichas de indices B+)
-- Proyecto BDII [[BUSSESS]] - BDII5_BDII_5::BUS
-- ===========================================================================================
-- Ejecutar como ALUMNO, despues de Inserts.sql, dentro de Main_ALUMNO.sql.
--
-- Las cuatro fichas que exige el enunciado P3, cada una con su contraste
-- ANTES / DESPUES (plan, resultados y decision):
--
--   F-IND-01 (I1) indice simple     Viaje(FechaHoraSalida)      -> pocas vs muchas filas
--   F-IND-02 (I2) indice compuesto  Viaje(Matricula, FechaHoraSalida)
--                                  -> justifica el orden (igualdad antes que rango)
--                                  -> prueba la variante SIN la primera columna
--   F-IND-03 (I3) indice funcional  Viaje(TRUNC(FechaHoraSalida))
--                                  -> consulta con la expresion vs consulta de control
--   F-IND-04 (I4) solo-indice       Viaje(IdRuta, FechaHoraSalida)
--                                  -> consulta cubierta + efecto de ORDER BY
--
-- Todas las tablas estudiadas tienen datos reales (Viaje tiene 10.000+ filas
-- cargadas por Inserts.sql) y no se anaden columnas artificiales: los indices
-- usan columnas ya presentes en el esquema de P1.
-- Reejecutable: cada ficha elimina su indice antes de crearlo.
-- ===========================================================================================

SET ECHO ON;
SET FEEDBACK ON;
SET SERVEROUTPUT ON;
SET LINESIZE 300;
SET PAGESIZE 200;

-- Estadisticas iniciales de las tablas estudiadas (optimizador con datos reales).
BEGIN DBMS_STATS.GATHER_TABLE_STATS(USER, 'VIAJE', cascade => TRUE); END;
/

-- Indices P3 de una ejecucion anterior (por si se lanza suelto, sin BUS.sql).
BEGIN EXECUTE IMMEDIATE 'DROP INDEX idx_p3_viaje_fecha';     EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP INDEX idx_p3_viaje_bus_fecha'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP INDEX idx_p3_viaje_dia';       EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP INDEX idx_p3_viaje_covering';  EXCEPTION WHEN OTHERS THEN NULL; END;
/

-- ===========================================================================================
-- F-IND-01 · I1 · indice simple sobre Viaje(FechaHoraSalida)
-- ===========================================================================================
-- Operacion: consulta parametrizable de viajes por periodo (misma SQL, ventana
-- distinta): pocas filas (1 dia) frente a muchas filas (90 dias).
-- Hipotesis: el indice convierte el FULL SCAN de 10.000 filas en un acceso por
-- rango, tanto mas rentable cuanto mas selectivo es el filtro.
-- ===========================================================================================

PROMPT ============================================================
PROMPT F-IND-01 · I1 · Viaje(FechaHoraSalida)
PROMPT ============================================================
PROMPT Distribucion de los filtros (filas y % sobre Viaje):
SELECT f.filtro, f.filas, ROUND(f.filas * 100 / t.total, 2) AS pct
FROM (
    SELECT 'pocas  (1 dia)' AS filtro, COUNT(*) AS filas
    FROM Viaje
    WHERE FechaHoraSalida >= TIMESTAMP '2025-03-01 00:00:00'
      AND FechaHoraSalida <  TIMESTAMP '2025-03-02 00:00:00'
    UNION ALL
    SELECT 'muchas (90 dias)', COUNT(*)
    FROM Viaje
    WHERE FechaHoraSalida >= TIMESTAMP '2025-03-01 00:00:00'
      AND FechaHoraSalida <  TIMESTAMP '2025-05-30 00:00:00'
) f
CROSS JOIN (SELECT COUNT(*) AS total FROM Viaje) t;

PROMPT --- ANTES de crear I1: plan con pocas filas ===
EXPLAIN PLAN FOR
SELECT IdViaje, Matricula, FechaHoraSalida
FROM Viaje
WHERE FechaHoraSalida >= TIMESTAMP '2025-03-01 00:00:00'
  AND FechaHoraSalida <  TIMESTAMP '2025-03-02 00:00:00';
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

PROMPT --- ANTES de crear I1: plan con muchas filas ===
EXPLAIN PLAN FOR
SELECT IdViaje, Matricula, FechaHoraSalida
FROM Viaje
WHERE FechaHoraSalida >= TIMESTAMP '2025-03-01 00:00:00'
  AND FechaHoraSalida <  TIMESTAMP '2025-05-30 00:00:00';
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

CREATE INDEX idx_p3_viaje_fecha ON Viaje(FechaHoraSalida) TABLESPACE ts_bus_indices;
BEGIN DBMS_STATS.GATHER_TABLE_STATS(USER, 'VIAJE', cascade => TRUE); END;
/

PROMPT Definicion en el diccionario (USER_INDEXES / USER_IND_COLUMNS):
SELECT index_name, index_type, uniqueness, status, num_rows, leaf_blocks
FROM user_indexes WHERE index_name = 'IDX_P3_VIAJE_FECHA';
SELECT index_name, column_position, column_name
FROM user_ind_columns WHERE index_name = 'IDX_P3_VIAJE_FECHA'
ORDER BY column_position;

PROMPT --- DESPUES de crear I1: mismo plan para pocas filas ===
EXPLAIN PLAN FOR
SELECT IdViaje, Matricula, FechaHoraSalida
FROM Viaje
WHERE FechaHoraSalida >= TIMESTAMP '2025-03-01 00:00:00'
  AND FechaHoraSalida <  TIMESTAMP '2025-03-02 00:00:00';
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

PROMPT --- DESPUES de crear I1: mismo plan para muchas filas ===
EXPLAIN PLAN FOR
SELECT IdViaje, Matricula, FechaHoraSalida
FROM Viaje
WHERE FechaHoraSalida >= TIMESTAMP '2025-03-01 00:00:00'
  AND FechaHoraSalida <  TIMESTAMP '2025-05-30 00:00:00';
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

PROMPT Comprobacion: el resultado no cambia al existir el indice:
SELECT 'pocas  (1 dia)'  AS filtro, COUNT(*) AS filas FROM Viaje
WHERE FechaHoraSalida >= TIMESTAMP '2025-03-01 00:00:00'
  AND FechaHoraSalida <  TIMESTAMP '2025-03-02 00:00:00'
UNION ALL
SELECT 'muchas (90 dias)', COUNT(*) FROM Viaje
WHERE FechaHoraSalida >= TIMESTAMP '2025-03-01 00:00:00'
  AND FechaHoraSalida <  TIMESTAMP '2025-05-30 00:00:00';

-- Decision I1: se mantiene. Es el indice de rango mas general sobre Viaje y
-- sirve de referencia para comparar los otros tres.

-- ===========================================================================================
-- F-IND-02 · I2 · indice compuesto sobre Viaje(Matricula, FechaHoraSalida)
-- ===========================================================================================
-- Operacion: viajes de un bus en un periodo (igualdad + rango).
-- Orden de columnas: primero la IGUALDAD (Matricula) y despues el RANGO
-- (FechaHoraSalida); al reves el rango obligaria a recorrer todas las fechas.
-- Variante obligatoria: la misma consulta SIN la primera columna (solo fechas),
-- que no puede aprovechar el compuesto.
-- ===========================================================================================

PROMPT ============================================================
PROMPT F-IND-02 · I2 · Viaje(Matricula, FechaHoraSalida)
PROMPT ============================================================
PROMPT Distribucion de los filtros:
SELECT f.filtro, f.filas, ROUND(f.filas * 100 / t.total, 2) AS pct
FROM (
    SELECT 'con Matricula + semana' AS filtro, COUNT(*) AS filas
    FROM Viaje
    WHERE Matricula = '1234-ABC'
      AND FechaHoraSalida >= TIMESTAMP '2025-03-01 00:00:00'
      AND FechaHoraSalida <  TIMESTAMP '2025-03-08 00:00:00'
    UNION ALL
    SELECT 'solo semana (sin 1a columna)', COUNT(*)
    FROM Viaje
    WHERE FechaHoraSalida >= TIMESTAMP '2025-03-01 00:00:00'
      AND FechaHoraSalida <  TIMESTAMP '2025-03-08 00:00:00'
) f
CROSS JOIN (SELECT COUNT(*) AS total FROM Viaje) t;

PROMPT --- ANTES de crear I2: plan con igualdad + rango ===
EXPLAIN PLAN FOR
SELECT IdViaje, Matricula, FechaHoraSalida
FROM Viaje
WHERE Matricula = '1234-ABC'
  AND FechaHoraSalida >= TIMESTAMP '2025-03-01 00:00:00'
  AND FechaHoraSalida <  TIMESTAMP '2025-03-08 00:00:00';
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

PROMPT --- ANTES de crear I2: plan de la variante SIN la primera columna ===
EXPLAIN PLAN FOR
SELECT IdViaje, Matricula, FechaHoraSalida
FROM Viaje
WHERE FechaHoraSalida >= TIMESTAMP '2025-03-01 00:00:00'
  AND FechaHoraSalida <  TIMESTAMP '2025-03-08 00:00:00';
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

CREATE INDEX idx_p3_viaje_bus_fecha ON Viaje(Matricula, FechaHoraSalida) TABLESPACE ts_bus_indices;
BEGIN DBMS_STATS.GATHER_TABLE_STATS(USER, 'VIAJE', cascade => TRUE); END;
/

PROMPT Definicion en el diccionario:
SELECT index_name, index_type, uniqueness, status, num_rows, leaf_blocks
FROM user_indexes WHERE index_name = 'IDX_P3_VIAJE_BUS_FECHA';
SELECT index_name, column_position, column_name
FROM user_ind_columns WHERE index_name = 'IDX_P3_VIAJE_BUS_FECHA'
ORDER BY column_position;

PROMPT --- DESPUES de crear I2: igualdad + rango ===
EXPLAIN PLAN FOR
SELECT IdViaje, Matricula, FechaHoraSalida
FROM Viaje
WHERE Matricula = '1234-ABC'
  AND FechaHoraSalida >= TIMESTAMP '2025-03-01 00:00:00'
  AND FechaHoraSalida <  TIMESTAMP '2025-03-08 00:00:00';
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

PROMPT --- DESPUES de crear I2: variante SIN la primera columna ===
EXPLAIN PLAN FOR
SELECT IdViaje, Matricula, FechaHoraSalida
FROM Viaje
WHERE FechaHoraSalida >= TIMESTAMP '2025-03-01 00:00:00'
  AND FechaHoraSalida <  TIMESTAMP '2025-03-08 00:00:00';
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

-- Decision I2: se mantiene. Con igualdad + rango reduce filas candidatas y
-- evita el acceso por la primera columna; la variante sin Matricula no puede
-- usarlo (Oracle no lo elige), lo que confirma la dependencia del orden.

-- ===========================================================================================
-- F-IND-03 · I3 · indice funcional sobre Viaje(TRUNC(FechaHoraSalida))
-- ===========================================================================================
-- Operacion: viajes de un dia concreto.
--   Consulta con la EXPRESION indexada : TRUNC(FechaHoraSalida) = DATE '2025-03-05'
--   Consulta de CONTROL (misma franja) : filtro directo sobre la columna
-- Comparar cada consulta CONSIGO MISMA antes y despues de crear el indice.
-- ===========================================================================================

PROMPT ============================================================
PROMPT F-IND-03 · I3 · Viaje(TRUNC(FechaHoraSalida))
PROMPT ============================================================

PROMPT --- ANTES de crear I3: consulta con la expresion ===
EXPLAIN PLAN FOR
SELECT IdViaje, FechaHoraSalida
FROM Viaje
WHERE TRUNC(FechaHoraSalida) = DATE '2025-03-05';
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

PROMPT --- ANTES de crear I3: consulta de control (columna directa) ===
EXPLAIN PLAN FOR
SELECT IdViaje, FechaHoraSalida
FROM Viaje
WHERE FechaHoraSalida >= TIMESTAMP '2025-03-05 00:00:00'
  AND FechaHoraSalida <  TIMESTAMP '2025-03-06 00:00:00';
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

CREATE INDEX idx_p3_viaje_dia ON Viaje(TRUNC(FechaHoraSalida)) TABLESPACE ts_bus_indices;
BEGIN DBMS_STATS.GATHER_TABLE_STATS(USER, 'VIAJE', cascade => TRUE); END;
/

PROMPT Definicion en el diccionario (USER_INDEXES / USER_IND_EXPRESSIONS):
SELECT index_name, index_type, status, num_rows, leaf_blocks
FROM user_indexes WHERE index_name = 'IDX_P3_VIAJE_DIA';
SELECT index_name, column_expression
FROM user_ind_expressions WHERE index_name = 'IDX_P3_VIAJE_DIA';

PROMPT --- DESPUES de crear I3: misma consulta con la expresion ===
EXPLAIN PLAN FOR
SELECT IdViaje, FechaHoraSalida
FROM Viaje
WHERE TRUNC(FechaHoraSalida) = DATE '2025-03-05';
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

PROMPT --- DESPUES de crear I3: misma consulta de control ===
EXPLAIN PLAN FOR
SELECT IdViaje, FechaHoraSalida
FROM Viaje
WHERE FechaHoraSalida >= TIMESTAMP '2025-03-05 00:00:00'
  AND FechaHoraSalida <  TIMESTAMP '2025-03-06 00:00:00';
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

PROMPT Comprobacion: ambos caminos devuelven las mismas filas:
SELECT COUNT(*) AS por_expresion FROM Viaje WHERE TRUNC(FechaHoraSalida) = DATE '2025-03-05';
SELECT COUNT(*) AS por_rango      FROM Viaje
WHERE FechaHoraSalida >= TIMESTAMP '2025-03-05 00:00:00'
  AND FechaHoraSalida <  TIMESTAMP '2025-03-06 00:00:00';

-- Decision I3: se mantiene. La expresion indexada pasa a usar el indice
-- (INDEX RANGE SCAN) mientras que la consulta de control no lo usa; ademas
-- el indice funcional no sirve para filtrar por la columna desnuda.

-- ===========================================================================================
-- F-IND-04 · I4 · acceso solo-indice (covering) sobre Viaje(IdRuta, FechaHoraSalida)
-- ===========================================================================================
-- Operacion: fechas de salida de los viajes de una ruta en una semana, ordenadas.
--   Consulta A (cubierta)  : SELECT FechaHoraSalida ... WHERE IdRuta = 101 AND rango ORDER BY FechaHoraSalida
--                            todas las columnas usadas estan en el indice.
--   Consulta B (ORDER BY no cubierto): mismo filtro pero ORDER BY IdViaje.
-- Comprobar en el plan A que NO hay TABLE ACCESS y que NO hay SORT ORDER BY.
-- ===========================================================================================

PROMPT ============================================================
PROMPT F-IND-04 · I4 · Viaje(IdRuta, FechaHoraSalida)
PROMPT ============================================================
PROMPT Distribucion del filtro:
SELECT c.filas, ROUND(c.filas * 100 / t.total, 2) AS pct
FROM (
    SELECT COUNT(*) AS filas
    FROM Viaje
    WHERE IdRuta = 101
      AND FechaHoraSalida >= TIMESTAMP '2025-04-01 00:00:00'
      AND FechaHoraSalida <  TIMESTAMP '2025-04-08 00:00:00'
) c
CROSS JOIN (SELECT COUNT(*) AS total FROM Viaje) t;

PROMPT --- ANTES de crear I4: consulta cubierta ===
EXPLAIN PLAN FOR
SELECT FechaHoraSalida
FROM Viaje
WHERE IdRuta = 101
  AND FechaHoraSalida >= TIMESTAMP '2025-04-01 00:00:00'
  AND FechaHoraSalida <  TIMESTAMP '2025-04-08 00:00:00'
ORDER BY FechaHoraSalida;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

PROMPT --- ANTES de crear I4: ORDER BY no cubierto (IdViaje) ===
EXPLAIN PLAN FOR
SELECT FechaHoraSalida
FROM Viaje
WHERE IdRuta = 101
  AND FechaHoraSalida >= TIMESTAMP '2025-04-01 00:00:00'
  AND FechaHoraSalida <  TIMESTAMP '2025-04-08 00:00:00'
ORDER BY IdViaje;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

CREATE INDEX idx_p3_viaje_covering ON Viaje(IdRuta, FechaHoraSalida) TABLESPACE ts_bus_indices;
BEGIN DBMS_STATS.GATHER_TABLE_STATS(USER, 'VIAJE', cascade => TRUE); END;
/

PROMPT Definicion en el diccionario:
SELECT index_name, index_type, status, num_rows, leaf_blocks
FROM user_indexes WHERE index_name = 'IDX_P3_VIAJE_COVERING';
SELECT index_name, column_position, column_name
FROM user_ind_columns WHERE index_name = 'IDX_P3_VIAJE_COVERING'
ORDER BY column_position;

PROMPT --- DESPUES de crear I4: consulta cubierta ===
EXPLAIN PLAN FOR
SELECT FechaHoraSalida
FROM Viaje
WHERE IdRuta = 101
  AND FechaHoraSalida >= TIMESTAMP '2025-04-01 00:00:00'
  AND FechaHoraSalida <  TIMESTAMP '2025-04-08 00:00:00'
ORDER BY FechaHoraSalida;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

PROMPT Comprobacion: TABLE ACCESS en el plan cubierto (debe salir 0 filas):
SELECT operation, options, object_name
FROM plan_table
WHERE plan_id = (SELECT MAX(plan_id) FROM plan_table)
  AND operation = 'TABLE ACCESS';

PROMPT --- DESPUES de crear I4: ORDER BY no cubierto (IdViaje) ===
EXPLAIN PLAN FOR
SELECT FechaHoraSalida
FROM Viaje
WHERE IdRuta = 101
  AND FechaHoraSalida >= TIMESTAMP '2025-04-01 00:00:00'
  AND FechaHoraSalida <  TIMESTAMP '2025-04-08 00:00:00'
ORDER BY IdViaje;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

PROMPT Comprobacion: TABLE ACCESS en el plan no cubierto (debe salir >= 1 fila):
SELECT operation, options, object_name
FROM plan_table
WHERE plan_id = (SELECT MAX(plan_id) FROM plan_table)
  AND operation = 'TABLE ACCESS';

-- Decision I4: se mantiene. La consulta cubierta se resuelve solo con el
-- indice y el ORDER BY no necesita ordenacion extra; cuando se ordena por
-- IdViaje (fuera del indice) Oracle vuelve a acceder a la tabla y ordena.
-- Nota NULL: IdRuta y FechaHoraSalida son NOT NULL, por lo que el indice
-- contiene todas las filas y no hay valores nulos que descartar.

-- ===========================================================================================
-- Resumen final de indices P3
-- ===========================================================================================
PROMPT ============================================================
PROMPT Indices P3: definiciones y columnas
PROMPT ============================================================
SELECT i.index_name, i.table_name, i.tablespace_name, i.index_type,
       i.num_rows, i.leaf_blocks,
       LISTAGG(c.column_name, ', ') WITHIN GROUP (ORDER BY c.column_position) AS columnas
FROM user_indexes i
JOIN user_ind_columns c ON c.index_name = i.index_name
WHERE i.index_name LIKE 'IDX_P3%'
GROUP BY i.index_name, i.table_name, i.tablespace_name, i.index_type, i.num_rows, i.leaf_blocks
ORDER BY i.index_name;

COMMIT;
