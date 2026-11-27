# Matriz de pruebas · Cafetería La Taza Alegre

Pruebas ejecutadas automáticamente con [`pruebas/ejecutar_pruebas.py`](../pruebas/ejecutar_pruebas.py) usando **la cuenta de aplicación `cafeteria_app`** (nunca root). La salida completa está en [`evidencias/salida_pruebas.txt`](evidencias/salida_pruebas.txt) y la demostración del flujo completo en [`evidencias/demo_flujo_completo.txt`](evidencias/demo_flujo_completo.txt). Las contraseñas y hashes se ocultan (`***`).

Datos de partida: scripts `sql/01` a `sql/06` recién ejecutados. Las pruebas P07 en adelante crean órdenes con la fecha del día de ejecución.

| ID | Escenario y pasos | Resultado esperado | Resultado obtenido / evidencia | Estado |
|---|---|---|---|---|
| P01 | Iniciar el programa con la configuración entregada. | Conecta con el usuario de aplicación y muestra el menú. | `main.py` muestra «Conectado como cafeteria_app@localhost» y el menú principal. | **Aprobada** |
| P02 | Revisar permisos e intentar acceso a otra base / acción administrativa. | Proyecto accesible; lo ajeno y lo administrativo, denegado. No se usa root. | Solo `EXECUTE` y `SELECT` sobre 7 vistas. Denegados: `mysql.user`, tabla base `producto`, `UPDATE orden`, `CREATE USER`, `DROP DATABASE`, `CREATE DATABASE`, conexión a la base `mysql`. `config.py` rechaza el usuario root. | **Aprobada** |
| P03 | Registrar una categoría y consultarla. | Se guarda una sola vez y se localiza. | `sp_categoria_insertar` crea «Postres»; la búsqueda la devuelve una vez; un segundo alta con el mismo nombre se rechaza. | **Aprobada** |
| P04 | Registrar producto y modificar su precio. | Se refleja el cambio sin duplicar. | `sp_producto_insertar` (42.00) → `sp_producto_actualizar` (45.50); 1 solo registro. | **Aprobada** |
| P05 | Producto sin dato obligatorio o con precio negativo. | Rechazo con mensaje comprensible; nada se guarda. | Mensajes: nombre obligatorio, descripción obligatoria, precio negativo, categoría inexistente (también llamando al SP directo). Conteo 15/15. | **Aprobada** |
| P06 | Desactivar producto; consultar catálogo y orden histórica. | No se ofrece en órdenes nuevas; el historial conserva precio. | Smoothie (id 14) desactivado: no aparece como vendible y una orden nueva se rechaza; la orden #3 conserva «Smoothie de mango x1 a 58.00», total 237.00. | **Aprobada** |
| P07 | Orden LOCAL con mesa y dos productos. | Registra modalidad, mesa, productos, precios y total. | Orden LOCAL mesa 6: Capuchino 2×48 + Cuernito 3×28 = **180.00**. | **Aprobada** |
| P08 | Orden para llevar sin mesa. | Se guarda sin exigir mesa. | Orden LLEVAR, mesa NULL, total 18.00. | **Aprobada** |
| P09 | LOCAL sin mesa, orden sin productos, cantidad 0/negativa. | Rechazo explicando la regla. | Cada caso devuelve su mensaje (Python y SP directo); órdenes antes/después iguales. | **Aprobada** |
| P10 | Cambiar precio tras confirmar una orden. | Catálogo nuevo precio; orden conserva el original. | Capuchino 48.00 → 52.00 en catálogo; la orden sigue a 48.00 y total 180.00. | **Aprobada** |
| P11 | Consultar el detalle de una orden desde el programa. | Datos desde la vista con productos, cantidades, precios, total, estado, modalidad. | Opción «Ver detalle» lee `vw_orden_resumen` y `vw_orden_detalle`. | **Aprobada** |
| P12 | Avanzar estados paso a paso e intentar saltos. | Secuencia válida funciona; salto inválido rechazado. | RECIBIDA→ENTREGADA y RECIBIDA→LISTA rechazados; retroceso rechazado; flujo completo hasta ENTREGADA OK. | **Aprobada** |
| P13 | Modificar productos de una orden en preparación. | Se bloquea e informa. | «La orden ya está en estado EN_PREPARACION y no se puede editar…». Detalle sin cambios. Control: una orden RECIBIDA sí se corrige. | **Aprobada** |
| P14 | Registrar el pago exacto. | Un solo pago y el trigger marca la orden pagada. | `sp_pago_registrar` → `trg_pago_ai` pone `pagada=1` («PAGADA»). | **Aprobada** |
| P15 | Pagar orden inexistente, importe distinto o segundo pago. | Todos rechazados; sin duplicados ni orden falsamente pagada. | Tres rechazos con mensaje; la orden 7 sigue «PENDIENTE DE COBRO»; la orden pagada tiene 1 pago. | **Aprobada** |
| P16 | Entregar una orden sin pago. | Se impide e informa que falta el pago. | «No se puede entregar la orden: falta registrar el pago.» Estado sigue LISTA. | **Aprobada** |
| P17 | Comparar funciones con cálculo manual. | Totales exactos, también 0 sin pagos. | 24/11 = 442.00, 25/11 = 263.00, 26/11 = 62.00, 23/11 = 0.00, periodo = 767.00, enero = 0.00; `fn_total_orden` coincide. | **Aprobada** |
| P18 | Pendientes, ingresos por intervalo y productos vendidos desde el menú. | Resultados correctos desde las vistas. | `vw_ordenes_pendientes`, `vw_ingresos_diarios` + `fn_ingresos_periodo` (767.00), `vw_productos_vendidos` (Café americano 5 piezas). | **Aprobada** |
| P19 | Desactivar categoría con ventas históricas. | Historial intacto, sin relaciones inválidas, según la decisión documentada. | «Temporada» queda `activa=0` (no se borra). Sus productos no se pueden vender; la orden #5 conserva Ponche y Rosca, total 102.00. | **Aprobada** |
| P20 | Forzar error al registrar orden de varios productos o un pago. | Sin datos parciales; el programa informa el fallo. | Orden con 3.er producto inexistente y con producto desactivado: `ROLLBACK` completo (11/11 órdenes). Pago inválido: ingresos y `pagada` sin cambio. | **Aprobada** |
| P21 | Texto con comillas o caracteres raros. | No altera la consulta. | `x' OR '1'='1` devuelve 0 resultados; se guarda literalmente `Café "Especial" O'Hara; DROP TABLE orden;--`; tablas intactas. | **Aprobada** |
| P22 | Salir y volver a iniciar el programa. | Los datos persisten. | Alta en una ejecución; en un proceso nuevo se consultan la categoría y la orden creadas. | **Aprobada** |

