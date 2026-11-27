# Cafetería La Taza Alegre · Sistema de pedidos y ventas

Programa de consola (CLI) en **Python** con programación orientada a objetos y base de datos **MySQL 8** (compatible con MariaDB 10.6+). Permite al personal mantener el catálogo, tomar órdenes, avanzar su estado, registrar pagos y consultar informes de ventas.

| Entregable | Ubicación |
|---|---|
| Scripts de base de datos (esquema, vistas, funciones, procedimientos, triggers, usuario, datos) | [`sql/`](sql/) |
| Diagrama entidad-relación y decisiones de diseño | [`docs/diagrama_er.md`](docs/diagrama_er.md) · [PNG](docs/diagrama_er.png) |
| Programa CRUD con menú | [`app/`](app/) |
| Matriz de pruebas P01–P22 con resultados | [`docs/MATRIZ_PRUEBAS.md`](docs/MATRIZ_PRUEBAS.md) |
| Evidencias (salida de consola) | [`docs/evidencias/`](docs/evidencias/) |
| Ejecutor automático de pruebas | [`pruebas/ejecutar_pruebas.py`](pruebas/ejecutar_pruebas.py) |

---

## 1. Estructura del repositorio

```
.
├── README.md
├── requirements.txt          dependencia: mysql-connector-python
├── config.example.ini        plantilla de conexión (sin contraseña)
├── sql/
│   ├── 01_esquema.sql        base, tablas, PK, FK, UNIQUE, CHECK, índices
│   ├── 02_funciones_vistas.sql
│   ├── 03_procedimientos.sql
│   ├── 04_triggers.sql
│   ├── 05_usuario_app.sql    cuenta de aplicación con privilegios mínimos
│   ├── 06_datos_ejemplo.sql  datos ficticios de demostración
│   └── 07_verificacion.sql   consultas de verificación (solo lectura)
├── app/
│   ├── main.py               menú CLI (clase AppCafeteria)
│   ├── servicios.py          lógica de negocio: usa SP, vistas y funciones
│   ├── modelos.py            entidades (Categoria, Producto, Orden, ItemOrden) y validación
│   ├── db.py                 conexión y ejecución parametrizada; traducción de errores
│   └── config.py             lectura segura de la configuración
├── pruebas/ejecutar_pruebas.py
└── docs/
```

Arquitectura en capas: **`main.py` (presentación) → `servicios.py` (negocio) → `db.py` (acceso a datos) → MySQL**. Las escrituras se hacen solo con procedimientos almacenados y las lecturas con vistas y funciones.

---

## 2. Requisitos

- MySQL Server 8.0.16 o superior (o MariaDB 10.6+) y MySQL Workbench (u otro cliente).
- Python 3.10 o superior.
- `pip install -r requirements.txt`

---

## 3. Preparar la base de datos (cuenta administradora, una sola vez)

La creación de la base se hace con una cuenta administradora (por ejemplo `root`) **solo durante la preparación**. El programa nunca usa esa cuenta.

En MySQL Workbench, abra cada archivo (*File → Open SQL Script*) y ejecútelo completo (rayo ⚡) **en este orden**:

1. `sql/01_esquema.sql` — crea `cafeteria_taza_alegre` y sus tablas (borra la base si ya existía).
2. `sql/02_funciones_vistas.sql`
3. `sql/03_procedimientos.sql`
4. `sql/04_triggers.sql`
5. `sql/05_usuario_app.sql` — **antes de ejecutarlo**, reemplace `<ESCRIBA_AQUI_UNA_CONTRASENA>` por una contraseña de prueba propia. No guarde el archivo con la contraseña (o guárdelo como `*.local.sql`, que está en `.gitignore`).
6. `sql/06_datos_ejemplo.sql` — al final muestra los ingresos de ejemplo (442.00 / 263.00 / 62.00 / 767.00 / 0.00).
7. *(Opcional)* `sql/07_verificacion.sql` — lista los objetos creados y compara funciones contra cálculos manuales.

Desde la línea de comandos es equivalente:

```bash
mysql -u root -p < sql/01_esquema.sql
mysql -u root -p < sql/02_funciones_vistas.sql
mysql -u root -p < sql/03_procedimientos.sql
mysql -u root -p < sql/04_triggers.sql
mysql -u root -p < sql/05_usuario_app.local.sql   # copia con su contraseña
mysql -u root -p < sql/06_datos_ejemplo.sql
```

---

## 4. Configurar y ejecutar el programa

```bash
pip install -r requirements.txt
copy config.example.ini config.ini        # Windows  (cp en Linux/macOS) — opcional
python app/main.py
```

La contraseña de `cafeteria_app` **no se guarda en ningún archivo del repositorio**. El programa la toma de la variable de entorno `CAFE_DB_PASSWORD` o la pide al iniciar (no se muestra en pantalla):

