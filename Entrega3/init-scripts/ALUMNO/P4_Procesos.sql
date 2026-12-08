-- ===========================================================================================
-- ENTREGA 3 - P4_Procesos.sql (P4: procesos almacenados, cursores y pruebas)
-- Proyecto BDII [[BUSSESS]] - BDII5_BDII_5::BUS
-- ===========================================================================================
-- Ejecutar como ALUMNO, despues de Inserts.sql y Triggers.sql, dentro de
-- Main_ALUMNO.sql.
--
-- Seis procesos (F-PL-01 .. F-PL-06), con al menos un procedimiento y una
-- funcion, y al menos seis cursores distintos (al menos cuatro EXplicitos,
-- uno de ellos FOR UPDATE + WHERE CURRENT OF):
--
--   F-PL-01 fn_p4_ingresos_mes      funcion   cursor implicito (agregado)
--   F-PL-02 pr_p4_subir_salario     procedimiento  cursor explicito FOR UPDATE
--   F-PL-03 pr_p4_reasignar_viaje   procedimiento  cursor explicito + SELECT INTO
--   F-PL-04 pr_p4_informe_flota     procedimiento  cursor explicito + implicito anidado
--   F-PL-05 pr_p4_consumir_bono     procedimiento  cursor explicito FOR UPDATE
--   F-PL-06 fn_p4_pasajeros_viaje   funcion   cursor implicito (SELECT INTO)
--
-- Cada proceso trata sus excepciones. El bloque anonimo final prueba todos
-- los procesos: casos validos, casos limite y cursores FOR UPDATE, dejando
-- los datos restaurados (ROLLBACK) al terminar.
-- ===========================================================================================

SET ECHO ON;
SET FEEDBACK ON;
SET SERVEROUTPUT ON;
SET LINESIZE 200;
SET PAGESIZE 200;

-- Limpieza idempotente de procesos previos.
BEGIN EXECUTE IMMEDIATE 'DROP FUNCTION fn_p4_ingresos_mes';  EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP FUNCTION fn_p4_pasajeros_viaje'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP PROCEDURE pr_p4_subir_salario'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP PROCEDURE pr_p4_reasignar_viaje'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP PROCEDURE pr_p4_informe_flota'; EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN EXECUTE IMMEDIATE 'DROP PROCEDURE pr_p4_consumir_bono'; EXCEPTION WHEN OTHERS THEN NULL; END;
/

-- ===========================================================================================
-- F-PL-01 · fn_p4_ingresos_mes · funcion
-- Cursor implicito: agregado SQL sobre Viaje_Particionado.
-- ===========================================================================================
CREATE OR REPLACE FUNCTION fn_p4_ingresos_mes (p_mes IN VARCHAR2) RETURN NUMBER IS
    v_total NUMBER;
BEGIN
    SELECT NVL(SUM(Precio), 0)
      INTO v_total
      FROM Viaje_Particionado
     WHERE TO_CHAR(FechaSalida, 'YYYY-MM') = p_mes;

    RETURN v_total;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN 0;
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('fn_p4_ingresos_mes: ' || SQLERRM);
        RETURN NULL;
END;
/

-- ===========================================================================================
-- F-PL-02 · pr_p4_subir_salario · procedimiento
-- Cursor EXPLICITO con FOR UPDATE y UPDATE ... WHERE CURRENT OF.
-- Mantiene la transaccion abierta hasta terminar el recorrido (la cierra
-- quien invoca: el bloque de pruebas hace ROLLBACK).
-- ===========================================================================================
CREATE OR REPLACE PROCEDURE pr_p4_subir_salario (
    p_empleado IN  NUMBER,
    p_pct      IN  NUMBER,
    p_nuevo    OUT NUMBER
) IS
    CURSOR c_empleado IS
        SELECT NumEmpleado, Salario
          FROM Empleado
         WHERE NumEmpleado = p_empleado
           FOR UPDATE;
    v_encontrado BOOLEAN := FALSE;
BEGIN
    p_nuevo := NULL;

    IF p_pct <= 0 THEN
        RAISE_APPLICATION_ERROR(-20020, 'El porcentaje debe ser positivo');
    END IF;

    FOR r IN c_empleado LOOP
        v_encontrado := TRUE;
        p_nuevo := ROUND(r.Salario * (1 + p_pct / 100), 2);
        UPDATE Empleado
           SET Salario = p_nuevo
         WHERE CURRENT OF c_empleado;
    END LOOP;

    IF NOT v_encontrado THEN
        RAISE NO_DATA_FOUND;
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('pr_p4_subir_salario: el empleado ' || p_empleado || ' no existe');
        RAISE;
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('pr_p4_subir_salario: ' || SQLERRM);
        RAISE;
