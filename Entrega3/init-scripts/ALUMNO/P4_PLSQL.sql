-- ===========================================================================================
-- ENTREGA 3 - P4_PLSQL.sql  (P4: PL/SQL, cursores y triggers sobre el esquema BUS)
-- Proyecto BDII [[BUSSESS]] - BDII5_BDII_5::BUS
-- ===========================================================================================
-- REQUISITO: esquema BUS ya cargado como ALUMNO (@@BUS.sql o P3_BDII5_BUS.sql).
-- Reejecutable: elimina antes triggers, procesos y tablas auxiliares de la P4.
--
-- Contenido (identificadores de ficha de la memoria):
--   F-PL-01 pr_vender_billete        PROCEDURE  cursor explicito c_bus_operativo
--   F-PL-02 fn_ingresos_ruta         FUNCTION   cursor implicito (SELECT INTO)
--   F-PL-03 pr_subir_pasajero        PROCEDURE  cursor explicito c_viaje
--   F-PL-04 pr_aumentar_salario      PROCEDURE  cursor explicito c_empleados FOR UPDATE
--   F-PL-05 fn_bus_mas_viajes        FUNCTION   cursor explicito c_ranking
--   F-PL-06 pr_revisar_buses         PROCEDURE  cursor explicito c_buses
--   F-TRG-01 trg_p4_viaje_bus_operativo   BEFORE INSERT/UPDATE  (validacion)
--   F-TRG-02 trg_p4_bono_caducado         BEFORE UPDATE         (validacion)
--   F-TRG-03 trg_p4_audita_billete        AFTER INSERT/DELETE   (accion automatica)
--   F-TRG-04 trg_p4_bus_borrado          BEFORE DELETE         (validacion)
-- Total cursores: 6 (5 explicitos + 1 implicito); 1 con FOR UPDATE.
-- Los procesos NO hacen COMMIT: la confirmacion corresponde a quien los invoca.
-- ===========================================================================================

SET ECHO ON
SET FEEDBACK ON
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 200
SET SQLBLANKLINES ON

-- -------------------------------------------------------------------------------------------
-- 0. LIMPIEZA (funciona tambien en la primera ejecucion)
-- -------------------------------------------------------------------------------------------
BEGIN
    FOR r IN (SELECT trigger_name FROM user_triggers WHERE trigger_name LIKE 'TRG_P4%') LOOP
        EXECUTE IMMEDIATE 'DROP TRIGGER ' || r.trigger_name;
    END LOOP;
END;
/

BEGIN
    FOR r IN (SELECT object_name, object_type FROM user_objects
              WHERE object_name IN ('PR_VENDER_BILLETE','FN_INGRESOS_RUTA','PR_SUBIR_PASAJERO',
                                    'PR_AUMENTAR_SALARIO','FN_BUS_MAS_VIAJES','PR_REVISAR_BUSES')
                AND object_type IN ('PROCEDURE','FUNCTION')) LOOP
        EXECUTE IMMEDIATE 'DROP ' || r.object_type || ' ' || r.object_name;
    END LOOP;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE Auditoria_P4_Bus PURGE';
EXCEPTION
    WHEN OTHERS THEN NULL;
END;
/

-- Comprobacion de que el esquema base existe.
DECLARE
    v NUMBER;
BEGIN
    SELECT COUNT(*) INTO v FROM user_tables WHERE table_name = 'VIAJE';
    IF v = 0 THEN
        RAISE_APPLICATION_ERROR(-20100, 'Falta el esquema BUS: ejecuta BUS.sql o P3_BDII5_BUS.sql antes.');
    END IF;
END;
/