**Resultado: 22/22 aprobadas.** Las obligatorias P01–P02 y P11–P18 están aprobadas.

## Evidencia detallada por prueba

### P01 — Aprobada

```text
========================================================================
   CAFETERÍA LA TAZA ALEGRE · Sistema de pedidos y ventas
```

### P02 — Aprobada

```text
CURRENT_USER() = cafeteria_app@localhost
  GRANT USAGE ON *.* TO `cafeteria_app`@`localhost` IDENTIFIED BY PASSWORD '***'
  GRANT EXECUTE ON `cafeteria_taza_alegre`.* TO `cafeteria_app`@`localhost`
  GRANT SELECT ON `cafeteria_taza_alegre`.`vw_orden_resumen` TO `cafeteria_app`@`localhost`
  GRANT SELECT ON `cafeteria_taza_alegre`.`vw_orden_detalle` TO `cafeteria_app`@`localhost`
  GRANT SELECT ON `cafeteria_taza_alegre`.`vw_ordenes_pendientes` TO `cafeteria_app`@`localhost`
  GRANT SELECT ON `cafeteria_taza_alegre`.`vw_ingresos_diarios` TO `cafeteria_app`@`localhost`
  GRANT SELECT ON `cafeteria_taza_alegre`.`vw_categorias` TO `cafeteria_app`@`localhost`
  GRANT SELECT ON `cafeteria_taza_alegre`.`vw_productos_vendidos` TO `cafeteria_app`@`localhost`
  GRANT SELECT ON `cafeteria_taza_alegre`.`vw_catalogo` TO `cafeteria_app`@`localhost`
  Leer otra base (mysql.user): DENEGADO -> La cuenta de la aplicación no tiene permiso para esa operación.
  Leer tabla base sin vista (producto): DENEGADO -> La cuenta de la aplicación no tiene permiso para esa operación.
  Modificar tabla base directamente: DENEGADO -> La cuenta de la aplicación no tiene permiso para esa operación.
  Acción administrativa (CREATE USER): DENEGADO -> La cuenta de la aplicación no tiene privilegios administrativos.
  Acción administrativa (DROP DATABASE): DENEGADO -> La cuenta de la aplicación no tiene acceso a esa base de datos.
  Crear otra base: DENEGADO -> La cuenta de la aplicación no tiene acceso a esa base de datos.
  Conexión a base 'mysql': DENEGADA -> Access denied for user 'cafeteria_app'@'localhost' to database 'mysql'
  Acceso al proyecto (vw_catalogo): OK
```

