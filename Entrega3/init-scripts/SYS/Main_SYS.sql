-- ===========================================================================================
-- ENTREGA 3 - MAIN_SYS.sql  (lanzador del usuario SYS / administrador)
-- Proyecto BDII [[BUSSESS]] - BDII5_BDII_5::BUS
-- ===========================================================================================
-- Ejecutar CONECTADO COMO SYS (SYSDBA, en la PDB BDII), situado en esta
-- carpeta (init-scripts/SYS/) o lanzando @@SYS/Main_SYS.sql desde init-scripts/.
--
-- Orden de ejecucion (todo es administracion de la instancia/esquema ALUMNO,
-- por eso lo hace SYS y no el propio ALUMNO):
--   1) @@TableSpaces.sql          -- ts_bus_datos / _indices / _hist / _BLOB
--   2) @@Privilegues.sql          -- usuario ALUMNO, privilegios y cuotas
--   3) @@ConfiguracionSistema.sql -- ALTER SYSTEM (destino de recuperacion)
--
-- Cuando termine este script hay que reconectar como ALUMNO y lanzar
-- ../ALUMNO/Main_ALUMNO.sql (sin contrasenas embebidas en ningun script).
-- ===========================================================================================

SET ECHO ON;
SET FEEDBACK ON;
SET SQLBLANKLINES ON;
SET SERVEROUTPUT ON;
SET LINESIZE 200;
SET PAGESIZE 100;

PROMPT ============================================================
PROMPT MAIN_SYS - verificacion de sesion (debe ser SYS en la PDB BDII)
PROMPT ============================================================
SELECT SYS_CONTEXT('USERENV', 'SESSION_USER') AS usuario,
       SYS_CONTEXT('USERENV', 'CON_NAME')     AS contenedor,
       SYS_CONTEXT('USERENV', 'DB_NAME')      AS base_datos
FROM dual;

PROMPT ============================================================
PROMPT 1/3 - Tablespaces del proyecto      (TableSpaces.sql)
PROMPT ============================================================
@@TableSpaces.sql

PROMPT ============================================================
PROMPT 2/3 - Usuario ALUMNO, privilegios y cuotas (Privilegues.sql)
PROMPT ============================================================
@@Privilegues.sql

PROMPT ============================================================
PROMPT 3/3 - Parametros del sistema        (ConfiguracionSistema.sql)
PROMPT ============================================================
@@ConfiguracionSistema.sql

PROMPT ============================================================
PROMPT MAIN_SYS completado.
PROMPT Siguiente paso: reconectar como ALUMNO y lanzar
PROMPT   @@ALUMNO/Main_ALUMNO.sql
PROMPT ============================================================
