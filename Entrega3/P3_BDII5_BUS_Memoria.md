# P3 · Estructuras de almacenamiento · Memoria

**Equipo BDII5 · Temática BUS** · Integrantes: (completar)

Optimización Oracle: índices B+, clústeres de tablas y vistas materializadas sobre el
esquema BUS de P1/P2.

## 1. Punto de partida

La base de datos BUS gestiona una empresa de autocares: flota, rutas y estaciones,
viajes y pasajeros, nóminas y especializaciones de empleados, talleres y proveedores,
y documentación digital almacenada como BLOB. El esquema lógico de P1 se mantiene:
las restricciones PK/UK/FK/CHECK tienen nombre explícito y las claves se declaran con
integridad referencial.

Tablas utilizadas en las fichas:

| Tabla | Filas | Uso en la práctica |
|---|---|---|
| VIAJE | 10.002 | detalle principal de las 4 fichas de índices |
| BUS | 2 | JOIN y filtros de clúster |
| RUTA | 1 | clúster C1 |
| RUTA_PASAPOR_ESTACION | 1 | clúster C1 |
| EMPLEADO / CONDUCTOR / MECANICO | 5 / 1 / 1 | clúster C2 |
| VIAJE_PARTICIONADO | 4 | MV de una tabla (F-VM-01) |
| VIAJE_LLEVA_PASAJERO | 2 | JOIN de la MV (F-VM-02) |
| PASAJERO / CLIENTE | 1 / 2 | vista INSTEAD OF de P4 |

Correcciones respecto a P1:

- El índice `Viaje(FechaHoraSalida)` se ha trasladado de la creación base (`BUS.sql`)
  a la ficha F-IND-01, para poder medir el plan **antes y después** de crearlo.
- Los datafiles de los tablespaces `ts_bus_*` se crean con autoextensión suficiente
  (2G/1G): con 128M la carga ET3 agotaba `ts_bus_datos` (`ORA-01658`).
- La limpieza inicial elimina también los objetos ET3 (MVs, réplicas `_CL`, clústeres,
  auditoría) para que el script se pueda ejecutar dos veces seguidas.

## 2. Operaciones y datos

### Carga de datos de prueba

`Inserts.sql` carga los datos de P1 y añade un volumen de prueba **repetible** (mismo
`INSERT ... SELECT` determinista en cada reconstrucción):

```sql
INSERT INTO Viaje (Matricula, IdRuta, FechaHoraSalida)
SELECT CASE WHEN MOD(LEVEL, 2) = 0 THEN '1234-ABC' ELSE '5678-DEF' END,
       101,
       TIMESTAMP '2025-01-01 00:00:00' + NUMTODSINTERVAL(LEVEL * 30, 'MINUTE')
FROM dual CONNECT BY LEVEL <= 10000;
```

Resultado: **10.002 filas en VIAJE** (2 de P1 + 10.000 nuevas), repartidas cada 30
minutos entre 2025 y 2026 y alternando los dos buses. Las tablas relacionadas
mantienen un volumen coherente (BUS 2, RUTA 1, PASAJERO 1...).

### Distribución de los filtros

| Filtro | Filas | % sobre VIAJE |
|---|---|---|
| 1 día | 48 | 0,48 % |
| 90 días | 4.320 | 43,19 % |
| Matrícula + 1 semana | 168 | 1,68 % |
| Solo 1 semana (sin 1ª columna) | 336 | 3,36 % |
| IdRuta + 1 semana | 336 | 3,36 % |

### Operaciones y frecuencias (hipótesis de trabajo)

| Operación | Frecuencia media | Pico |
|---|---|---|
| Listado de viajes por periodo | 120/h | 300/h |
| Viajes de un bus en un periodo | 60/h | 150/h |
| Viajes de un día (TRUNC) | 40/h | 100/h |
| Fechas de viajes de una ruta ordenadas | 80/h | 200/h |
| Consulta del resumen de viajes (MV) | 200/h | 500/h |
| Consulta de ingresos por mes (MV) | 20/h | 60/h |
| Modificación de viajes/buses/rutas | 30/h | 90/h |

