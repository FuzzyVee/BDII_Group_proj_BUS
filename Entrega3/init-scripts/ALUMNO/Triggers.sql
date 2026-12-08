-- ===========================================================================================
-- ENTREGA 3 - Triggers.sql (preparacion P4: PL/SQL y triggers)
-- Proyecto BDII [[BUSSESS]] - BDII5_BDII_5::BUS
-- ===========================================================================================
-- Ejecutar como ALUMNO, despues de Inserts.sql, dentro de Main_ALUMNO.sql.
-- Reejecutable: CREATE OR REPLACE TRIGGER/VIEW y tabla de auditoria con
-- DROP IF EXISTS previo. Los triggers de disjuncion de la ET2 ya estan en
-- BUS.sql (trg_conductor_exclusivo, trg_gerente_exclusivo,
-- trg_dependiente_exclusivo); aqui van los dos patrones nuevos de la P4:
--
--   T1 AFTER UPDATE OF Salario -> auditoria en tabla propia.
--      En la carga (Inserts.sql) todavia NO existe: no dispara en la carga,
--      solo en UPDATEs posteriores. WHEN evita auditar cambios sin efecto.
--   T2 INSTEAD OF sobre v_pasajero_completa (Cliente JOIN Pasajero):
--      una vista con JOIN no es actualizable sin ayuda; el trigger reparte
--      cada operacion entre Cliente (padre) y Pasajero (hijo).
-- ===========================================================================================

SET ECHO ON;
SET FEEDBACK ON;
SET SERVEROUTPUT ON;
SET LINESIZE 300;
SET PAGESIZE 200;

PROMPT ============================================================
PROMPT T1 - Auditoria de cambios de salario
PROMPT ============================================================
BEGIN EXECUTE IMMEDIATE 'DROP TABLE Auditoria_Empleado_Salario';
EXCEPTION WHEN OTHERS THEN NULL; END;
/

CREATE TABLE Auditoria_Empleado_Salario (
    IdAuditoria      NUMBER(10) GENERATED ALWAYS AS IDENTITY
                     CONSTRAINT pk_auditoria_salario PRIMARY KEY,
    NumEmpleado      NUMBER(10) NOT NULL,
    SalarioAnterior  NUMBER(10),
    SalarioNuevo     NUMBER(10),
    FechaCambio      TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
) SEGMENT CREATION IMMEDIATE TABLESPACE ts_bus_datos;

CREATE OR REPLACE TRIGGER trg_p3_auditoria_salario
AFTER UPDATE OF Salario ON Empleado
FOR EACH ROW
WHEN (OLD.Salario <> NEW.Salario)
BEGIN
    INSERT INTO Auditoria_Empleado_Salario
        (NumEmpleado, SalarioAnterior, SalarioNuevo)
    VALUES
        (:NEW.NumEmpleado, :OLD.Salario, :NEW.Salario);
END;
/

PROMPT ============================================================
PROMPT T2 - Vista completa de pasajero + triggers INSTEAD OF
PROMPT ============================================================
CREATE OR REPLACE VIEW v_pasajero_completa AS
SELECT c.IdCliente, c.EmailContacto, c.TipoCliente,
       p.Nombre, p.Apellidos, p.FechaNacimiento, p.NombreCompleto
FROM Cliente c
JOIN Pasajero p ON p.IdCliente = c.IdCliente;

CREATE OR REPLACE TRIGGER trg_p3_pasajero_insert
INSTEAD OF INSERT ON v_pasajero_completa
FOR EACH ROW
BEGIN
    INSERT INTO Cliente (IdCliente, EmailContacto, TipoCliente)
    VALUES (:NEW.IdCliente, :NEW.EmailContacto,
            NVL(:NEW.TipoCliente, 'PASAJERO'));

    INSERT INTO Pasajero (IdCliente, Nombre, Apellidos, FechaNacimiento)
    VALUES (:NEW.IdCliente, :NEW.Nombre, :NEW.Apellidos, :NEW.FechaNacimiento);
END;
/

CREATE OR REPLACE TRIGGER trg_p3_pasajero_update
INSTEAD OF UPDATE ON v_pasajero_completa
FOR EACH ROW
BEGIN
    UPDATE Cliente
       SET EmailContacto = :NEW.EmailContacto,
           TipoCliente   = :NEW.TipoCliente
     WHERE IdCliente = :OLD.IdCliente;

    UPDATE Pasajero
       SET Nombre          = :NEW.Nombre,
           Apellidos       = :NEW.Apellidos,
           FechaNacimiento = :NEW.FechaNacimiento
     WHERE IdCliente = :OLD.IdCliente;
END;
/

CREATE OR REPLACE TRIGGER trg_p3_pasajero_delete
INSTEAD OF DELETE ON v_pasajero_completa
FOR EACH ROW
BEGIN
    DELETE FROM Pasajero WHERE IdCliente = :OLD.IdCliente;
    DELETE FROM Cliente  WHERE IdCliente = :OLD.IdCliente;
END;
/

PROMPT ============================================================
PROMPT T3 - Validacion de regla de negocio: solo buses operativos
PROMPT ============================================================
-- Regla con logica adicional a las restricciones declarativas: un viaje solo
-- puede asignarse a un bus en estado OPERATIVO. La FK garantiza que el bus
-- existe; el trigger valida ademas su estado y devuelve un error propio.
CREATE OR REPLACE TRIGGER trg_p4_validar_viaje
BEFORE INSERT ON Viaje
FOR EACH ROW
DECLARE
    v_estado Bus.Estado%TYPE;
BEGIN
    SELECT Estado INTO v_estado FROM Bus WHERE Matricula = :NEW.Matricula;

    IF v_estado <> 'OPERATIVO' THEN
        RAISE_APPLICATION_ERROR(-20030,
            'El bus ' || :NEW.Matricula || ' no esta operativo (' || v_estado || ')');
    END IF;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20031,
            'El bus ' || :NEW.Matricula || ' no existe');
END;
/

PROMPT ============================================================
PROMPT Triggers ET3 creados y estado (deben estar ENABLED)
PROMPT ============================================================
SELECT trigger_name, table_name, triggering_event, status
FROM user_triggers
WHERE trigger_name LIKE 'TRG_P3%' OR trigger_name LIKE 'TRG_P4%'
ORDER BY trigger_name;

COMMIT;
