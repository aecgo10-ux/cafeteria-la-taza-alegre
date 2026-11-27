# Diagrama entidad-relación

Base de datos: `cafeteria_taza_alegre` (MySQL 8 / MariaDB 10.6+). Versión en imagen: [`diagrama_er.png`](diagrama_er.png) · [`diagrama_er.svg`](diagrama_er.svg). El código Mermaid de abajo lo dibuja GitHub directamente.

![Diagrama ER](diagrama_er.png)

```mermaid
erDiagram
    CATEGORIA ||--o{ PRODUCTO : "agrupa"
    PRODUCTO  ||--o{ DETALLE_ORDEN : "se vende en"
    ORDEN     ||--|{ DETALLE_ORDEN : "contiene (1..N)"
    ORDEN     ||--o| PAGO : "se paga con (0..1)"

    CATEGORIA {
        INT_UNSIGNED id_categoria PK
        VARCHAR_60 nombre UK "obligatorio"
        TINYINT activa "1 activa / 0 desactivada"
        DATETIME creada_en
    }
    PRODUCTO {
        INT_UNSIGNED id_producto PK
        INT_UNSIGNED id_categoria FK
        VARCHAR_80 nombre UK
        VARCHAR_200 descripcion
        DECIMAL_10_2 precio "precio vigente >= 0"
        TINYINT disponible "1 se ofrece / 0 desactivado"
        DATETIME creado_en
        DATETIME actualizado_en
    }
    ORDEN {
        INT_UNSIGNED id_orden PK "número de orden"
        DATETIME fecha_hora "fecha de confirmación"
        ENUM modalidad "LOCAL | LLEVAR"
        SMALLINT mesa "obligatoria si LOCAL, NULL si LLEVAR"
        ENUM estado "RECIBIDA > EN_PREPARACION > LISTA > ENTREGADA | CANCELADA"
        TINYINT pagada "lo marca el trigger de PAGO"
        DATETIME actualizada_en
    }
    DETALLE_ORDEN {
        INT_UNSIGNED id_orden PK,FK
        INT_UNSIGNED id_producto PK,FK
        VARCHAR_80 nombre_producto "foto al confirmar"
        DECIMAL_10_2 precio_unitario "precio acordado"
        SMALLINT cantidad "> 0"
    }
    PAGO {
        INT_UNSIGNED id_pago PK
        INT_UNSIGNED id_orden FK,UK "un solo pago por orden"
        DATETIME fecha_hora
        DECIMAL_10_2 importe "= total de la orden"
        ENUM metodo "EFECTIVO | TARJETA | TRANSFERENCIA"
    }
```

## Cardinalidades

| Relación | Cardinalidad | Cómo se implementa |
|---|---|---|
| CATEGORIA – PRODUCTO | 1 : 0..N | `producto.id_categoria` FK `ON DELETE RESTRICT` |
| ORDEN – PRODUCTO | N : M | Entidad asociativa `detalle_orden`, PK compuesta `(id_orden, id_producto)` |
| ORDEN – DETALLE_ORDEN | 1 : 1..N | FK `RESTRICT`. El mínimo de 1 lo garantiza `sp_orden_crear`/`sp_orden_actualizar`, que insertan encabezado y detalle en una sola transacción |
| ORDEN – PAGO | 1 : 0..1 | FK + `UNIQUE (id_orden)` en `pago` |

## Decisiones de diseño y cómo se evita la redundancia

- **3FN.** Cada dato se guarda en un solo lugar: el nombre de la categoría solo en `categoria`; el precio vigente solo en `producto`; los datos del pago solo en `pago`.
- **El total de la orden no se almacena.** Se calcula con `fn_total_orden` a partir de `detalle_orden`. Así no hay forma de que el total y los renglones se contradigan.
- **Redundancia controlada en `detalle_orden`.** `nombre_producto` y `precio_unitario` copian el catálogo *al confirmar*. Es intencional: el requisito pide que un cambio posterior en el catálogo no altere órdenes anteriores (historial inmutable). No es una duplicación accidental; es un dato distinto (el precio *acordado*, no el *vigente*).
- **`orden.pagada`** es un indicador derivado de la existencia del pago, que se mantiene solo con el trigger `trg_pago_ai` (lo pide el requisito 6.5). Ningún usuario puede cambiarlo a mano: `trg_orden_bu` lo bloquea y la cuenta de aplicación no tiene permiso `UPDATE` sobre la tabla.
- **Bajas lógicas.** Categorías y productos se *desactivan* (`activa`, `disponible`) en lugar de borrarse; todas las FK son `RESTRICT`, así que no puede quedar un detalle sin orden ni un pago sin orden, y el historial nunca se pierde.
- **Restricciones `CHECK`.** Precio ≥ 0, cantidad > 0, importe > 0, mesa coherente con la modalidad y `ENTREGADA ⇒ pagada = 1`.