### P03 — Aprobada

```text
sp_categoria_insertar -> id 6; búsqueda: [{'id_categoria': 6, 'nombre': 'Postres', 'activa': 1, 'total_productos': 0, 'productos_disponibles': Decimal('0')}]
  Segundo intento con el mismo nombre: Ya existe una categoría con ese nombre.
```

### P04 — Aprobada

```text
sp_producto_insertar -> id 15, precio 42.00; sp_producto_actualizar -> precio 45.50; registros con ese nombre: 1
```

### P05 — Aprobada

```text
  sin nombre: El nombre del producto es obligatorio.
  sin descripción: La descripción del producto es obligatoria.
  precio negativo: El precio no puede ser negativo.
  categoría inexistente: La categoría indicada no existe.
  precio negativo directo al SP: El precio no puede ser negativo.
  Productos antes/después: 15/15
```

### P06 — Aprobada

```text
  Producto 14 disponible=0; en lista vendible: False
  Intento de orden nueva: El producto "Smoothie de mango" está desactivado y no puede agregarse a una orden.
  Orden histórica #3 conserva: Smoothie de mango x1 a 58.00; total orden 3 = 237.00
```

### P07 — Aprobada

```text
  Orden #9: LOCAL mesa 6 estado RECIBIDA
  Capuchino x2 @ 48.00 = 96.00
  Cuernito x3 @ 28.00 = 84.00
  Total = 180.00 (esperado 180.00)
```

### P08 — Aprobada

```text
  Orden #10: modalidad LLEVAR, mesa None, total 18.00
```

### P09 — Aprobada

```text
  LOCAL sin mesa (Python): Para consumir en el local se debe indicar un número de mesa válido.
  LOCAL sin mesa (SP directo): Para consumir en el local se debe indicar un número de mesa válido.
  Sin productos (SP directo): La orden debe incluir al menos un producto.
  Cantidad cero (SP directo): La cantidad de cada producto debe ser un número entero mayor que cero.
  Cantidad negativa (SP directo): La cantidad de cada producto debe ser un número entero mayor que cero.
  Cantidad negativa (Python): La cantidad de cada producto debe ser mayor que cero.
  Órdenes antes/después: 10/10
```

### P10 — Aprobada

