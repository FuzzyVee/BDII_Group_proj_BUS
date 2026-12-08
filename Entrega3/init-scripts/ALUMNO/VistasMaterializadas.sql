-- ===========================================================================================
-- ENTREGA 3 - VistasMaterializadas.sql (P3: fichas F-VM-01 y F-VM-02)
-- Proyecto BDII [[BUSSESS]] - BDII5_BDII_5::BUS
-- ===========================================================================================
-- Ejecutar como ALUMNO, despues de Inserts.sql, dentro de Main_ALUMNO.sql.
-- Reejecutable: DROP MATERIALIZED VIEW (via excepcion) + CREATE.
--
-- Las dos MVs cumplen BUILD IMMEDIATE, REFRESH COMPLETE ON DEMAND y
-- DISABLE QUERY REWRITE; las consultas acceden directamente a la MV.
--
--   F-VM-01: MV_VIAJES_POR_MES   - agregacion sobre UNA tabla
--            (Viaje_Particionado) + vista ordinaria equivalente
--            V_VIAJES_POR_MES para comparar su actualizacion.
--   F-VM-02: MV_RESUMEN_VIAJES_BUS_P3 - agregacion con JOIN de varias tablas
--            y GROUP BY + vista ordinaria equivalente V_RESUMEN_VIAJES_BUS.
--
-- Cada ficha repite el protocolo del enunciado:
--   1 estado inicial igual   2 cambio + COMMIT (MV desactualizada)
--   3 REFRESH COMPLETE       4 restaurar + COMMIT (MV vuelve a quedar atras)
--   5 REFRESH COMPLETE y sin diferencias en ninguno de los dos sentidos
-- F-VM-01 consulta tambien la vista ordinaria en cada paso.
-- F-VM-02 prueba un cambio en cada tabla del JOIN que afecta al resultado.
-- Frecuencias supuestas: MVs consultadas muchas veces al dia; tablas base
-- modificadas a diario; refresco nocturno (retraso aceptable < 24 h).
-- ===========================================================================================

SET ECHO ON;
SET FEEDBACK ON;
SET SERVEROUTPUT ON;
SET SQLBLANKLINES ON;
SET LINESIZE 300;
SET PAGESIZE 200;

-- ===========================================================================================
-- F-VM-01 · MV_VIAJES_POR_MES  (agregacion sobre una tabla)
-- ===========================================================================================

PROMPT ============================================================
PROMPT F-VM-01 · MV_VIAJES_POR_MES (Viaje_Particionado)
PROMPT ============================================================
BEGIN EXECUTE IMMEDIATE 'DROP MATERIALIZED VIEW mv_viajes_por_mes'; EXCEPTION WHEN OTHERS THEN NULL; END;
/

CREATE MATERIALIZED VIEW mv_viajes_por_mes
    TABLESPACE ts_bus_datos
    BUILD IMMEDIATE
    REFRESH COMPLETE ON DEMAND
    DISABLE QUERY REWRITE
AS
SELECT TO_CHAR(FechaSalida, 'YYYY-MM') AS mes,
       COUNT(*)                        AS num_viajes,
       SUM(Precio)                     AS ingresos,
       COUNT(DISTINCT Matricula)       AS buses_distintos
FROM Viaje_Particionado
GROUP BY TO_CHAR(FechaSalida, 'YYYY-MM');

-- Vista ordinaria equivalente: se actualiza sola, sin refresco.
CREATE OR REPLACE VIEW v_viajes_por_mes AS
SELECT TO_CHAR(FechaSalida, 'YYYY-MM') AS mes,
       COUNT(*)                        AS num_viajes,
       SUM(Precio)                     AS ingresos,
       COUNT(DISTINCT Matricula)       AS buses_distintos
FROM Viaje_Particionado
GROUP BY TO_CHAR(FechaSalida, 'YYYY-MM');

PROMPT Definicion y estado en el diccionario:
SELECT mview_name, refresh_mode, refresh_method, build_mode, rewrite_enabled,
       staleness, TO_CHAR(last_refresh_date, 'DD-MON-YY HH24:MI:SS') AS ultimo_refresco
FROM user_mviews WHERE mview_name = 'MV_VIAJES_POR_MES';

PROMPT --- Plan de la consulta sobre las tablas originales (vista ordinaria) ===
EXPLAIN PLAN FOR SELECT * FROM v_viajes_por_mes;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

PROMPT --- Plan de la consulta equivalente sobre la MV ===
EXPLAIN PLAN FOR SELECT * FROM mv_viajes_por_mes;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

PROMPT --- Paso 1: estado inicial, vista ordinaria y MV coinciden ===
SELECT 'MV - vista' AS sentido, COUNT(*) AS filas FROM (
    SELECT * FROM mv_viajes_por_mes MINUS SELECT * FROM v_viajes_por_mes)
