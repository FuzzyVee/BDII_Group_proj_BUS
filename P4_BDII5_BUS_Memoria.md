# P4 · Estructuras de control: PL/SQL, cursores y triggers · Memoria

**Equipo BDII5 · Temática BUS** · Integrantes: (completar)

## 1. Punto de partida

Se parte del esquema BUS (flota de autocares, rutas, viajes, pasajeros, empleados
con especializaciones disjuntas, talleres, proveedores y documentación BLOB) de
P1-P3. Los objetos de P4 se apoyan en las tablas ya reconstruidas por el script
único `P3_BDII5_BUS.sql` (que también contiene el código de P4):

- **Procesos almacenados** (F-PL-01..06): 2 funciones y 4 procedimientos.
- **Triggers** (F-TRG-01..05): auditoría, validación y acciones INSTEAD OF.
- Los triggers de disyunción de ET2 (`TRG_CONDUCTOR_EXCLUSIVO`,
  `TRG_GERENTE_EXCLUSIVO`, `TRG_DEPENDIENTE_EXCLUSIVO`) se mantienen como
  validación adicional.

## 2. Operaciones y datos

Los datos de prueba se cargan con `Inserts.sql` (repetible: 10.002 viajes, 2 buses,
1 ruta, 1 pasajero, 1 bono...). Las pruebas de P4 no dejan cambios: cada grupo
termina con `ROLLBACK`, y las comprobaciones de los triggers se hacen en
`Pruebas.sql` (script aparte para los errores esperados).

## 3. Fichas de procesos

### F-PL-01 · `FN_P4_INGRESOS_MES`

- **Operación:** ingresos totales de un mes en la tabla particionada.
- **Parámetros:** `p_mes IN VARCHAR2` (formato YYYY-MM); retorna `NUMBER`.
- **Cursor:** implícito (agregado `SELECT SUM INTO`).
- **Excepciones:** `NO_DATA_FOUND` → 0; `OTHERS` → mensaje por `DBMS_OUTPUT` y NULL.
- **Pruebas:** `'2026-03'` → **15**; `'1900-01'` sin filas → **0**.

### F-PL-02 · `PR_P4_SUBIR_SALARIO`

- **Operación:** sube el salario de un empleado un porcentaje.
- **Parámetros:** `p_empleado IN NUMBER`, `p_pct IN NUMBER`, `p_nuevo OUT NUMBER`.
- **Cursor:** **explícito `C_EMPLEADO ... FOR UPDATE`**; `UPDATE ... WHERE CURRENT OF`.
- **Excepciones:** `NO_DATA_FOUND` si el empleado no existe; `-20020` si `p_pct <= 0`;
  `OTHERS` registra y propaga.
- **Transacción:** la cierra quien invoca (el cursor FOR UPDATE queda abierto hasta
  terminar el recorrido).
- **Pruebas:** empleado 1 al 10 % → **2500 → 2750** (ROLLBACK); empleado 9999 →
  rechazado; el trigger de auditoría registra el cambio y el ROLLBACK lo deshace.

### F-PL-03 · `PR_P4_REASIGNAR_VIAJE`

- **Operación:** cambia un viaje de bus comprobando que el bus esté operativo.
- **Parámetros:** `p_id_viaje IN NUMBER`, `p_matricula IN VARCHAR2`, `p_msg OUT VARCHAR2`.
- **Cursores:** explícito `C_VIAJES_BUS` + implícitos (`SELECT INTO`).
- **Excepciones:** `NO_DATA_FOUND` (viaje o bus inexistente); `OTHERS` → mensaje.
- **Pruebas:** viaje 1 a `5678-DEF` → *"OK: viaje 1 pasa de 1234-ABC a 5678-DEF
  (viajes del bus: 5002)"*; bus `0000-XXX` → *"ERROR: no existe el viaje 1 o el bus
  0000-XXX"*; ROLLBACK.

### F-PL-04 · `PR_P4_INFORME_FLOTA`

- **Operación:** informe de la flota con viajes por bus.
- **Cursores:** **explícito `C_BUSES`** y **implícito anidado** `COUNT(*)` por bus.
- **Excepciones:** `OTHERS` → mensaje.
- **Pruebas:** salida `1234-ABC OPERATIVO 55 plazas, 5001 viajes` y
  `5678-DEF OPERATIVO 50 plazas, 5001 viajes`.

### F-PL-05 · `PR_P4_CONSUMIR_BONO`

- **Operación:** descuenta un importe del saldo de un bono.
- **Parámetros:** `p_id_cliente`, `p_num_bono`, `p_importe IN`, `p_saldo OUT`.
- **Cursor:** **explícito `C_BONO ... FOR UPDATE`**; `UPDATE ... WHERE CURRENT OF`.
- **Excepciones:** `-20022` importe no positivo; `-20023` saldo insuficiente;
  `NO_DATA_FOUND` bono inexistente.