```text
  Catálogo Capuchino: 48.00 -> 52.00
  Orden #9 conserva Capuchino a 48.00; total 180.00 -> 180.00
```

### P11 — Aprobada

```text
  Fuente: SELECT * FROM vw_orden_resumen / vw_orden_detalle WHERE id_orden = %s

  ORDEN #9   Fecha: 2026-11-27 09:17:58   Modalidad: LOCAL   Mesa: 6
  Estado: RECIBIDA   Cobro: PENDIENTE DE COBRO
  Producto  | Cant. | Precio aplicado | Subtotal
  ----------+-------+-----------------+---------
  Capuchino | 2     | 48.00           | 96.00   
  Cuernito  | 3     | 28.00           | 84.00   
  TOTAL: 180.00
  Pago: PENDIENTE DE COBRO
```

### P12 — Aprobada

```text
  Salto RECIBIDA -> ENTREGADA: Cambio no permitido: de RECIBIDA solo se puede pasar a EN_PREPARACION.
  Salto RECIBIDA -> LISTA: Cambio no permitido: de RECIBIDA solo se puede pasar a EN_PREPARACION.
  RECIBIDA -> EN_PREPARACION: OK
  Retroceso EN_PREPARACION -> RECIBIDA: Cambio no permitido: de EN_PREPARACION solo se puede pasar a LISTA.
  EN_PREPARACION -> LISTA: OK
  Pago registrado 30.00
  LISTA -> ENTREGADA: OK
  Después de ENTREGADA -> LISTA: La orden está ENTREGADA y ya no puede cambiar de estado.
```

### P13 — Aprobada

```text
  Orden #9 EN_PREPARACION, intento de cambiar cantidades: La orden ya está en estado EN_PREPARACION y no se puede editar; solo se corrigen órdenes RECIBIDAS.
  Detalle sin cambios: Capuchino x2, Cuernito x3
  (Control) Orden #10 RECIBIDA sí se corrigió: total ahora 58.00
```

### P14 — Aprobada

```text
  Orden #9: cobro antes 'PENDIENTE DE COBRO' -> sp_pago_registrar -> pago #8
  trg_pago_ai marcó: pagada=1 ('PAGADA'), importe 180.00 TARJETA
```

### P15 — Aprobada

```text
  Orden inexistente: No se puede pagar: la orden indicada no existe.
  Importe distinto (orden 7 total 60.00, paga 50.00): El importe (50.00) no coincide con el total de la orden (60.00).
  Segundo pago a la orden #9: La orden ya tiene un pago registrado; no se admite un segundo pago.
  Orden 7 sigue: PENDIENTE DE COBRO; pagos de la orden #9: 1
```

### P16 — Aprobada

```text
  Orden #10 LISTA sin pago -> ENTREGADA: No se puede entregar la orden: falta registrar el pago.
  Estado final: LISTA
```

### P17 — Aprobada

```text
  fn_ingresos_dia(2026-11-24) = 442.00  (manual 442.00)
  fn_ingresos_dia(2026-11-25) = 263.00  (manual 263.00)
  fn_ingresos_dia(2026-11-26) = 62.00  (manual 62.00)
  fn_ingresos_dia(2026-11-23) = 0.00  (manual 0.00)
  fn_ingresos_periodo(2026-11-24, 2026-11-26) = 767.00  (manual 92+113+237+161+102+62 = 767.00)
  fn_ingresos_periodo(2026-01-01, 2026-01-31) = 0.00  (sin pagos)
  fn_total_orden(1) = 92.00  (manual 92.00)
  fn_total_orden(3) = 237.00  (manual 237.00)
  fn_total_orden(9) = 180.00  (manual 180.00)
  fn_ingresos_dia(hoy 2026-11-27) = 210.00  (pagos de prueba de hoy: 30.00 + 180.00 = 210.00)
```

### P18 — Aprobada

