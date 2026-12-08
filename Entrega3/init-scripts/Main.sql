-- ===========================================================================================
-- ENTREGA 3 - Main.sql (indice y orden de lanzamiento por usuario)
-- Proyecto BDII [[BUSSESS]] - BDII5_BDII_5::BUS
-- ===========================================================================================
-- Este es el script raiz de init-scripts/. NO ejecuta trabajo por si mismo:
-- cada accion necesita un usuario distinto y SQL*Plus no debe cambiar de
-- usuario a mitad de script sin credenciales embebidas (y la entrega P3
-- prohibe incluir contraseñas). Su funcion es comprobar la sesion e indicar
-- el lanzador correcto:
--
--   PASO 1 (como SYS, SYSDBA):     @@SYS/Main_SYS.sql
--       -> TableSpaces.sql, Privilegues.sql, ConfiguracionSistema.sql
--   PASO 2 (como ALUMNO):          @@ALUMNO/Main_ALUMNO.sql
--       -> BUS.sql, Alters.sql, Inserts.sql, Indices.sql, Clusters.sql,
--          VistasMaterializadas.sql, Triggers.sql, Verificacion.sql
--
-- Manuales (no los lanza ningun Main):
--   ALUMNO/erase.sql    limpieza total del esquema
--   ALUMNO/Pruebas.sql  pruebas con errores esperados y restauracion
-- ===========================================================================================

SET ECHO ON;
SET FEEDBACK ON;
SET SERVEROUTPUT ON;
SET LINESIZE 200;
ALTER SESSION SET CONTAINER = CDB$ROOT;


PROMPT ============================================================
PROMPT ENTREGA 3 - orden de ejecucion
PROMPT ============================================================
PROMPT Sesion actual:
SELECT SYS_CONTEXT('USERENV', 'SESSION_USER') AS usuario,
       SYS_CONTEXT('USERENV', 'CON_NAME')     AS contenedor
FROM dual;

PROMPT ============================================================
PROMPT Segun el usuario de la sesion, lanza UNO de estos dos:
PROMPT   - Como SYS (SYSDBA):    @@SYS/Main_SYS.sql        (solo 1 vez)
PROMPT   - Como ALUMNO:          @@ALUMNO/Main_ALUMNO.sql  (la entrega)
PROMPT Si acabas de ejecutar Main_SYS, reconecta como ALUMNO
PROMPT antes de lanzar Main_ALUMNO.
PROMPT ============================================================