- **Pruebas:** bono 50/1 con 10 → **saldo 40**; importe 10000 → rechazado (40 <
  10000); bono 12345/99 → rechazado; ROLLBACK.

### F-PL-06 · `FN_P4_PASAJEROS_VIAJE`

- **Operación:** número de pasajeros de un viaje.
- **Parámetros:** `p_id_viaje IN NUMBER`; retorna `NUMBER`.
- **Cursor:** implícito (`SELECT COUNT(*) INTO`).
- **Excepciones:** `OTHERS` → mensaje y NULL.
- **Pruebas:** viaje 1 → **1**.

## 4. Fichas de triggers

### F-TRG-01 · `TRG_P3_AUDITORIA_SALARIO` (acción automática)

- **Tabla y eventos:** EMPLEADO, `AFTER UPDATE OF Salario`, por fila,
  `WHEN (OLD.Salario <> NEW.Salario)`.
- **Diseño:** inserta en `AUDITORIA_EMPLEADO_SALARIO` (`:OLD.Salario`,
  `:NEW.Salario`, empleado y fecha). El `WHEN` evita auditar cambios sin efecto.
- **Tabla mutante:** no lee EMPLEADO; solo escribe la tabla de auditoría.
- **Pruebas (Pruebas.sql, Prueba 2):** UPDATE de +100 → aparece la fila de auditoría;
  tras ROLLBACK el salario vuelve a 2500 y la auditoría queda a 0 filas.

### F-TRG-02 · `TRG_P4_VALIDAR_VIAJE` (validación de regla de negocio)

- **Tabla y eventos:** VIAJE, `BEFORE INSERT`, por fila (`:NEW.Matricula`).
- **Regla:** un viaje solo se asigna a un bus existente y **OPERATIVO**. Errores
  `-20030` (no operativo) y `-20031` (no existe).
- **Tabla mutante:** lee BUS, no VIAJE, por lo que no hay tabla mutante.
- **Pruebas (Prueba 4):** con el bus en `EN REPARACION`, el INSERT se rechaza con
  `ORA-20030`; ROLLBACK deja el bus OPERATIVO.

### F-TRG-03 · `TRG_P3_PASAJERO_INSERT` (acción INSTEAD OF)

- **Tabla y eventos:** vista `V_PASAJERO_COMPLETA`, `INSTEAD OF INSERT`, por fila.
- **Diseño:** parte la operación entre CLIENTE (padre, `NVL(TipoCliente,'PASAJERO')`)
  y PASAJERO (hijo) usando `:NEW`.
- **Pruebas (Prueba 3):** INSERT a través de la vista → fila visible en PASAJERO;
  ROLLBACK deshace.

### F-TRG-04 · `TRG_P3_PASAJERO_UPDATE` (acción INSTEAD OF)

- **Tabla y eventos:** vista, `INSTEAD OF UPDATE`, por fila (`:OLD` para localizar,
  `:NEW` para los valores).
- **Diseño:** actualiza CLIENTE (email, tipo) y PASAJERO (nombre, apellidos, fecha).
- **Pruebas (Prueba 3):** UPDATE del email a través de la vista → se ve en CLIENTE;
  ROLLBACK.

### F-TRG-05 · `TRG_P3_PASAJERO_DELETE` (acción INSTEAD OF)

- **Tabla y eventos:** vista, `INSTEAD OF DELETE`, por fila (`:OLD.IdCliente`).
- **Diseño:** borra primero PASAJERO (hijo) y después CLIENTE (padre).
- **Pruebas (Prueba 3):** DELETE a través de la vista → 0 pasajeros con ese id;
  ROLLBACK.

## 5. Decisiones y conclusiones

- **Restricción declarativa** (PK/FK/CHECK) cuando la regla se puede expresar así;
  **trigger** solo cuando hace falta lógica (estado del bus) o acciones (auditoría,
  vista no actualizable).
- `FOR UPDATE` se usa en los dos procesos que modifican filas tras leerlas, con
  `WHERE CURRENT OF` para actualizar exactamente la fila del cursor.
- Los triggers INSTEAD OF permiten escribir a través de una vista con JOIN sin
  exponer la tabla base al usuario.
- **No probado:** concurrencia real de dos sesiones sobre `FOR UPDATE` (se ha
  probado en una sola sesión).

## 6. Instrucciones de ejecución

1. Como ALUMNO: `@ALUMNO/Main_ALUMNO.sql` o el fichero único `P3_BDII5_BUS.sql`.
2. Errores esperados: `ALUMNO/Pruebas.sql` (se ejecuta aparte; el registro es
   `P3_BDII5_BUS_PRUEBAS.txt`).
3. Registros de las dos ejecuciones consecutivas: `P3_BDII5_BUS_EJEC1.txt` y
   `P3_BDII5_BUS_EJEC2.txt`.