-- Tabla auxiliar para la accion automatica de F-TRG-03.
CREATE TABLE Auditoria_P4_Bus (
    IdAuditoria  NUMBER(10) GENERATED ALWAYS AS IDENTITY
                 CONSTRAINT pk_auditoria_p4 PRIMARY KEY,
    Tabla        VARCHAR2(30) NOT NULL,
    Evento       VARCHAR2(10) NOT NULL,
    Clave        VARCHAR2(60),
    Detalle      VARCHAR2(200),
    FechaCambio  TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos;

-- -------------------------------------------------------------------------------------------
-- 1. PROCESOS ALMACENADOS
-- -------------------------------------------------------------------------------------------

-- ============================================================
-- F-PL-01 | PR_VENDER_BILLETE (PROCEDURE)
-- Vende un billete para un bus OPERATIVO.
-- Cursores: c_bus_operativo (EXPLICITO).
-- Parametros: p_cod_billete IN, p_matricula IN, p_resultado OUT.
-- Errores: -20011 bus inexistente, -20012 bus no operativo; duplicado capturado.
-- ============================================================
CREATE OR REPLACE PROCEDURE pr_vender_billete (
    p_cod_billete IN  NUMBER,
    p_matricula   IN  VARCHAR2,
    p_resultado   OUT VARCHAR2
) IS
    CURSOR c_bus_operativo (p_mat VARCHAR2) IS
        SELECT Matricula, Estado, NVL(Plaza, 0) AS Plazas
          FROM Bus
         WHERE Matricula = p_mat;
    v_bus c_bus_operativo%ROWTYPE;
BEGIN
    OPEN c_bus_operativo(p_matricula);
    FETCH c_bus_operativo INTO v_bus;
    IF c_bus_operativo%NOTFOUND THEN
        CLOSE c_bus_operativo;
        RAISE_APPLICATION_ERROR(-20011, 'El bus ' || p_matricula || ' no existe.');
    END IF;
    CLOSE c_bus_operativo;

    IF NVL(v_bus.Estado, 'DESCONOCIDO') <> 'OPERATIVO' THEN
        RAISE_APPLICATION_ERROR(-20012, 'El bus ' || p_matricula || ' no esta OPERATIVO (' || v_bus.Estado || ').');
    END IF;

    INSERT INTO Billete (CodBillete, Matricula_Bus) VALUES (p_cod_billete, p_matricula);
    p_resultado := 'OK: billete ' || p_cod_billete || ' vendido para ' || p_matricula;
EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
        p_resultado := 'ERROR: el billete ' || p_cod_billete || ' ya existe';
    WHEN OTHERS THEN
        IF c_bus_operativo%ISOPEN THEN CLOSE c_bus_operativo; END IF;
        RAISE;
END;
/

-- ============================================================
-- F-PL-02 | FN_INGRESOS_RUTA (FUNCTION)
-- Devuelve los ingresos historicos de una ruta (Viaje_Particionado + Viaje).
-- Cursores: SELECT INTO (IMPLICITO).
-- Parametros: p_id_ruta IN. Devuelve NUMBER (0 si no hay datos).
-- ============================================================
CREATE OR REPLACE FUNCTION fn_ingresos_ruta (
    p_id_ruta IN NUMBER
) RETURN NUMBER IS
    v_total NUMBER := 0;
BEGIN
    SELECT NVL(SUM(vp.Precio), 0)
      INTO v_total
      FROM Viaje_Particionado vp
      JOIN Viaje v ON v.IdViaje = vp.IdViaje
     WHERE v.IdRuta = p_id_ruta;
    RETURN v_total;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN 0;
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('fn_ingresos_ruta: error inesperado -> ' || SQLERRM);
        RETURN -1;
END;
/

-- ============================================================
-- F-PL-03 | PR_SUBIR_PASAJERO (PROCEDURE)
-- Registra un pasajero en un viaje comprobando la capacidad del bus.
-- Cursores: c_viaje (EXPLICITO) + COUNT INTO (IMPLICITO).
-- Parametros: p_id_viaje IN, p_id_cliente IN, p_mensaje OUT.
-- Errores: -20021 viaje inexistente, -20022 bus lleno; duplicado capturado.
-- ============================================================
CREATE OR REPLACE PROCEDURE pr_subir_pasajero (
    p_id_viaje   IN  NUMBER,
    p_id_cliente IN  NUMBER,
    p_mensaje    OUT VARCHAR2
) IS
    CURSOR c_viaje (p_id NUMBER) IS
        SELECT v.IdViaje, b.Matricula, NVL(b.Plaza, 0) AS Plazas
          FROM Viaje v
          JOIN Bus b ON b.Matricula = v.Matricula
         WHERE v.IdViaje = p_id;
    v_viaje    c_viaje%ROWTYPE;
    v_ocupadas NUMBER;
BEGIN
    OPEN c_viaje(p_id_viaje);
    FETCH c_viaje INTO v_viaje;
    IF c_viaje%NOTFOUND THEN
        CLOSE c_viaje;
        RAISE_APPLICATION_ERROR(-20021, 'El viaje ' || p_id_viaje || ' no existe.');
    END IF;
    CLOSE c_viaje;

    SELECT COUNT(*) INTO v_ocupadas
      FROM Viaje_Lleva_Pasajero
     WHERE IdViaje = p_id_viaje;

    IF v_ocupadas >= v_viaje.Plazas THEN
        RAISE_APPLICATION_ERROR(-20022, 'Bus lleno: ' || v_ocupadas || '/' || v_viaje.Plazas || ' plazas.');
    END IF;

    INSERT INTO Viaje_Lleva_Pasajero (IdViaje, IdCliente)
    VALUES (p_id_viaje, p_id_cliente);

    p_mensaje := 'OK: pasajero ' || p_id_cliente || ' sube al viaje ' || p_id_viaje ||
                 ' (' || (v_ocupadas + 1) || '/' || v_viaje.Plazas || ')';
EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
        p_mensaje := 'ERROR: el pasajero ya estaba en ese viaje';
    WHEN OTHERS THEN
        IF c_viaje%ISOPEN THEN CLOSE c_viaje; END IF;
        RAISE;
END;
/

-- ============================================================
-- F-PL-04 | PR_AUMENTAR_SALARIO (PROCEDURE)
-- Sube el salario de un tipo de empleado con cursor FOR UPDATE.
-- Cursores: c_empleados (EXPLICITO, FOR UPDATE OF Salario) + WHERE CURRENT OF.
-- Parametros: p_tipo IN, p_porcentaje IN, p_afectados OUT.
-- Errores: -20031 porcentaje fuera de (0, 100].
-- ============================================================
CREATE OR REPLACE PROCEDURE pr_aumentar_salario (
    p_tipo       IN  VARCHAR2,
    p_porcentaje IN  NUMBER,
    p_afectados  OUT NUMBER
) IS
    CURSOR c_empleados (p_tipo_emp VARCHAR2) IS
        SELECT NumEmpleado, Nombre, Salario
          FROM Empleado
         WHERE TipoEmpleado = p_tipo_emp
         FOR UPDATE OF Salario;
    v_emp c_empleados%ROWTYPE;
BEGIN
    p_afectados := 0;

    IF p_porcentaje IS NULL OR p_porcentaje <= 0 OR p_porcentaje > 100 THEN
        RAISE_APPLICATION_ERROR(-20031, 'Porcentaje fuera de rango (0, 100]: ' || p_porcentaje);
    END IF;

    OPEN c_empleados(p_tipo);
    LOOP
        FETCH c_empleados INTO v_emp;
        EXIT WHEN c_empleados%NOTFOUND;

        UPDATE Empleado
           SET Salario = ROUND(v_emp.Salario * (1 + p_porcentaje / 100), 2)
         WHERE CURRENT OF c_empleados;

        p_afectados := p_afectados + 1;
    END LOOP;
    CLOSE c_empleados;

    IF p_afectados = 0 THEN
        DBMS_OUTPUT.PUT_LINE('Aviso: no hay empleados del tipo ' || p_tipo);
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        IF c_empleados%ISOPEN THEN CLOSE c_empleados; END IF;
        RAISE;
END;
/

-- ============================================================
-- F-PL-05 | FN_BUS_MAS_VIAJES (FUNCTION)
-- Devuelve la matricula del bus con mas viajes.
-- Cursores: c_ranking (EXPLICITO).
-- Devuelve VARCHAR2 (NULL si no hay viajes).
-- ============================================================
CREATE OR REPLACE FUNCTION fn_bus_mas_viajes RETURN VARCHAR2 IS
    CURSOR c_ranking IS
        SELECT Matricula, COUNT(*) AS NumViajes
          FROM Viaje
         GROUP BY Matricula
         ORDER BY COUNT(*) DESC, Matricula;
    v_rank c_ranking%ROWTYPE;
BEGIN
    OPEN c_ranking;
    FETCH c_ranking INTO v_rank;
    IF c_ranking%NOTFOUND THEN
        CLOSE c_ranking;
        RETURN NULL;
    END IF;
    CLOSE c_ranking;
    RETURN v_rank.Matricula;
EXCEPTION
    WHEN OTHERS THEN
        IF c_ranking%ISOPEN THEN CLOSE c_ranking; END IF;
        RETURN NULL;
END;
/

-- ============================================================
-- F-PL-06 | PR_REVISAR_BUSES (PROCEDURE)
-- Recorre los buses y muestra su estado y numero de viajes.
-- Cursores: c_buses (EXPLICITO).
-- Sin parametros. Solo lectura.
-- ============================================================
CREATE OR REPLACE PROCEDURE pr_revisar_buses IS
    CURSOR c_buses IS
        SELECT b.Matricula, NVL(b.Estado, 'DESCONOCIDO') AS Estado, COUNT(v.IdViaje) AS NumViajes
          FROM Bus b
          LEFT JOIN Viaje v ON v.Matricula = b.Matricula
         GROUP BY b.Matricula, b.Estado
         ORDER BY b.Matricula;
    v_bus   c_buses%ROWTYPE;
    v_total NUMBER := 0;
BEGIN
    OPEN c_buses;
    LOOP
        FETCH c_buses INTO v_bus;
        EXIT WHEN c_buses%NOTFOUND;
        DBMS_OUTPUT.PUT_LINE(RPAD(v_bus.Matricula, 12) || ' estado=' || RPAD(v_bus.Estado, 12) ||
                             ' viajes=' || v_bus.NumViajes);
        v_total := v_total + v_bus.NumViajes;
    END LOOP;
    CLOSE c_buses;
    DBMS_OUTPUT.PUT_LINE('Total viajes contados: ' || v_total);
EXCEPTION
    WHEN OTHERS THEN
        IF c_buses%ISOPEN THEN CLOSE c_buses; END IF;
        RAISE;
END;
/

-- -------------------------------------------------------------------------------------------
-- 2. TRIGGERS DML
-- -------------------------------------------------------------------------------------------

-- ============================================================
-- F-TRG-01 | TRG_P4_VIAJE_BUS_OPERATIVO
-- BEFORE INSERT OR UPDATE OF Matricula ON Viaje, por fila.
-- Regla: no puede existir un viaje con un bus inexistente o no operativo.
-- Errores: -20041 no operativo, -20042 inexistente.
-- ============================================================
CREATE OR REPLACE TRIGGER trg_p4_viaje_bus_operativo
BEFORE INSERT OR UPDATE OF Matricula ON Viaje
FOR EACH ROW
DECLARE
    v_estado Bus.Estado%TYPE;
BEGIN
    SELECT Estado INTO v_estado
      FROM Bus
     WHERE Matricula = :NEW.Matricula;

    IF NVL(v_estado, 'DESCONOCIDO') <> 'OPERATIVO' THEN
        RAISE_APPLICATION_ERROR(-20041, 'El bus ' || :NEW.Matricula || ' no esta OPERATIVO.');
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20042, 'El bus ' || :NEW.Matricula || ' no existe.');
END;
/

