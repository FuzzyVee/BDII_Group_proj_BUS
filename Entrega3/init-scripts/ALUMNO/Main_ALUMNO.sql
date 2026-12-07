-- ===========================================================================================
-- ENTREGA 3 - MAIN_ALUMNO.sql  (lanzador del usuario ALUMNO / propietario)
-- Proyecto BDII [[BUSSESS]] - BDII5_BDII_5::BUS
-- ===========================================================================================
-- Ejecutar CONECTADO COMO ALUMNO, situado en esta carpeta
-- (init-scripts/ALUMNO/) o lanzando @@ALUMNO/Main_ALUMNO.sql desde init-scripts/.
--
-- REQUISITO PREVIO (una sola vez, como SYS): ../SYS/Main_SYS.sql
--   (crea los tablespaces ts_bus_* y da privilegios/cuotas a ALUMNO).
-- Sin ese paso, BUS.sql falla al crear objetos en ts_bus_*.
--
-- Orden de ejecucion (todo el trabajo propio de la entrega es de ALUMNO):
--   1) @@BUS.sql                    -- esquema ET2: tablas, indices base,
--                                      -- vistas v_*, triggers de disjuncion
--   2) @@Alters.sql                 -- renombra restricciones SYS_C% que queden
--   3) @@Inserts.sql                -- carga de datos, pruebas negativas,
--                                      -- MOVE/REBUILD y particionado (ET2)
--   4) @@Indices.sql                -- ET3/P3: indices candidatos + planes
--   5) @@Clusters.sql               -- ET3/P3: clusters de analisis
--   6) @@VistasMaterializadas.sql   -- ET3/P3: MVs + REFRESH final
--   7) @@Triggers.sql               -- ET3/P4: auditoria + INSTEAD OF
--   8) @@Verificacion.sql           -- diccionario: estado de todo lo anterior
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
PROMPT 1/8 - Esquema base (BUS.sql)
PROMPT ============================================================
@@BUS.sql

PROMPT ============================================================
PROMPT 2/8 - Normalizacion de restricciones (Alters.sql)
PROMPT ============================================================
@@Alters.sql

PROMPT ============================================================
PROMPT 3/8 - Carga de datos y pruebas ET2 (Inserts.sql)
PROMPT ============================================================
@@Inserts.sql

PROMPT ============================================================
PROMPT 4/8 - Optimizacion P3: indices candidatos (Indices.sql)
PROMPT ============================================================
@@Indices.sql

PROMPT ============================================================
PROMPT 5/8 - Optimizacion P3: clusters (Clusters.sql)
PROMPT ============================================================
@@Clusters.sql

PROMPT ============================================================
PROMPT 6/8 - Optimizacion P3: vistas materializadas (VistasMaterializadas.sql)
PROMPT ============================================================
@@VistasMaterializadas.sql

PROMPT ============================================================
PROMPT 7/8 - Triggers ET3/P4 (Triggers.sql)
PROMPT ============================================================
@@Triggers.sql

PROMPT ============================================================
PROMPT 8/8 - Verificacion final del diccionario (Verificacion.sql)
PROMPT ============================================================
@@Verificacion.sql

PROMPT ============================================================
PROMPT MAIN_ALUMNO completado.
PROMPT Las pruebas con error esperado NO se han ejecutado: lanzar
PROMPT a mano @@Pruebas.sql solo si se quieren repetir (deja los datos
PROMPT restaurados y las MVs refrescadas al terminar).
PROMPT ============================================================