```powershell
# Windows PowerShell (solo para la sesión actual)
$env:CAFE_DB_PASSWORD = "su_contraseña_de_prueba"
python app/main.py
```

Variables opcionales: `CAFE_DB_HOST`, `CAFE_DB_PORT`, `CAFE_DB_USER`, `CAFE_DB_NAME`. Si alguien configura `root` como usuario, el programa se niega a conectar.

### Uso del menú

```
MENÚ PRINCIPAL
 1. Categorías                    listar, registrar, buscar, modificar, desactivar/reactivar
 2. Productos (catálogo)          catálogo, disponibles, buscar, registrar, modificar, desactivar
 3. Crear orden                   modalidad + mesa, agregar/quitar productos, revisar total, confirmar
 4. Consultar / buscar órdenes    detalle, pendientes, por número, fecha, estado o modalidad
 5. Corregir orden                solo mientras está RECIBIDA y sin pago
 6. Actualizar estado             RECIBIDA → EN_PREPARACION → LISTA → ENTREGADA (o CANCELADA)
 7. Registrar pago                importe (propone el total) y método
 8. Informes                      ingresos por día / intervalo, más vendidos, total de una orden
 0. Salir
```

**Flujo de demostración** (resultado real en [`docs/evidencias/demo_flujo_completo.txt`](docs/evidencias/demo_flujo_completo.txt)):
`2 → 2` ver catálogo · `3` crear orden LOCAL mesa 3 con 2 Café americano, 1 Concha y 1 Frappé (total 154.00) · `6` pasar a EN_PREPARACION y LISTA · `6` intentar ENTREGADA → *falta registrar el pago* · `7` pagar 154.00 · `6` ENTREGADA · `4 → 1` ver detalle · `8 → 1/2/3` ingresos y productos vendidos.

---

## 5. Supuestos y decisiones

1. **Confirmar = registrar.** La orden se arma en memoria (el empleado agrega/quita productos y ve el total estimado) y al confirmar se guarda en estado `RECIBIDA`. En ese momento se copia el precio vigente a `detalle_orden.precio_unitario`.
2. **Corrección de órdenes.** Solo en `RECIBIDA` y sin pago. Los productos que ya estaban conservan su precio acordado; los productos nuevos toman el precio vigente.
3. **Un producto por renglón.** Si se agrega dos veces el mismo producto, se suman las cantidades.
4. **Pago en cualquier momento antes de entregar.** Puede pagarse al pedir o al final, pero `ENTREGADA` exige pago. El importe debe ser exactamente el total (no se registran cambios ni propinas).
5. **Cancelación.** Se añadió el estado `CANCELADA`, solo desde `RECIBIDA` y sin pago; la orden no se borra.
6. **Desactivar en lugar de borrar.** Categorías y productos no se eliminan físicamente. Desactivar una **categoría** impide vender todos sus productos en órdenes nuevas, aunque cada producto conserve su propia disponibilidad; no se permite registrar productos nuevos en una categoría desactivada. El historial queda intacto (P19).
7. **Fechas de informes.** Los ingresos y los *productos vendidos* se fechan por la **fecha del pago**; un producto cuenta como vendido cuando su orden está pagada.
8. **Precios en moneda local** con dos decimales; las cantidades son enteras (1–65535).
9. **Mesa** es un entero positivo; no hay catálogo de mesas.
10. **Zona horaria** la del servidor MySQL.

---

## 6. Objetos de base de datos obligatorios

### 6.1 Cuenta de aplicación `cafeteria_app`@`localhost`

| Puede | No puede |
|---|---|
| `SELECT` en las 7 vistas `vw_*` | Leer o modificar las tablas base (`SELECT/INSERT/UPDATE/DELETE` sobre `orden`, `pago`, …) |
| `EXECUTE` en procedimientos y funciones de `cafeteria_taza_alegre` | Ver otras bases (`mysql`, `sys`, …) ni conectarse a ellas |
| | `CREATE USER`, `GRANT`, `DROP`, `CREATE DATABASE` ni ningún privilegio global |

Como vistas y procedimientos son `SQL SECURITY DEFINER`, la aplicación solo puede cambiar datos **a través de las reglas** de los procedimientos. Evidencia: P02 en la matriz.

### 6.2 Vistas (las consume el programa)

| Vista | Uso en el programa |
|---|---|
| `vw_categorias` | listado y búsqueda de categorías |
| `vw_catalogo` | catálogo, productos vendibles y búsqueda |
| `vw_orden_resumen` | encabezado de la orden con total, estado de cobro y pago; búsquedas |
| `vw_orden_detalle` | detalle legible: productos, cantidades, precios aplicados, subtotales, total, estado |
| `vw_ordenes_pendientes` | órdenes RECIBIDA / EN_PREPARACION / LISTA |
| `vw_ingresos_diarios` | ingresos por día y por método de pago |
| `vw_productos_vendidos` | resumen de productos vendidos por periodo |

### 6.3 Procedimientos almacenados

