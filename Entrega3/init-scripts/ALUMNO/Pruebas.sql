-- ===========================================================================================
-- ENTREGA 3 - Pruebas.sql (SEPARADO: no lo lanza Main_ALUMNO.sql)
-- Proyecto BDII [[BUSSESS]] - BDII5_BDII_5::BUS
-- ===========================================================================================
-- Ejecutar como ALUMNO solo cuando se quiera demostrar el comportamiento:
-- el enunciado P3 exige estas pruebas en script aparte porque tocan datos.
-- Al terminar, TODO queda restaurado: las filas de prueba se borran (o se
-- hace ROLLBACK) y las MVs se refrescan, segun pide BullCrap.md.
--
--   Prueba 1: una MV NO se entera de un INSERT hasta el REFRESH (stale).
--   Prueba 2: el trigger de auditoria registra un cambio de salario
--             (ROLLBACK final: ni el salario ni la auditoria quedan).
--   Prueba 3: INSERT/UPDATE/DELETE a traves de v_pasajero_completa
--             (INSTEAD OF) terminan en Cliente+Pasajero (ROLLBACK final).
-- ===========================================================================================

SET ECHO ON;
SET FEEDBACK ON;
SET SERVEROUTPUT ON;
SET LINESIZE 300;
SET PAGESIZE 200;

PROMPT ============================================================
PROMPT Prueba 1 - MV desactualizada tras INSERT y refresco posterior
PROMPT ============================================================
PROMPT Antes del INSERT de prueba:
SELECT mes, num_viajes FROM mv_viajes_por_mes WHERE mes = '2026-01';

INSERT INTO Viaje_Particionado (IdViaje, Matricula, FechaSalida, Precio)
VALUES (999001, '1234-ABC', TO_DATE('2026-01-15', 'YYYY-MM-DD'), 99.99);
COMMIT;

PROMPT Despues del INSERT y SIN refrescar: la MV sigue igual (stale):
SELECT mes, num_viajes FROM mv_viajes_por_mes WHERE mes = '2026-01';
SELECT mview_name, staleness FROM user_mviews WHERE mview_name = 'MV_VIAJES_POR_MES';

BEGIN DBMS_MVIEW.REFRESH('MV_VIAJES_POR_MES', 'C'); END;
/

PROMPT Tras REFRESH: la MV ya cuenta el viaje de prueba:
SELECT mes, num_viajes FROM mv_viajes_por_mes WHERE mes = '2026-01';

PROMPT Restauracion: se borra la fila y se refresca otra vez
DELETE FROM Viaje_Particionado WHERE IdViaje = 999001;
COMMIT;

BEGIN DBMS_MVIEW.REFRESH('MV_VIAJES_POR_MES', 'C'); END;
/

PROMPT ============================================================
PROMPT Prueba 2 - Trigger de auditoria de salario (luego ROLLBACK)
PROMPT ============================================================
UPDATE Empleado SET Salario = Salario + 100 WHERE NumEmpleado = 1;

SELECT NumEmpleado, SalarioAnterior, SalarioNuevo, FechaCambio
FROM Auditoria_Empleado_Salario
WHERE NumEmpleado = 1
ORDER BY IdAuditoria DESC;

ROLLBACK;

PROMPT Tras ROLLBACK: el salario vuelve y la auditoria no queda registrada
SELECT NumEmpleado, Salario FROM Empleado WHERE NumEmpleado = 1;

PROMPT ============================================================
PROMPT Prueba 3 - INSTEAD OF sobre v_pasajero_completa (luego ROLLBACK)
PROMPT ============================================================
INSERT INTO v_pasajero_completa
    (IdCliente, EmailContacto, TipoCliente, Nombre, Apellidos, FechaNacimiento)
VALUES
    (999999, 'prueba@test.com', 'PASAJERO', 'Prueba', 'Insertada',
     TO_DATE('2000-01-01', 'YYYY-MM-DD'));

SELECT IdCliente, Nombre, Apellidos FROM Pasajero WHERE IdCliente = 999999;

UPDATE v_pasajero_completa
   SET EmailContacto = 'prueba2@test.com'
 WHERE IdCliente = 999999;

SELECT IdCliente, EmailContacto, TipoCliente
FROM Cliente WHERE IdCliente = 999999;

DELETE FROM v_pasajero_completa WHERE IdCliente = 999999;

SELECT COUNT(*) AS pasajeros_999999 FROM Pasajero WHERE IdCliente = 999999;

ROLLBACK;

PROMPT ============================================================
PROMPT Prueba 4 - Trigger de validacion: viaje con bus no operativo
PROMPT ============================================================
UPDATE Bus SET Estado = 'EN REPARACION' WHERE Matricula = '5678-DEF';

BEGIN
    INSERT INTO Viaje (Matricula, IdRuta, FechaHoraSalida)
    VALUES ('5678-DEF', 101, TIMESTAMP '2026-06-04 11:00:00');
    DBMS_OUTPUT.PUT_LINE('ERROR: se permitio un viaje con bus no operativo');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('OK validacion viaje: ' || SQLERRM);
END;
/

ROLLBACK;

PROMPT Tras ROLLBACK el bus recupera su estado:
SELECT Matricula, Estado FROM Bus ORDER BY Matricula;

PROMPT ============================================================
PROMPT FIN Pruebas.sql - datos restaurados y MVs refrescadas
PROMPT ============================================================
BEGIN
    DBMS_MVIEW.REFRESH('MV_RESUMEN_VIAJES_BUS_P3', 'C');
    DBMS_MVIEW.REFRESH('MV_VIAJES_POR_MES', 'C');
END;
/

COMMIT;
