-- ===========================================================================================
-- ENTREGA 3 - CONFIGURACION DEL SISTEMA (ALTER SYSTEM)
-- Proyecto BDII [[BUSSESS]] - BDII5_BDII_5::BUS
-- ===========================================================================================
-- Ejecutar como SYS (o como usuario con privilegio ALTER SYSTEM), dentro de
-- la PDB de trabajo. Forma parte de Main_SYS.sql.
--
-- Extraido de Alters.sql de la ET2: alli se lanzaba como ALUMNO, pero ALUMNO
-- no puede ejecutar ALTER SYSTEM. En ET3 cada accion va con su usuario:
--   SYS    -> este script (parametros del sistema)
--   ALUMNO -> Alters.sql (renombrado de restricciones de SU esquema)
-- ===========================================================================================

SET ECHO ON;
SET FEEDBACK ON;
SET SERVEROUTPUT ON;

ALTER SESSION SET CONTAINER = CDB$ROOT;

ALTER SYSTEM SET db_recovery_file_dest_size = 10G;
-- ALTER SYSTEM SET db_recovery_file_dest = '/u01/app/oracle/fast_recovery_area';
    
ALTER SESSION SET CONTAINER = BDII;

PROMPT ============================================================
PROMPT Parametros de destino de recuperacion configurados
PROMPT ============================================================
SELECT name, value
FROM v$parameter
WHERE name IN ('db_recovery_file_dest', 'db_recovery_file_dest_size')
ORDER BY name;

COMMIT;