```text
  vw_ordenes_pendientes:
  #  | Fecha               | Modalidad | Mesa | Estado         | Cobro              | Piezas | Total 
  ---+---------------------+-----------+------+----------------+--------------------+--------+-------
  6  | 2026-11-26 17:45:00 | LOCAL     | 2    | LISTA          | PAGADA             | 2      | 62.00 
  7  | 2026-11-26 18:10:00 | LLEVAR    | -    | RECIBIDA       | PENDIENTE DE COBRO | 2      | 60.00 
  8  | 2026-11-26 18:20:00 | LOCAL     | 4    | EN_PREPARACION | PENDIENTE DE COBRO | 2      | 110.00
  9  | 2026-11-27 09:17:58 | LOCAL     | 6    | EN_PREPARACION | PAGADA             | 5      | 180.00
  10 | 2026-11-27 09:17:58 | LLEVAR    | -    | LISTA          | PENDIENTE DE COBRO | 3      | 58.00 
  vw_ingresos_diarios + fn_ingresos_periodo:
  Fecha      | Pagos | Efectivo | Tarjeta | Transferencia | Total 
  -----------+-------+----------+---------+---------------+-------
  2026-11-24 | 3     | 92.00    | 113.00  | 237.00        | 442.00
  2026-11-25 | 2     | 161.00   | 102.00  | 0.00          | 263.00
  2026-11-26 | 1     | 62.00    | 0.00    | 0.00          | 62.00 
  TOTAL DEL PERIODO 2026-11-24 a 2026-11-26: 767.00
  vw_productos_vendidos:
  ID | Producto                  | Cantidad vendida | Importe
  ---+---------------------------+------------------+--------
  1  | Café americano            | 5                | 175.00 
  6  | Frappé de moka            | 2                | 124.00 
  13 | Rosca (rebanada)          | 2                | 64.00  
  9  | Cuernito                  | 2                | 56.00  
  8  | Pan dulce (concha)        | 2                | 44.00  
  10 | Sándwich de jamón y queso | 1                | 65.00  
  14 | Smoothie de mango         | 1                | 58.00  
  11 | Bagel con queso crema     | 1                | 55.00  
  2  | Capuchino                 | 1                | 48.00  
  3  | Té chai                   | 1                | 40.00  
  12 | Ponche navideño           | 1                | 38.00  
```

### P19 — Aprobada

```text
  Categoría 5 'Temporada' activa=0 (no se borra; 2 productos siguen ligados)
  Orden nueva con Ponche: El producto "Ponche navideño" está desactivado y no puede agregarse a una orden.
  Orden histórica #5 intacta: Ponche navideño x1, Rosca (rebanada) x2; total 102.00
```

### P20 — Aprobada

```text
  Orden con 3 productos, el 3º inexistente: El producto con id 424242 no existe.
  Orden con 2 productos, el 2º desactivado: El producto "Smoothie de mango" está desactivado y no puede agregarse a una orden.
  Pago con importe inválido: El importe (60.01) no coincide con el total de la orden (60.00).
  Órdenes antes/después: 11/11; ingresos de hoy antes/después: 210.00/210.00; orden 7 pagada=0
```

### P21 — Aprobada

```text
  Búsqueda producto "x' OR '1'='1": 0 resultados (no devuelve todo el catálogo)
  Búsqueda categoría "'; DROP TABLE producto; --": 0 resultados
  Categoría guardada literalmente: 'Café "Especial" O\'Hara; DROP TABLE orden;--'
  Tablas intactas: el catálogo sigue con 15 productos
```

### P22 — Aprobada

```text
  1ª ejecución: alta de categoría 'Prueba persistencia' y salida (0).
  2ª ejecución (nuevo proceso): búsqueda de la categoría y de la orden #9:
    8  | Prueba persistencia | 1      | 0         | 0.00       
    9 | 2026-11-27 09:17:58 | LOCAL     | 6    | EN_PREPARACION | PAGADA | 5      | 180.00
```