-- ============================================================
-- F-TRG-02 | TRG_P4_BONO_CADUCADO
-- BEFORE UPDATE OF Saldo ON Bono, por fila, cuando el saldo aumenta.
-- Regla: un bono caducado no se puede recargar.
-- Error: -20043.
-- ============================================================
CREATE OR REPLACE TRIGGER trg_p4_bono_caducado
BEFORE UPDATE OF Saldo ON Bono
FOR EACH ROW
WHEN (NEW.Saldo > NVL(OLD.Saldo, 0))
BEGIN
    IF :OLD.FechaCaducidad IS NOT NULL AND :OLD.FechaCaducidad < SYSDATE THEN
        RAISE_APPLICATION_ERROR(-20043, 'No se puede recargar un bono caducado (cliente ' ||
                                        :OLD.IdCliente || ', bono ' || :OLD.NumBono || ').');
    END IF;
END;
/

-- ============================================================
-- F-TRG-03 | TRG_P4_AUDITA_BILLETE
-- AFTER INSERT OR DELETE ON Billete, por fila. Accion automatica:
-- registra el alta/baja en Auditoria_P4_Bus.
-- ============================================================
CREATE OR REPLACE TRIGGER trg_p4_audita_billete
AFTER INSERT OR DELETE ON Billete
FOR EACH ROW
BEGIN
    IF INSERTING THEN
        INSERT INTO Auditoria_P4_Bus (Tabla, Evento, Clave, Detalle)
        VALUES ('BILLETE', 'INSERT', TO_CHAR(:NEW.CodBillete), 'Bus ' || :NEW.Matricula_Bus);
    ELSE
        INSERT INTO Auditoria_P4_Bus (Tabla, Evento, Clave, Detalle)
        VALUES ('BILLETE', 'DELETE', TO_CHAR(:OLD.CodBillete), 'Bus ' || :OLD.Matricula_Bus);
    END IF;