| Procedimiento | Tipo | Reglas que protege |
|---|---|---|
| `sp_categoria_insertar` / `sp_categoria_actualizar` / `sp_categoria_cambiar_estado` | alta / modificación | nombre obligatorio y único; baja lógica |
| `sp_producto_insertar` / `sp_producto_actualizar` / `sp_producto_cambiar_disponibilidad` | alta / modificación | datos obligatorios, precio ≥ 0, categoría existente y activa, nombre único |
| `sp_orden_crear` | alta (transacción) | modalidad/mesa, ≥ 1 producto, cantidades > 0, productos existentes y disponibles; copia el precio vigente |
| `sp_orden_actualizar` | modificación (transacción) | solo `RECIBIDA` y sin pago; conserva precios acordados |
| `sp_orden_cambiar_estado` | modificación | flujo sin saltos; `ENTREGADA` exige pago; `CANCELADA` solo desde `RECIBIDA` |
| `sp_pago_registrar` | alta (transacción) | orden existente, no cancelada, sin pago previo, importe = total, método válido |

Todos comunican errores con `SIGNAL SQLSTATE '45000'` y un mensaje en español; las transacciones se revierten con `ROLLBACK` + `RESIGNAL`, así el programa **nunca informa éxito si la operación falló**.

### 6.4 Funciones almacenadas

| Función | Devuelve | Dónde se usa |
|---|---|---|
| `fn_total_orden(id_orden)` | total desde los precios acordados (0.00 si no hay renglones, NULL si no existe) | vistas de órdenes, `sp_pago_registrar`, trigger de pago, menú *Total de una orden* |
| `fn_ingresos_periodo(desde, hasta)` | suma de pagos, 0.00 si no hay | informe por intervalo |
| `fn_ingresos_dia(fecha)` | ingresos de un día | informe diario |

### 6.5 Triggers

| Trigger | Evento | Qué hace / modifica | Cómo se probó |
|---|---|---|---|
| `trg_pago_bi` | BEFORE INSERT `pago` | rechaza pago a orden inexistente, cancelada, ya pagada o con importe ≠ total | P15, P20 |
| **`trg_pago_ai`** | AFTER INSERT `pago` | **marca `orden.pagada = 1`**. Ocurre en la misma sentencia/transacción que el INSERT: si el pago falla, la marca no se aplica | P14, P15, P20 |
| `trg_pago_bu` / `trg_pago_bd` | BEFORE UPDATE/DELETE `pago` | los pagos son historial: no se modifican ni eliminan | revisión con `07_verificacion.sql` |
| `trg_orden_bi` | BEFORE INSERT `orden` | toda orden nace `RECIBIDA` y sin pagar | datos de ejemplo |
| `trg_orden_bu` | BEFORE UPDATE `orden` | protege el flujo de estados, `ENTREGADA ⇒ pagada`, la marca `pagada` (solo la cambia `trg_pago_ai`) y bloquea modalidad/mesa fuera de `RECIBIDA` | P12, P16 |
| `trg_detalle_bi/bu/bd` | BEFORE INSERT/UPDATE/DELETE `detalle_orden` | bloquea productos y cantidades fuera de `RECIBIDA` o con pago; impide cambiar el precio acordado | P13 |

---

## 7. Seguridad y consistencia

- **Consultas parametrizadas**: todo valor del usuario viaja como parámetro (`%s` / `callproc`). Los filtros de búsqueda usan columnas fijas; solo los valores son parámetros (P21).
- **Validación en dos capas**: el programa valida antes de enviar (tipos, obligatorios, negativos) y la base vuelve a validar en procedimientos, triggers y `CHECK`.
- **Transacciones**: crear/corregir una orden y registrar un pago son atómicos; un error deja la base como estaba (P20).
- **Sin secretos en el repositorio**: `config.ini` y `*.local.sql` están en `.gitignore`; la contraseña llega por variable de entorno o se escribe al iniciar. Las evidencias ocultan hashes.
- **Separación de cuentas**: `root` solo prepara la base; la aplicación usa `cafeteria_app`.

---

## 8. Pruebas

Con la base recién preparada (scripts 01–06):

```bash
set CAFE_DB_PASSWORD=su_contraseña_de_prueba     # Windows cmd  (export en Linux/macOS)
python pruebas/ejecutar_pruebas.py
```

El script ejecuta P01–P22 con la cuenta de aplicación, imprime cada resultado y guarda la salida en `docs/evidencias/salida_pruebas.txt`. Resultado: **22/22 aprobadas**. Detalle en [`docs/MATRIZ_PRUEBAS.md`](docs/MATRIZ_PRUEBAS.md).

> Las evidencias incluidas se generaron con MariaDB 10.11 y Python 3.13. Los scripts usan solo sintaxis común a MySQL 8 y MariaDB (CHECK, JSON_TABLE, SIGNAL, triggers múltiples por evento).