Estadísticas recogidas con `DBMS_STATS.GATHER_SCHEMA_STATS(USER, cascade => TRUE)`
después de la carga.

## 3. Fichas de análisis

### F-IND-01 · I1 · índice simple sobre `VIAJE(FechaHoraSalida)`

- **Tarea y objeto:** índice B-tree simple `IDX_P3_VIAJE_FECHA` sobre VIAJE.
- **Operación de negocio:** listado de viajes de un periodo; la misma SQL cambia de
  resultado según la ventana (pocas o muchas filas).
- **Frecuencia y pico:** 120/h media, 300/h en hora punta.
- **Entradas y salida:** `:t1, :t2` TIMESTAMP; salida de control: 48 filas (1 día) y
  4.320 (90 días).
- **Estado de referencia:** 10.002 filas; sin índice sobre FechaHoraSalida; PK y
  demás índices de P1 disponibles.
- **Cambios y confirmación:** solo lectura, no modifica datos.
- **SQL:**
  ```sql
  SELECT IdViaje, Matricula, FechaHoraSalida FROM Viaje
  WHERE FechaHoraSalida >= :t1 AND FechaHoraSalida < :t2;
  ```
- **Predicados:** rango sobre FechaHoraSalida. **JOIN:** no. **Ordenación:** no.
- **Volumen y distribución:** 48 (0,48 %) y 4.320 (43,19 %).
- **Antes:** `TABLE ACCESS FULL VIAJE` en ambos casos.
- **Después:** `INDEX RANGE SCAN IDX_P3_VIAJE_FECHA` + `TABLE ACCESS BY INDEX ROWID
  BATCHED VIAJE` en ambos casos. Definición: NORMAL, NONUNIQUE, VALID, 10.002 filas,
  27 leaf blocks.
- **Comprobaciones:** el recuento devuelve 48 y 4.320 antes y después.
- **Decisión:** se mantiene. Es el rango más general sobre VIAJE y sirve de
  referencia para I2, I3 e I4. Nota del enunciado: tener 10.000 filas no garantiza
  que Oracle use el índice; con rangos muy amplios puede preferir el full scan.

### F-IND-02 · I2 · índice compuesto sobre `VIAJE(Matricula, FechaHoraSalida)`

- **Tarea y objeto:** índice compuesto `IDX_P3_VIAJE_BUS_FECHA`.
- **Operación de negocio:** viajes de un bus en un periodo (igualdad + rango).
- **Frecuencia y pico:** 60/h media, 150/h pico.
- **Entradas y salida:** matrícula y una semana; 168 filas (1,68 %). Variante sin la
  primera columna: 336 filas (3,36 %).
- **Estado de referencia:** 10.002 filas; I1 disponible; ningún índice compuesto.
- **SQL:**
  ```sql
  SELECT IdViaje, Matricula, FechaHoraSalida FROM Viaje
  WHERE Matricula = :m AND FechaHoraSalida >= :t1 AND FechaHoraSalida < :t2;
  -- Variante obligatoria: sin la primera columna
  SELECT IdViaje, Matricula, FechaHoraSalida FROM Viaje
  WHERE FechaHoraSalida >= :t1 AND FechaHoraSalida < :t2;
  ```
- **Justificación del orden:** primero la columna de **igualdad** (Matricula) y
  después la de **rango** (FechaHoraSalida). Al revés, el rango inicial impediría
  restringir por matrícula dentro del índice.
- **Antes:** la consulta con igualdad + rango usa `IDX_P3_VIAJE_FECHA` (no hay
  compuesto); la variante también.
- **Después:** la consulta con igualdad + rango usa
  `INDEX RANGE SCAN IDX_P3_VIAJE_BUS_FECHA`; la variante **sigue usando I1**, es decir,
  el compuesto no sirve si no se filtra por su primera columna. Definición: NORMAL,
  NONUNIQUE, 10.002 filas, 40 leaf blocks.