UNION ALL
SELECT 'vista - MV', COUNT(*) FROM (
    SELECT * FROM v_viajes_por_mes MINUS SELECT * FROM mv_viajes_por_mes);

PROMPT --- Paso 2: se INSERTA un viaje y se confirma (COMMIT) ===
INSERT INTO Viaje_Particionado (IdViaje, Matricula, FechaSalida, Precio)
VALUES (999001, '1234-ABC', DATE '2026-03-15', 99.99);
COMMIT;

PROMPT La vista ordinaria YA lo refleja; la MV conserva lo anterior:
SELECT 'vista' AS origen, num_viajes FROM v_viajes_por_mes WHERE mes = '2026-03'
UNION ALL
SELECT 'MV  ', num_viajes FROM mv_viajes_por_mes WHERE mes = '2026-03';
SELECT mview_name, staleness FROM user_mviews WHERE mview_name = 'MV_VIAJES_POR_MES';

PROMPT --- Paso 3: REFRESH COMPLETE -> la MV incorpora el cambio ===
BEGIN DBMS_MVIEW.REFRESH('MV_VIAJES_POR_MES', 'C'); END;
/
SELECT 'MV - vista' AS sentido, COUNT(*) AS filas FROM (
    SELECT * FROM mv_viajes_por_mes MINUS SELECT * FROM v_viajes_por_mes)
UNION ALL
SELECT 'vista - MV', COUNT(*) FROM (
    SELECT * FROM v_viajes_por_mes MINUS SELECT * FROM mv_viajes_por_mes);

PROMPT --- Paso 4: se restaura el dato (DELETE) y se confirma ===
DELETE FROM Viaje_Particionado WHERE IdViaje = 999001;
COMMIT;
PROMPT La vista ya no lo cuenta; la MV sigue con el valor anterior:
SELECT 'vista' AS origen, num_viajes FROM v_viajes_por_mes WHERE mes = '2026-03'
UNION ALL
SELECT 'MV  ', num_viajes FROM mv_viajes_por_mes WHERE mes = '2026-03';

PROMPT --- Paso 5: nuevo REFRESH COMPLETE y comparacion final sin diferencias ===
BEGIN DBMS_MVIEW.REFRESH('MV_VIAJES_POR_MES', 'C'); END;
/
SELECT 'MV - vista' AS sentido, COUNT(*) AS filas FROM (
    SELECT * FROM mv_viajes_por_mes MINUS SELECT * FROM v_viajes_por_mes)
UNION ALL
SELECT 'vista - MV', COUNT(*) FROM (
    SELECT * FROM v_viajes_por_mes MINUS SELECT * FROM mv_viajes_por_mes);
SELECT mes, num_viajes, ingresos, buses_distintos FROM mv_viajes_por_mes ORDER BY mes;

-- ===========================================================================================
-- F-VM-02 · MV_RESUMEN_VIAJES_BUS_P3  (JOIN de varias tablas + GROUP BY)
-- ===========================================================================================

PROMPT ============================================================
PROMPT F-VM-02 · MV_RESUMEN_VIAJES_BUS_P3 (JOIN + GROUP BY)
PROMPT ============================================================
BEGIN EXECUTE IMMEDIATE 'DROP MATERIALIZED VIEW mv_resumen_viajes_bus_p3'; EXCEPTION WHEN OTHERS THEN NULL; END;
/

CREATE MATERIALIZED VIEW mv_resumen_viajes_bus_p3
    TABLESPACE ts_bus_datos
    BUILD IMMEDIATE
    REFRESH COMPLETE ON DEMAND
    DISABLE QUERY REWRITE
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

PROMPT Definicion y estado en el diccionario:
SELECT mview_name, refresh_mode, refresh_method, build_mode, rewrite_enabled,
       staleness, TO_CHAR(last_refresh_date, 'DD-MON-YY HH24:MI:SS') AS ultimo_refresco
FROM user_mviews WHERE mview_name = 'MV_RESUMEN_VIAJES_BUS_P3';

PROMPT --- Plan de la consulta sobre las tablas originales (v_resumen_viajes_bus) ===
EXPLAIN PLAN FOR SELECT * FROM v_resumen_viajes_bus;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

PROMPT --- Plan de la consulta equivalente sobre la MV ===
EXPLAIN PLAN FOR SELECT * FROM mv_resumen_viajes_bus_p3;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY(FORMAT => 'BASIC'));

PROMPT --- Paso 1: estado inicial, vista ordinaria y MV coinciden ===
SELECT 'MV - vista' AS sentido, COUNT(*) AS filas FROM (
    SELECT * FROM mv_resumen_viajes_bus_p3 MINUS SELECT * FROM v_resumen_viajes_bus)
