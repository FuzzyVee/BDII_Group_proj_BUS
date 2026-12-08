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