END;
/

-- ============================================================
-- F-TRG-04 | TRG_P4_BUS_BORRADO
-- BEFORE DELETE ON Bus, por fila.
-- Regla: no se borra un bus que tenga viajes o billetes.
-- Error: -20044.
-- ============================================================
CREATE OR REPLACE TRIGGER trg_p4_bus_borrado
BEFORE DELETE ON Bus
FOR EACH ROW
DECLARE
    v_viajes   NUMBER;
    v_billetes NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_viajes   FROM Viaje   WHERE Matricula = :OLD.Matricula;
    SELECT COUNT(*) INTO v_billetes FROM Billete WHERE Matricula_Bus = :OLD.Matricula;

    IF v_viajes + v_billetes > 0 THEN
        RAISE_APPLICATION_ERROR(-20044, 'El bus ' || :OLD.Matricula ||
            ' tiene datos asociados (viajes=' || v_viajes || ', billetes=' || v_billetes || ').');
    END IF;
END;
/

-- -------------------------------------------------------------------------------------------
-- 3. PRUEBAS (bloque anonimo; al final ROLLBACK y comprobacion de restauracion)
-- -------------------------------------------------------------------------------------------
DECLARE
    v_msg VARCHAR2(300);
    v_num NUMBER;
    v_txt VARCHAR2(60);
    v_ant NUMBER;
    v_sal NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('==================== PRUEBAS P4 ====================');

    -- -------- F-PL-01 --------
    DBMS_OUTPUT.PUT_LINE('---- F-PL-01 pr_vender_billete ----');
    pr_vender_billete(9100, '1234-ABC', v_msg);
    DBMS_OUTPUT.PUT_LINE('Caso valido: ' || v_msg);
    SELECT COUNT(*) INTO v_num FROM Billete WHERE CodBillete = 9100;
    DBMS_OUTPUT.PUT_LINE('Billetes 9100 en tabla: ' || v_num || ' (esperado 1)');

    pr_vender_billete(9100, '1234-ABC', v_msg);
    DBMS_OUTPUT.PUT_LINE('Caso duplicado: ' || v_msg);

    BEGIN
        pr_vender_billete(9101, '9999-ZZZ', v_msg);
        DBMS_OUTPUT.PUT_LINE('ERROR: no se detecto el bus inexistente');
    EXCEPTION WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Caso excepcion (bus inexistente): ' || SQLERRM);
    END;
    SELECT COUNT(*) INTO v_num FROM Billete WHERE CodBillete = 9101;
    DBMS_OUTPUT.PUT_LINE('Billetes 9101 en tabla: ' || v_num || ' (esperado 0)');

    -- -------- F-PL-02 --------
    DBMS_OUTPUT.PUT_LINE('---- F-PL-02 fn_ingresos_ruta ----');
    DBMS_OUTPUT.PUT_LINE('Ingresos ruta 101: ' || fn_ingresos_ruta(101) || ' (esperado 57.5)');
    DBMS_OUTPUT.PUT_LINE('Ingresos ruta 999: ' || fn_ingresos_ruta(999) || ' (esperado 0)');

    -- -------- F-PL-03 --------
    DBMS_OUTPUT.PUT_LINE('---- F-PL-03 pr_subir_pasajero ----');
    pr_subir_pasajero(3, 50, v_msg);
    DBMS_OUTPUT.PUT_LINE('Caso valido: ' || v_msg);
    SELECT COUNT(*) INTO v_num FROM Viaje_Lleva_Pasajero WHERE IdViaje = 3;
    DBMS_OUTPUT.PUT_LINE('Pasajeros del viaje 3: ' || v_num || ' (esperado 1)');

    pr_subir_pasajero(3, 50, v_msg);
    DBMS_OUTPUT.PUT_LINE('Caso duplicado: ' || v_msg);

    BEGIN
        pr_subir_pasajero(999999, 50, v_msg);
        DBMS_OUTPUT.PUT_LINE('ERROR: no se detecto el viaje inexistente');
    EXCEPTION WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Caso excepcion (viaje inexistente): ' || SQLERRM);
    END;

    -- -------- F-PL-04 --------
    DBMS_OUTPUT.PUT_LINE('---- F-PL-04 pr_aumentar_salario ----');
    SELECT Salario INTO v_ant FROM Empleado WHERE NumEmpleado = 1;
    pr_aumentar_salario('CONDUCTOR', 10, v_num);
    SELECT Salario INTO v_sal FROM Empleado WHERE NumEmpleado = 1;
    DBMS_OUTPUT.PUT_LINE('Afectados: ' || v_num || ' (esperado 1); salario ' || v_ant || ' -> ' || v_sal);
    SELECT COUNT(*) INTO v_num FROM Auditoria_Empleado_Salario WHERE NumEmpleado = 1;
    DBMS_OUTPUT.PUT_LINE('Filas de auditoria de salario del empleado 1: ' || v_num || ' (esperado 1)');

    BEGIN
        pr_aumentar_salario('CONDUCTOR', 0, v_num);
        DBMS_OUTPUT.PUT_LINE('ERROR: no se detecto el porcentaje invalido');
    EXCEPTION WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Caso excepcion (porcentaje 0): ' || SQLERRM);
    END;

    -- -------- F-PL-05 --------
    DBMS_OUTPUT.PUT_LINE('---- F-PL-05 fn_bus_mas_viajes ----');
    DBMS_OUTPUT.PUT_LINE('Bus con mas viajes: ' || fn_bus_mas_viajes() || ' (esperado 1234-ABC)');

    -- -------- F-PL-06 --------
    DBMS_OUTPUT.PUT_LINE('---- F-PL-06 pr_revisar_buses ----');
    pr_revisar_buses();

    -- -------- F-TRG-01 --------
    DBMS_OUTPUT.PUT_LINE('---- F-TRG-01 viaje con bus operativo ----');
    INSERT INTO Viaje (Matricula, IdRuta, FechaHoraSalida)
    VALUES ('1234-ABC', 101, TIMESTAMP '2026-06-01 09:00:00');
    DBMS_OUTPUT.PUT_LINE('Caso valido: viaje insertado');
    BEGIN
        INSERT INTO Viaje (Matricula, IdRuta, FechaHoraSalida)
        VALUES ('9999-ZZZ', 101, TIMESTAMP '2026-06-01 09:00:00');
        DBMS_OUTPUT.PUT_LINE('ERROR: no se detecto el bus inexistente');
    EXCEPTION WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Caso rechazado (bus inexistente): ' || SQLERRM);
    END;

    -- -------- F-TRG-02 --------
    DBMS_OUTPUT.PUT_LINE('---- F-TRG-02 recarga de bono caducado ----');
    INSERT INTO Bono (IdCliente, NumBono, FechaCaducidad, Saldo, TipoBono, DistanciaValidez)
    VALUES (50, 999, DATE '2020-01-01', 10, 'MENSUAL', 5);
    BEGIN
        UPDATE Bono SET Saldo = Saldo + 10 WHERE IdCliente = 50 AND NumBono = 999;
        DBMS_OUTPUT.PUT_LINE('ERROR: no se detecto el bono caducado');
    EXCEPTION WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Caso rechazado (bono caducado): ' || SQLERRM);
    END;
    UPDATE Bono SET Saldo = Saldo + 10 WHERE IdCliente = 50 AND NumBono = 1;
    DBMS_OUTPUT.PUT_LINE('Caso valido: bono vigente recargado');

    -- -------- F-TRG-03 --------
    DBMS_OUTPUT.PUT_LINE('---- F-TRG-03 auditoria automatica de billetes ----');
    SELECT COUNT(*) INTO v_num FROM Auditoria_P4_Bus WHERE Tabla = 'BILLETE' AND Clave = '9100';
    DBMS_OUTPUT.PUT_LINE('Auditorias del billete 9100 tras el alta: ' || v_num || ' (esperado 1)');
    DELETE FROM Billete WHERE CodBillete = 9100;
    SELECT COUNT(*) INTO v_num FROM Auditoria_P4_Bus WHERE Tabla = 'BILLETE' AND Clave = '9100';
    DBMS_OUTPUT.PUT_LINE('Auditorias del billete 9100 tras el borrado: ' || v_num || ' (esperado 2)');

    -- -------- F-TRG-04 --------
    DBMS_OUTPUT.PUT_LINE('---- F-TRG-04 borrado de bus con datos ----');
    BEGIN
        DELETE FROM Bus WHERE Matricula = '1234-ABC';
        DBMS_OUTPUT.PUT_LINE('ERROR: no se detecto el bus con datos');
    EXCEPTION WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Caso rechazado (bus con datos): ' || SQLERRM);
    END;
    INSERT INTO Bus (Matricula, NumEmpleado_Conductor, Modelo, Estado, Plaza)
    VALUES ('TEST-001', 1, 'Bus de prueba', 'OPERATIVO', 10);
    DELETE FROM Bus WHERE Matricula = 'TEST-001';
    DBMS_OUTPUT.PUT_LINE('Caso valido: bus sin datos borrado');

    -- -------- restauracion --------
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('---- Restauracion (ROLLBACK) ----');
    SELECT COUNT(*) INTO v_num FROM Billete;
    DBMS_OUTPUT.PUT_LINE('Billetes tras ROLLBACK: ' || v_num || ' (esperado 2)');
    SELECT Salario INTO v_num FROM Empleado WHERE NumEmpleado = 1;
    DBMS_OUTPUT.PUT_LINE('Salario del empleado 1 tras ROLLBACK: ' || v_num || ' (esperado 2500)');
    SELECT COUNT(*) INTO v_num FROM Bono;
    DBMS_OUTPUT.PUT_LINE('Bonos tras ROLLBACK: ' || v_num || ' (esperado 1)');
    SELECT COUNT(*) INTO v_num FROM Cliente;
    DBMS_OUTPUT.PUT_LINE('Clientes tras ROLLBACK: ' || v_num || ' (esperado 2)');
    SELECT COUNT(*) INTO v_num FROM Auditoria_P4_Bus;
    DBMS_OUTPUT.PUT_LINE('Auditorias P4 tras ROLLBACK: ' || v_num || ' (esperado 0)');

    DBMS_OUTPUT.PUT_LINE('==================== FIN PRUEBAS P4 ====================');
END;
/

-- Red de seguridad: si el bloque anterior abortara, los datos de prueba no quedan.
ROLLBACK;

-- -------------------------------------------------------------------------------------------
-- 4. CIERRE: estado de los objetos P4 (deben estar VALID)
-- -------------------------------------------------------------------------------------------
PROMPT ============================================================
PROMPT Objetos P4 y su estado
PROMPT ============================================================
SELECT object_name, object_type, status
FROM user_objects
WHERE object_name IN ('PR_VENDER_BILLETE','FN_INGRESOS_RUTA','PR_SUBIR_PASAJERO',
                      'PR_AUMENTAR_SALARIO','FN_BUS_MAS_VIAJES','PR_REVISAR_BUSES')
ORDER BY object_name;

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name LIKE 'TRG_P4%'
ORDER BY object_name;

PROMPT ============================================================
PROMPT Errores de compilacion (deberia estar vacio)
PROMPT ============================================================
SELECT name, type, line, position, text
FROM user_errors
ORDER BY name, sequence;

COMMIT;