UNION ALL
SELECT 'vista - MV', COUNT(*) FROM (
    SELECT * FROM v_resumen_viajes_bus MINUS SELECT * FROM mv_resumen_viajes_bus_p3);

-- -------------------------------------------------------------------------------------------
-- Prueba A: cambio en BUS (se inserta un bus y un viaje que lo usa)
-- -------------------------------------------------------------------------------------------
PROMPT --- A2: cambio en BUS + COMMIT ===
INSERT INTO Bus (Matricula, NumEmpleado_Conductor, Modelo, Estado, plaza)
VALUES ('9999-XYZ', 1, 'Bus de prueba', 'OPERATIVO', 10);
INSERT INTO Viaje (Matricula, IdRuta, FechaHoraSalida)
VALUES ('9999-XYZ', 101, TIMESTAMP '2026-06-01 08:00:00');
COMMIT;
PROMPT La vista ya muestra el grupo nuevo; la MV no (desactualizada):
SELECT 'vista' AS origen, COUNT(*) AS grupos FROM v_resumen_viajes_bus WHERE Matricula = '9999-XYZ'
UNION ALL
SELECT 'MV  ', COUNT(*) FROM mv_resumen_viajes_bus_p3 WHERE Matricula = '9999-XYZ';
PROMPT --- A3: REFRESH COMPLETE ===
BEGIN DBMS_MVIEW.REFRESH('MV_RESUMEN_VIAJES_BUS_P3', 'C'); END;
/
SELECT 'MV - vista' AS sentido, COUNT(*) AS filas FROM (
    SELECT * FROM mv_resumen_viajes_bus_p3 MINUS SELECT * FROM v_resumen_viajes_bus)
UNION ALL
SELECT 'vista - MV', COUNT(*) FROM (
    SELECT * FROM v_resumen_viajes_bus MINUS SELECT * FROM mv_resumen_viajes_bus_p3);
PROMPT --- A4: restauracion y COMMIT ===
DELETE FROM Viaje WHERE Matricula = '9999-XYZ';
DELETE FROM Bus   WHERE Matricula = '9999-XYZ';
COMMIT;
PROMPT --- A5: nuevo REFRESH y comparacion final ===
BEGIN DBMS_MVIEW.REFRESH('MV_RESUMEN_VIAJES_BUS_P3', 'C'); END;
/
SELECT 'MV - vista' AS sentido, COUNT(*) AS filas FROM (
    SELECT * FROM mv_resumen_viajes_bus_p3 MINUS SELECT * FROM v_resumen_viajes_bus)
UNION ALL
SELECT 'vista - MV', COUNT(*) FROM (
    SELECT * FROM v_resumen_viajes_bus MINUS SELECT * FROM mv_resumen_viajes_bus_p3);

-- -------------------------------------------------------------------------------------------
-- Prueba B: cambio en RUTA (se inserta una ruta y un viaje que la usa)
-- -------------------------------------------------------------------------------------------
PROMPT --- B2: cambio en RUTA + COMMIT ===
INSERT INTO Ruta (IdRuta, Origen_Destino, TiempoEstimado) VALUES (999, 'Ruta de prueba', 10);
INSERT INTO Viaje (Matricula, IdRuta, FechaHoraSalida)
VALUES ('1234-ABC', 999, TIMESTAMP '2026-06-02 09:00:00');
COMMIT;
PROMPT La vista ya muestra el grupo nuevo; la MV no:
SELECT 'vista' AS origen, COUNT(*) AS grupos FROM v_resumen_viajes_bus WHERE IdRuta = 999
UNION ALL
SELECT 'MV  ', COUNT(*) FROM mv_resumen_viajes_bus_p3 WHERE IdRuta = 999;
PROMPT --- B3: REFRESH COMPLETE ===
BEGIN DBMS_MVIEW.REFRESH('MV_RESUMEN_VIAJES_BUS_P3', 'C'); END;
/
PROMPT --- B4: restauracion y COMMIT ===
DELETE FROM Viaje WHERE IdRuta = 999;
DELETE FROM Ruta  WHERE IdRuta = 999;
COMMIT;
PROMPT --- B5: nuevo REFRESH y comparacion final ===
BEGIN DBMS_MVIEW.REFRESH('MV_RESUMEN_VIAJES_BUS_P3', 'C'); END;
/
SELECT 'MV - vista' AS sentido, COUNT(*) AS filas FROM (
    SELECT * FROM mv_resumen_viajes_bus_p3 MINUS SELECT * FROM v_resumen_viajes_bus)