- **Decisión:** se mantiene. Reduce las filas candidatas en igualdad + rango y no es
  redundante con I1 (cada uno cubre un patrón distinto).

### F-IND-03 · I3 · índice funcional sobre `VIAJE(TRUNC(FechaHoraSalida))`

- **Tarea y objeto:** índice sobre expresión `IDX_P3_VIAJE_DIA`, FUNCTION-BASED NORMAL;
  expresión registrada: `TRUNC("FECHAHORASALIDA")`.
- **Operación de negocio:** viajes de un día concreto.
- **Frecuencia y pico:** 40/h media, 100/h pico.
- **Entradas y salida:** día; 48 filas.
- **SQL:**
  ```sql
  -- consulta con la expresión indexada
  SELECT IdViaje, FechaHoraSalida FROM Viaje WHERE TRUNC(FechaHoraSalida) = DATE '2025-03-05';
  -- consulta de control (columna directa)
  SELECT IdViaje, FechaHoraSalida FROM Viaje
  WHERE FechaHoraSalida >= TIMESTAMP '2025-03-05 00:00:00'
    AND FechaHoraSalida <  TIMESTAMP '2025-03-06 00:00:00';
  ```
- **Antes:** expresión → `TABLE ACCESS FULL VIAJE`; control → `INDEX RANGE SCAN
  IDX_P3_VIAJE_FECHA`.
- **Después:** expresión → `INDEX RANGE SCAN IDX_P3_VIAJE_DIA`; control → sin cambios
  (`IDX_P3_VIAJE_FECHA`). El índice funcional no se usa para filtrar por la columna
  desnuda y el índice normal no sirve para `TRUNC`.
- **Comprobaciones:** ambas consultas devuelven 48 filas.
- **Decisión:** se mantiene porque hay operaciones por día (`TRUNC`); si no las
  hubiera, sería prescindible por su coste de mantenimiento.

### F-IND-04 · I4 · acceso solo-índice sobre `VIAJE(IdRuta, FechaHoraSalida)`

- **Tarea y objeto:** índice covering `IDX_P3_VIAJE_COVERING`.
- **Operación de negocio:** fechas de salida de los viajes de una ruta en una semana,
  ordenadas.
- **Frecuencia y pico:** 80/h media, 200/h pico.
- **SQL:**
  ```sql
  SELECT FechaHoraSalida FROM Viaje
  WHERE IdRuta = :r AND FechaHoraSalida >= :t1 AND FechaHoraSalida < :t2
  ORDER BY FechaHoraSalida;
  ```
- **Predicados:** igualdad IdRuta + rango Fecha. **Ordenación:** ORDER BY
  FechaHoraSalida.
- **Volumen:** 336 filas (3,36 %).
- **Antes:** `TABLE ACCESS BY INDEX ROWID BATCHED VIAJE` + `INDEX RANGE SCAN
  IDX_P3_VIAJE_FECHA` para la consulta cubierta; con `ORDER BY IdViaje` además
  `SORT ORDER BY`.
- **Después:** la consulta cubierta se resuelve con `INDEX RANGE SCAN
  IDX_P3_VIAJE_COVERING` **sin TABLE ACCESS** y **sin SORT ORDER BY** (el índice ya
  entrega el orden). La variante `ORDER BY IdViaje` vuelve a `SORT ORDER BY` +
  `TABLE ACCESS BY INDEX ROWID BATCHED` + `INDEX RANGE SCAN IDX_P3_VIAJE_COVERING`.
- **Comprobaciones:** consulta a PLAN_TABLE del plan cubierto → 0 filas `TABLE ACCESS`;
  del plan no cubierto → 1 fila. **NULL:** IdRuta y FechaHoraSalida son NOT NULL, el
  índice contiene todas las filas.
- **Decisión:** se mantiene. Evita el acceso a tabla y la ordenación en la consulta
  cubierta; el espacio extra (33 leaf blocks) es pequeño.

