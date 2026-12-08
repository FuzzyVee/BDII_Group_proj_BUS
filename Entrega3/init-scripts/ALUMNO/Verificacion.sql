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