UNION ALL
SELECT 'vista - MV', COUNT(*) FROM (
    SELECT * FROM v_resumen_viajes_bus MINUS SELECT * FROM mv_resumen_viajes_bus_p3);

-- -------------------------------------------------------------------------------------------
-- Prueba C: cambio en VIAJE (se inserta un viaje nuevo)
-- -------------------------------------------------------------------------------------------
PROMPT --- C2: cambio en VIAJE + COMMIT ===
INSERT INTO Viaje (Matricula, IdRuta, FechaHoraSalida)
VALUES ('5678-DEF', 101, TIMESTAMP '2026-06-03 10:00:00');
COMMIT;
PROMPT La vista ya cuenta un grupo mas; la MV no:
SELECT 'vista' AS origen, COUNT(*) AS grupos FROM v_resumen_viajes_bus
UNION ALL
SELECT 'MV  ', COUNT(*) FROM mv_resumen_viajes_bus_p3;
PROMPT --- C3: REFRESH COMPLETE ===
BEGIN DBMS_MVIEW.REFRESH('MV_RESUMEN_VIAJES_BUS_P3', 'C'); END;
/
PROMPT --- C4: restauracion y COMMIT ===
DELETE FROM Viaje WHERE FechaHoraSalida = TIMESTAMP '2026-06-03 10:00:00';
COMMIT;
PROMPT --- C5: nuevo REFRESH y comparacion final ===
BEGIN DBMS_MVIEW.REFRESH('MV_RESUMEN_VIAJES_BUS_P3', 'C'); END;
/
SELECT 'MV - vista' AS sentido, COUNT(*) AS filas FROM (
    SELECT * FROM mv_resumen_viajes_bus_p3 MINUS SELECT * FROM v_resumen_viajes_bus)
UNION ALL
SELECT 'vista - MV', COUNT(*) FROM (
    SELECT * FROM v_resumen_viajes_bus MINUS SELECT * FROM mv_resumen_viajes_bus_p3);

-- -------------------------------------------------------------------------------------------
-- Prueba D: cambio en VIAJE_LLEVA_PASAJERO (nuevo pasajero en un viaje)
-- -------------------------------------------------------------------------------------------
PROMPT --- D2: cambio en VIAJE_LLEVA_PASAJERO + COMMIT ===
INSERT INTO Cliente (IdCliente, EmailContacto, TipoCliente) VALUES (70, 'prueba@mv.com', 'PASAJERO');
INSERT INTO Pasajero (IdCliente, Nombre, Apellidos) VALUES (70, 'Prueba', 'MV');
INSERT INTO Viaje_Lleva_Pasajero (IdViaje, IdCliente)
SELECT MIN(IdViaje), 70 FROM Viaje;
COMMIT;
PROMPT La vista ya cuenta 2 pasajeros en ese viaje; la MV no:
SELECT 'vista' AS origen, Total_Pasajeros FROM v_resumen_viajes_bus
WHERE IdViaje = (SELECT MIN(IdViaje) FROM Viaje)
UNION ALL
SELECT 'MV  ', Total_Pasajeros FROM mv_resumen_viajes_bus_p3
WHERE IdViaje = (SELECT MIN(IdViaje) FROM Viaje);
PROMPT --- D3: REFRESH COMPLETE ===
BEGIN DBMS_MVIEW.REFRESH('MV_RESUMEN_VIAJES_BUS_P3', 'C'); END;
/
PROMPT --- D4: restauracion y COMMIT ===
DELETE FROM Viaje_Lleva_Pasajero WHERE IdCliente = 70;
DELETE FROM Pasajero WHERE IdCliente = 70;
DELETE FROM Cliente  WHERE IdCliente = 70;
COMMIT;
PROMPT --- D5: nuevo REFRESH y comparacion final ===
BEGIN DBMS_MVIEW.REFRESH('MV_RESUMEN_VIAJES_BUS_P3', 'C'); END;
/
SELECT 'MV - vista' AS sentido, COUNT(*) AS filas FROM (
    SELECT * FROM mv_resumen_viajes_bus_p3 MINUS SELECT * FROM v_resumen_viajes_bus)
UNION ALL
SELECT 'vista - MV', COUNT(*) FROM (
    SELECT * FROM v_resumen_viajes_bus MINUS SELECT * FROM mv_resumen_viajes_bus_p3);

PROMPT ============================================================
PROMPT Estado final: ambas MVs refrescadas
PROMPT ============================================================
SELECT mview_name, staleness, TO_CHAR(last_refresh_date, 'DD-MON-YY HH24:MI:SS') AS ultimo_refresco
FROM user_mviews
WHERE mview_name IN ('MV_RESUMEN_VIAJES_BUS_P3', 'MV_VIAJES_POR_MES')
ORDER BY mview_name;

COMMIT;