### F-CLU-01 · C1 · clúster `RUTA / RUTA_PASAPOR_ESTACION` (JOIN)

- **Tarea y objeto:** clúster indexado `CL_RUTA_PASA(IdRuta)` con `RUTA_CL` y
  `RUTA_PASAPOR_ESTACION_CL`; índice del clúster `IDX_CL_RUTA_PASA` creado antes de
  cargar.
- **Operación de negocio:** recorrido de una ruta con sus estaciones.
- **Frecuencia y pico:** 50/h media, 120/h pico.
- **SQL:**
  ```sql
  SELECT r.Origen_Destino, e.CodEstacion, e.Fecha
  FROM Ruta r JOIN Ruta_PasaPor_Estacion e ON e.IdRuta = r.IdRuta
  WHERE r.IdRuta = 101;
  ```
- **Preparación:** copias con restricciones equivalentes (`PK_RUTA_CL`,
  `CK_RUTA_CL_TIEMPO`, `PK_RPE_CL` y `FK_RPE_CL_RUTA` que apunta a la **copia**).
- **Equivalencia:** recuentos 1/1/1/1; diferencias en ambos sentidos (MINUS)
  0/0/0/0.
- **Media y máximo de filas por clave:** 1 / 1.
- **Planes:** original → índice PK de la tabla; copia → `TABLE ACCESS CLUSTER` sobre
  `RUTA_PASAPOR_ESTACION_CL` (filas de la misma clave en el mismo bloque). Mismos
  resultados (1 fila).
- **DML sobre las copias:** INSERT válido de ruta 102 + estación; INSERT rechazado con
  `ORA-02291` (FK inexistente); `ROLLBACK` restaura los recuentos.
- **Decisión:** el clúster es adecuado cuando se leen juntas filas de la misma clave;
  el coste es que la clave no debe cambiar (actualizarla es caro).

### F-CLU-02 · C2 · misma pareja, operación menos favorable (una tabla, otra clave)

- **Tarea y objeto:** mismo clúster C1, consultando solo `RUTA_PASAPOR_ESTACION` por
  `CodEstacion` (columna que no es la clave del clúster).
- **SQL:**
  ```sql
  SELECT CodEstacion, Fecha FROM Ruta_PasaPor_Estacion WHERE CodEstacion = 100;
  ```
- **Planes:** original → `INDEX SKIP SCAN PK_RUTA_PASA_ESTACION`; copia →
  `INDEX FAST FULL SCAN PK_RPE_CL`. Mismos resultados (1 fila).
- **Interpretación:** el índice del clúster no puede hacer skip scan sobre la copia
  con la misma eficacia: la operación no se beneficia de la agrupación física.
- **Decisión:** el clúster sigue siendo adecuado para F-CLU-01; para filtros por
  otras claves se mantiene el índice de la tabla original.

### F-VM-01 · MV1 · `MV_VIAJES_POR_MES` (agregación sobre una tabla)

- **Tarea y objeto:** MV `BUILD IMMEDIATE`, `REFRESH COMPLETE ON DEMAND`,
  `DISABLE QUERY REWRITE` sobre `VIAJE_PARTICIONADO` + vista ordinaria equivalente
  `V_VIAJES_POR_MES`.
- **Operación de negocio:** viajes e ingresos por mes.
- **Frecuencia:** consulta 20/h (60/h pico); tablas modificadas a diario; refresco
  nocturno (retraso aceptable < 24 h).
- **SQL:**
  ```sql
  SELECT TO_CHAR(FechaSalida,'YYYY-MM') mes, COUNT(*) num_viajes, SUM(Precio) ingresos,
         COUNT(DISTINCT Matricula) buses_distintos
  FROM Viaje_Particionado GROUP BY TO_CHAR(FechaSalida,'YYYY-MM');
  ```
- **Planes:** consulta original → `HASH GROUP BY` + `PARTITION RANGE ALL` +
  `TABLE ACCESS FULL VIAJE_PARTICIONADO`; consulta sobre la MV → `MAT_VIEW ACCESS
  FULL MV_VIAJES_POR_MES`.
