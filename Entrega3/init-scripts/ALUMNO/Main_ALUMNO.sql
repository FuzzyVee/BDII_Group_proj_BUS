-- ===========================================================================================
-- ENTREGA 3 - MAIN_ALUMNO.sql  (lanzador del usuario ALUMNO / propietario)
-- Proyecto BDII [[BUSSESS]] - BDII5_BDII_5::BUS
-- ===========================================================================================
-- Ejecutar CONECTADO COMO ALUMNO, situado en esta carpeta
-- (init-scripts/ALUMNO/) o lanzando @@ALUMNO/Main_ALUMNO.sql desde init-scripts/.
--
-- REQUISITO PREVIO (una sola vez, como SYS): ../SYS/Main_SYS.sql
--   (crea los tablespaces ts_bus_* y da privilegios/cuotas a ALUMNO).
--
-- Orden de ejecucion (todo el trabajo propio de la entrega es de ALUMNO):
--   1) @@BUS.sql                    -- esquema ET2: tablas, indices base,
--                                      -- vistas, triggers de disjuncion
--   2) @@Alters.sql                 -- renombra restricciones SYS_C% que queden
--   3) @@Inserts.sql                -- carga de datos (10.000 filas en Viaje),
--                                      -- pruebas negativas, MOVE/REBUILD,
--                                      -- particionado y estadisticas
--   4) @@Indices.sql                -- P3: las 4 fichas de indices B+
--   5) @@Clusters.sql               -- P3: clusters de analisis (2 fichas)
--   6) @@VistasMaterializadas.sql   -- P3: MVs (2 fichas), pruebas y refrescos
--   7) @@Triggers.sql               -- P4: triggers de auditoria, vista e INSERT
--   8) @@P4_Procesos.sql            -- P4: 6 procesos y 6 cursores + pruebas
--   9) @@Verificacion.sql           -- diccionario: estado de todo lo anterior
--
-- NO se lanzan desde aqui (son manuales/opcionales):
--   @@erase.sql   -- limpieza total del esquema; BUS.sql ya es reejecutable
--   @@Pruebas.sql -- pruebas que deben fallar / de refresco; ver su cabecera
-- ===========================================================================================

SET ECHO ON;
SET FEEDBACK ON;
SET SQLBLANKLINES ON;
SET SERVEROUTPUT ON;
SET LINESIZE 200;
SET PAGESIZE 100;

PROMPT ============================================================
PROMPT MAIN_ALUMNO - verificacion de sesion (debe ser ALUMNO)
PROMPT ============================================================
SELECT SYS_CONTEXT('USERENV', 'SESSION_USER') AS usuario,
       SYS_CONTEXT('USERENV', 'CON_NAME')     AS contenedor
FROM dual;

PROMPT ============================================================
PROMPT 1/9 - Esquema base (BUS.sql)
PROMPT ============================================================
@@BUS.sql

PROMPT ============================================================
PROMPT 2/9 - Normalizacion de restricciones (Alters.sql)
PROMPT ============================================================
@@Alters.sql

PROMPT ============================================================
PROMPT 3/9 - Carga de datos y pruebas ET2 (Inserts.sql)
PROMPT ============================================================
@@Inserts.sql

PROMPT ============================================================
PROMPT 4/9 - Optimizacion P3: indices (Indices.sql)
PROMPT ============================================================
@@Indices.sql

PROMPT ============================================================
PROMPT 5/9 - Optimizacion P3: clusters (Clusters.sql)
PROMPT ============================================================
@@Clusters.sql

PROMPT ============================================================
PROMPT 6/9 - Optimizacion P3: vistas materializadas (VistasMaterializadas.sql)
PROMPT ============================================================
@@VistasMaterializadas.sql

PROMPT ============================================================
PROMPT 7/9 - Triggers ET3/P4 (Triggers.sql)
PROMPT ============================================================
@@Triggers.sql

PROMPT ============================================================
PROMPT 8/9 - Procesos y cursores P4 (P4_Procesos.sql)
PROMPT ============================================================
@@P4_Procesos.sql

PROMPT ============================================================
PROMPT 9/9 - Verificacion final del diccionario (Verificacion.sql)
PROMPT ============================================================
@@Verificacion.sql

PROMPT ============================================================
PROMPT MAIN_ALUMNO completado.
PROMPT Las pruebas con error esperado NO se han ejecutado: lanzar
PROMPT a mano @@Pruebas.sql solo si se quieren repetir (deja los datos
PROMPT restaurados y las MVs refrescadas al terminar).
PROMPT ============================================================
