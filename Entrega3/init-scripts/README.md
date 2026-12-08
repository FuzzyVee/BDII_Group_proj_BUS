# ET3 — Init-scripts por usuario

Base: scripts de ET2 reutilizados (`BUS.sql`, `Inserts.sql`, `TableSpaces.sql`,
`Privilegues.sql`, `Alters.sql`, `erase.sql`) + acciones nuevas de la P3/P4.
Cada script hace **una acción** (`<Accion>.sql`) y se ejecuta con **el usuario
adecuado**, agrupado en su carpeta.

## Árbol

```
init-scripts/
├── Main.sql                        ← índice: comprueba sesión e indica el lanzador
├── P3_BDII5_BUS.sql                ← script único autosuficiente (sin @@): ALUMNO completo
├── SYS/
│   ├── Main_SYS.sql                ← lanzador SYS: tablespaces → privilegios → sistema
│   ├── TableSpaces.sql             ← CREATE TABLESPACE ts_bus_* (ET2)
│   ├── Privilegues.sql             ← usuario ALUMNO, GRANTs y cuotas (ET2)
│   └── ConfiguracionSistema.sql    ← ALTER SYSTEM (extraído de Alters.sql ET2)
└── ALUMNO/
    ├── Main_ALUMNO.sql             ← lanzador ALUMNO: esquema → datos → P3 → triggers
    ├── BUS.sql                     ← esquema ET2: tablas, índices base, vistas, triggers ET2
    ├── Alters.sql                  ← renombra restricciones SYS_C% del esquema ALUMNO
    ├── Inserts.sql                 ← carga ET2, pruebas negativas, MOVE/REBUILD, particiones
    ├── Indices.sql                 ← P3: 3 índices aceptados + 1 rechazado medido y descartado
    ├── Clusters.sql                ← P3: clúster Ruta/Ruta_PasaPor y Empleado/subtipos (réplicas _CL)
    ├── VistasMaterializadas.sql    ← P3: MV resumen de viajes + MV viajes/mes, refrescadas al final
    ├── Triggers.sql                ← P4: auditoría de salario + INSTEAD OF sobre v_pasajero_completa
    ├── P4_Procesos.sql             ← P4: 6 procesos/6 cursores (FOR UPDATE) + bloque de pruebas
    ├── Verificacion.sql            ← cierre: estado en el diccionario de datos
    ├── Pruebas.sql                 ← MANUAL, separado: stale de MV, auditoría, INSTEAD OF (restaura todo)
    └── erase.sql                   ← MANUAL: limpieza total del esquema
```

## Orden de ejecución

| Paso | Conectado como | Comando | Cuándo |
|---|---|---|---|
| 1 | SYS (SYSDBA) | `@@SYS/Main_SYS.sql` | Solo la primera vez (idempotente) |
| 2 | ALUMNO | `@@ALUMNO/Main_ALUMNO.sql` | La entrega completa; reejecutable (BUS.sql suelta sus tablas) |

Desde dentro de cada subcarpeta, lo mismo con `@@Main_SYS.sql` /
`@@Main_ALUMNO.sql`. Ningún script lleva contraseñas embebidas: hay que
conectarse primero como el usuario indicado (el `Main` de cada usuario
imprime el `SESSION_USER` para comprobarlo).

### Ejecución autosuficiente (sin `@@`)

`P3_BDII5_BUS.sql` es el mismo flujo que `ALUMNO/Main_ALUMNO.sql` concatenado
en **un único fichero**, sin includes: `BUS → Alters → Inserts → Indices →
Clusters → VistasMaterializadas → Triggers → Verificacion`. Sirve para
clientes que no resuelven `@@` (hojas SQL de SQL Developer, DBeaver, etc.):

```
-- conectado como ALUMNO en la PDB BDII
@P3_BDII5_BUS.sql
```

Se puede ejecutar **dos veces seguidas** sin limpieza manual: la cabecera de
`BUS.sql` elimina también los objetos ET3 de una ejecución anterior (MVs,
réplicas `_CL`, clusters, tabla de auditoría) antes de soltar las tablas base.
Si se modifica alguno de los scripts de `ALUMNO/`, hay que regenerarlo
concatenándolos en ese mismo orden.

## Decisiones de organización (qué cambió respecto a ET2)

- **Dos mains por usuario** en vez de uno: en ET2 `main.sql` era de ALUMNO y
  los pasos de SYS (`TableSpaces.sql` + `Privilegues.sql`) había que lanzarlos
  a mano antes, solo comentados en la cabecera. Ahora `Main_SYS.sql` los
  encadena y falla pronto si no se ha hecho el paso de administración.
- **`ALTER SYSTEM` fuera de `Alters.sql`**: en ET2, `Alters.sql` se lanzaba
  como ALUMNO pero contiene `ALTER SYSTEM`, que ALUMNO no puede ejecutar.
  En ET3 eso vive en `SYS/ConfiguracionSistema.sql`; `ALUMNO/Alters.sql`
  solo renombra restricciones de su propio esquema.
- **`Script_sql.sql` (ET2) no se copia**: era un ayudante para renombrar PKs
  `SYS_C%`, función que ya cubre `Alters.sql`. Queda en ET2 como utilidad.
- **Lo de P3 va después de `Inserts.sql`** y en scripts propios por acción,
  para poder medir antes/después de cada estructura (fichas) sin rehacer el
  esquema base de ET2.
- **`Pruebas.sql` y `erase.sql` nunca los lanza un Main**: el enunciado P3
  quiere las pruebas que tocan datos en script separado, con restauración
  de datos y MVs refrescadas (ver cabecera de `Pruebas.sql`).

## Nota para la entrega final (P3)

El ZIP de entrega lleva **un único** `P3_BDII5_BUS.sql` (sin contraseñas ni
administración de usuarios). Estos init-scripts son la herramienta interna
de trabajo del grupo: para montar el `.sql` entregable se concatenan, en
este mismo orden y como ALUMNO, los scripts de `ALUMNO/` (empezando por
`BUS.sql`), dejando fuera `SYS/` completo.