- **Protocolo (pasos 1-5):** estado inicial igual (0 diferencias); se inserta un viaje
  de 2026-03 y se confirma → la vista muestra 2 y la MV sigue con 1; `REFRESH
  COMPLETE` → coinciden; se borra el viaje y se confirma → la vista vuelve a 1 y la MV
  conserva 2; nuevo refresco → 0 diferencias en ambos sentidos. La vista ordinaria se
  consultó en cada paso.
- **USER_MVIEWS:** REFRESH_MODE DEMAND, REFRESH_METHOD COMPLETE, BUILD_MODE
  IMMEDIATE, REWRITE deshabilitado, STALENESS FRESH tras el refresco.
- **Decisión:** adecuada. Ahorra la agrupación en cada consulta; el coste es el
  espacio y un refresco completo periódico.

### F-VM-02 · MV2 · `MV_RESUMEN_VIAJES_BUS_P3` (JOIN de varias tablas + GROUP BY)

- **Tarea y objeto:** MV con JOIN de BUS, VIAJE, RUTA y VIAJE_LLEVA_PASAJERO,
  `GROUP BY` y `COUNT(DISTINCT)`, `DISABLE QUERY REWRITE`; vista ordinaria
  equivalente `V_RESUMEN_VIAJES_BUS`.
- **Frecuencia:** consulta 200/h (500/h pico); refresco nocturno.
- **Planes:** original → `HASH GROUP BY` + `TABLE ACCESS FULL VIAJE`; MV →
  `MAT_VIEW ACCESS FULL MV_RESUMEN_VIAJES_BUS_P3`.
- **Protocolo:** estado inicial 0 diferencias; y por cada tabla del JOIN que afecta
  al resultado, un cambio con COMMIT, comprobación de que la vista lo refleja y la MV
  no, refresco, restauración y nuevo refresco:
  - BUS: bus '9999-XYZ' + viaje → vista 1 grupo / MV 0.
  - RUTA: ruta 999 + viaje → vista 1 / MV 0.
  - VIAJE: viaje nuevo → vista un grupo más / MV sin él.
  - VIAJE_LLEVA_PASAJERO: nuevo pasajero enlazado → vista 2 pasajeros / MV 1.
  Todos los pasos terminan con 0 diferencias en ambos sentidos.
- **Decisión:** adecuada para resúmenes muy consultados; el refresco completo
  reevalúa el JOIN y la agregación, así que se programa fuera de hora punta.

## 4. Decisiones finales

- **Se mantienen** los cuatro índices: simple de rango (I1), compuesto igualdad+rango
  (I2), funcional (I3) y covering (I4). Cada uno cubre un patrón distinto y los planes
  lo confirman.
- **Clúster:** útil para lecturas de filas relacionadas por la clave (F-CLU-01); no
  aporta para filtros por otras claves (F-CLU-02). Las copias `_CL` son de análisis:
  no sustituyen a las tablas originales.
- **MVs:** las dos se mantienen; el refresco completo y su coste se asume por la
  frecuencia de lectura. Se descarta la reescritura automática de consultas
  (`DISABLE QUERY REWRITE`).
- **Límites:** los planes son estimaciones del optimizador; no se han medido tiempos
  reales. La distribución de datos es sintética y determinista.

## 5. Instrucciones de ejecución

1. Como SYS (SYSDBA) en la PDB BDII, una sola vez: `@SYS/Main_SYS.sql`.
2. Como ALUMNO: `@ALUMNO/Main_ALUMNO.sql` desde `init-scripts/`, o el fichero único
   `P3_BDII5_BUS.sql` (sin `@@`, válido para cualquier cliente).
3. Las pruebas que deben fallar están en `ALUMNO/Pruebas.sql` (se ejecutan aparte).
4. Los registros de las dos ejecuciones consecutivas son `P3_BDII5_BUS_EJEC1.txt` y
   `P3_BDII5_BUS_EJEC2.txt`.