END;
/

-- ===========================================================================================
-- F-PL-03 · pr_p4_reasignar_viaje · procedimiento
-- Cursores: EXPLICITO c_viajes_bus + implicito (SELECT INTO).
-- ===========================================================================================
CREATE OR REPLACE PROCEDURE pr_p4_reasignar_viaje (
    p_id_viaje  IN  NUMBER,
    p_matricula IN  VARCHAR2,
    p_msg       OUT VARCHAR2
) IS
    CURSOR c_viajes_bus IS
        SELECT IdViaje
          FROM Viaje
         WHERE Matricula = p_matricula;
    v_matricula_old Viaje.Matricula%TYPE;
    v_estado        Bus.Estado%TYPE;
    v_n             NUMBER := 0;
BEGIN
    SELECT Matricula INTO v_matricula_old FROM Viaje WHERE IdViaje = p_id_viaje;
    SELECT Estado    INTO v_estado           FROM Bus   WHERE Matricula = p_matricula;

    IF v_estado <> 'OPERATIVO' THEN
        RAISE_APPLICATION_ERROR(-20021, 'El bus ' || p_matricula || ' no esta operativo (' || v_estado || ')');
    END IF;

    UPDATE Viaje SET Matricula = p_matricula WHERE IdViaje = p_id_viaje;

    FOR r IN c_viajes_bus LOOP
        v_n := v_n + 1;
    END LOOP;

    p_msg := 'OK: viaje ' || p_id_viaje || ' pasa de ' || v_matricula_old ||
             ' a ' || p_matricula || ' (viajes del bus: ' || v_n || ')';
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        p_msg := 'ERROR: no existe el viaje ' || p_id_viaje || ' o el bus ' || p_matricula;
    WHEN OTHERS THEN
        p_msg := 'ERROR: ' || SQLERRM;
END;
/

-- ===========================================================================================
-- F-PL-04 · pr_p4_informe_flota · procedimiento
-- Cursor EXPLICITO sobre Bus y cursor implicito anidado por cada bus.
-- ===========================================================================================
CREATE OR REPLACE PROCEDURE pr_p4_informe_flota IS
    CURSOR c_buses IS
        SELECT Matricula, Estado, plaza
          FROM Bus
         ORDER BY Matricula;
    v_viajes NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('Informe de flota (bus / estado / plazas / viajes):');
    FOR b IN c_buses LOOP
        SELECT COUNT(*) INTO v_viajes FROM Viaje WHERE Matricula = b.Matricula;
        DBMS_OUTPUT.PUT_LINE('  ' || RPAD(b.Matricula, 10) || ' ' ||
                             RPAD(b.Estado, 18) || ' ' || b.plaza || ' plazas, ' ||
                             v_viajes || ' viajes');
    END LOOP;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('pr_p4_informe_flota: ' || SQLERRM);
END;
/

-- ===========================================================================================
-- F-PL-05 · pr_p4_consumir_bono · procedimiento
-- Cursor EXPLICITO FOR UPDATE + WHERE CURRENT OF.
-- ===========================================================================================
CREATE OR REPLACE PROCEDURE pr_p4_consumir_bono (
    p_id_cliente IN NUMBER,
    p_num_bono   IN NUMBER,
    p_importe    IN NUMBER,
    p_saldo      OUT NUMBER
) IS
    CURSOR c_bono IS
        SELECT Saldo
          FROM Bono
         WHERE IdCliente = p_id_cliente
           AND NumBono = p_num_bono
           FOR UPDATE;
    v_encontrado BOOLEAN := FALSE;
BEGIN
    p_saldo := NULL;

    IF p_importe <= 0 THEN
        RAISE_APPLICATION_ERROR(-20022, 'El importe debe ser positivo');
    END IF;

    FOR r IN c_bono LOOP
        v_encontrado := TRUE;
        IF r.Saldo < p_importe THEN
            RAISE_APPLICATION_ERROR(-20023, 'Saldo insuficiente: ' || r.Saldo || ' < ' || p_importe);
        END IF;
        UPDATE Bono SET Saldo = Saldo - p_importe WHERE CURRENT OF c_bono;
        p_saldo := r.Saldo - p_importe;
    END LOOP;

    IF NOT v_encontrado THEN
        RAISE NO_DATA_FOUND;
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('pr_p4_consumir_bono: no existe el bono ' || p_id_cliente || '/' || p_num_bono);
        RAISE;
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('pr_p4_consumir_bono: ' || SQLERRM);
        RAISE;
END;
/

-- ===========================================================================================
-- F-PL-06 · fn_p4_pasajeros_viaje · funcion
-- Cursor implicito (SELECT INTO).
-- ===========================================================================================
CREATE OR REPLACE FUNCTION fn_p4_pasajeros_viaje (p_id_viaje IN NUMBER) RETURN NUMBER IS
    v_n NUMBER;
BEGIN
    SELECT COUNT(*)
      INTO v_n
      FROM Viaje_Lleva_Pasajero
     WHERE IdViaje = p_id_viaje;
    RETURN v_n;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('fn_p4_pasajeros_viaje: ' || SQLERRM);
        RETURN NULL;
END;
/

-- ===========================================================================================
-- PRUEBAS DE LOS SEIS PROCESOS (bloque anonimo)
-- Cada caso se identifica con su etiqueta F-PL-0x. Los cambios se anulan con
-- ROLLBACK al final de cada grupo: la base queda como estaba.
-- ===========================================================================================
PROMPT ============================================================
PROMPT Pruebas de los procesos (F-PL-01 .. F-PL-06)
PROMPT ============================================================
DECLARE
    v_num   NUMBER;
    v_msg   VARCHAR2(400);
    v_sal   NUMBER;
    v_saldo NUMBER;
    v_id    NUMBER;
BEGIN
    -- F-PL-01: caso valido y caso sin filas.
    v_num := fn_p4_ingresos_mes('2026-03');
    DBMS_OUTPUT.PUT_LINE('F-PL-01 ingresos 2026-03 = ' || v_num);
    v_num := fn_p4_ingresos_mes('1900-01');
    DBMS_OUTPUT.PUT_LINE('F-PL-01 ingresos 1900-01 (sin filas) = ' || v_num);

    -- F-PL-02: caso valido (con comprobacion antes/despues) y caso de excepcion.
    SELECT Salario INTO v_sal FROM Empleado WHERE NumEmpleado = 1;
    DBMS_OUTPUT.PUT_LINE('F-PL-02 salario antes = ' || v_sal);
    pr_p4_subir_salario(1, 10, v_num);
    DBMS_OUTPUT.PUT_LINE('F-PL-02 salario despues = ' || v_num);
    ROLLBACK;
    BEGIN
        pr_p4_subir_salario(9999, 10, v_num);
        DBMS_OUTPUT.PUT_LINE('F-PL-02 ERROR: no se lanzo la excepcion');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('F-PL-02 caso limite OK: empleado inexistente rechazado');
    END;

    -- F-PL-03: caso valido y caso rechazado (bus inexistente).
    SELECT MIN(IdViaje) INTO v_id FROM Viaje;
    pr_p4_reasignar_viaje(v_id, '5678-DEF', v_msg);
    DBMS_OUTPUT.PUT_LINE('F-PL-03 ' || v_msg);
    pr_p4_reasignar_viaje(v_id, '0000-XXX', v_msg);
    DBMS_OUTPUT.PUT_LINE('F-PL-03 ' || v_msg);
    ROLLBACK;

    -- F-PL-04: informe (cursor explicito + implicito anidado).
    pr_p4_informe_flota;

    -- F-PL-05: caso valido, saldo insuficiente y bono inexistente.
    pr_p4_consumir_bono(50, 1, 10, v_saldo);
    DBMS_OUTPUT.PUT_LINE('F-PL-05 saldo tras consumir 10 = ' || v_saldo);
    BEGIN
        pr_p4_consumir_bono(50, 1, 10000, v_saldo);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('F-PL-05 caso limite OK: saldo insuficiente rechazado');
    END;
    BEGIN
        pr_p4_consumir_bono(12345, 99, 1, v_saldo);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('F-PL-05 caso limite OK: bono inexistente rechazado');
    END;
    ROLLBACK;

    -- F-PL-06: funcion con cursor implicito.
    SELECT MIN(IdViaje) INTO v_id FROM Viaje;
    DBMS_OUTPUT.PUT_LINE('F-PL-06 pasajeros del viaje ' || v_id || ' = ' || fn_p4_pasajeros_viaje(v_id));

    DBMS_OUTPUT.PUT_LINE('Pruebas P4 terminadas: datos restaurados con ROLLBACK');
END;
/

PROMPT Procesos y funciones almacenados (deben estar VALID):
SELECT object_name, object_type, status
FROM user_objects
WHERE object_name IN ('FN_P4_INGRESOS_MES', 'FN_P4_PASAJEROS_VIAJE',
                      'PR_P4_SUBIR_SALARIO', 'PR_P4_REASIGNAR_VIAJE',
                      'PR_P4_INFORME_FLOTA', 'PR_P4_CONSUMIR_BONO')
ORDER BY object_name;

COMMIT;
