-- =====================================================================
-- 06_datos_ejemplo.sql  ·  Datos ficticios de demostración
-- Ejecutar como administrador después de 01-04.
-- Las órdenes pasan por el flujo real; los triggers validan cada paso.
--
-- Totales conocidos (para la prueba P17):
--   24/11/2026: 92.00 + 113.00 + 237.00 = 442.00
--   25/11/2026: 161.00 + 102.00          = 263.00
--   26/11/2026: 62.00                    =  62.00
--   Periodo 24 al 26/11/2026             = 767.00
--   23/11/2026 (sin pagos)               =   0.00
-- =====================================================================
SET NAMES utf8mb4;
USE cafeteria_taza_alegre;

INSERT INTO categoria (id_categoria, nombre) VALUES
 (1, 'Bebidas calientes'),
 (2, 'Bebidas frías'),
 (3, 'Panadería'),
 (4, 'Alimentos'),
 (5, 'Temporada');

INSERT INTO producto (id_producto, id_categoria, nombre, descripcion, precio) VALUES
 ( 1, 1, 'Café americano',            'Café de grano, taza de 12 oz',             35.00),
 ( 2, 1, 'Capuchino',                 'Espresso con leche vaporizada y espuma',   48.00),
 ( 3, 1, 'Té chai',                   'Té negro especiado con leche',             40.00),
 ( 4, 1, 'Chocolate caliente',        'Chocolate de mesa con leche',              45.00),
 ( 5, 2, 'Agua natural 600 ml',       'Botella de agua purificada',               18.00),
 ( 6, 2, 'Frappé de moka',            'Café frío batido con chocolate',           62.00),
 ( 7, 2, 'Limonada',                  'Limonada natural de 16 oz',                30.00),
 ( 8, 3, 'Pan dulce (concha)',        'Concha de vainilla o chocolate',           22.00),
 ( 9, 3, 'Cuernito',                  'Croissant de mantequilla',                 28.00),
 (10, 4, 'Sándwich de jamón y queso', 'Pan de caja, jamón, queso y verduras',     65.00),
 (11, 4, 'Bagel con queso crema',     'Bagel tostado con queso crema',            55.00),
 (12, 5, 'Ponche navideño',           'Ponche caliente de frutas de temporada',   38.00),
 (13, 5, 'Rosca (rebanada)',          'Rebanada de rosca de temporada',           32.00),
 (14, 2, 'Smoothie de mango',         'Smoothie de mango natural',                58.00);

-- ---------------- Día 24/11/2026 ----------------
INSERT INTO orden (id_orden, fecha_hora, modalidad, mesa) VALUES (1, '2026-11-24 08:15:00', 'LOCAL', 3);
INSERT INTO detalle_orden VALUES (1, 1, 'Café americano', 35.00, 2), (1, 8, 'Pan dulce (concha)', 22.00, 1);
INSERT INTO pago (id_orden, fecha_hora, importe, metodo) VALUES (1, '2026-11-24 08:40:00', 92.00, 'EFECTIVO');
UPDATE orden SET estado = 'EN_PREPARACION' WHERE id_orden = 1;
UPDATE orden SET estado = 'LISTA'          WHERE id_orden = 1;
UPDATE orden SET estado = 'ENTREGADA'      WHERE id_orden = 1;

INSERT INTO orden (id_orden, fecha_hora, modalidad, mesa) VALUES (2, '2026-11-24 09:05:00', 'LLEVAR', NULL);
INSERT INTO detalle_orden VALUES (2, 2, 'Capuchino', 48.00, 1), (2, 10, 'Sándwich de jamón y queso', 65.00, 1);
INSERT INTO pago (id_orden, fecha_hora, importe, metodo) VALUES (2, '2026-11-24 09:10:00', 113.00, 'TARJETA');
UPDATE orden SET estado = 'EN_PREPARACION' WHERE id_orden = 2;
UPDATE orden SET estado = 'LISTA'          WHERE id_orden = 2;
UPDATE orden SET estado = 'ENTREGADA'      WHERE id_orden = 2;

INSERT INTO orden (id_orden, fecha_hora, modalidad, mesa) VALUES (3, '2026-11-24 13:30:00', 'LOCAL', 5);
INSERT INTO detalle_orden VALUES (3, 6, 'Frappé de moka', 62.00, 2), (3, 11, 'Bagel con queso crema', 55.00, 1),
                                 (3, 14, 'Smoothie de mango', 58.00, 1);
INSERT INTO pago (id_orden, fecha_hora, importe, metodo) VALUES (3, '2026-11-24 14:05:00', 237.00, 'TRANSFERENCIA');
UPDATE orden SET estado = 'EN_PREPARACION' WHERE id_orden = 3;
UPDATE orden SET estado = 'LISTA'          WHERE id_orden = 3;
UPDATE orden SET estado = 'ENTREGADA'      WHERE id_orden = 3;

-- ---------------- Día 25/11/2026 ----------------
INSERT INTO orden (id_orden, fecha_hora, modalidad, mesa) VALUES (4, '2026-11-25 08:00:00', 'LLEVAR', NULL);
INSERT INTO detalle_orden VALUES (4, 1, 'Café americano', 35.00, 3), (4, 9, 'Cuernito', 28.00, 2);
INSERT INTO pago (id_orden, fecha_hora, importe, metodo) VALUES (4, '2026-11-25 08:03:00', 161.00, 'EFECTIVO');
UPDATE orden SET estado = 'EN_PREPARACION' WHERE id_orden = 4;
UPDATE orden SET estado = 'LISTA'          WHERE id_orden = 4;
UPDATE orden SET estado = 'ENTREGADA'      WHERE id_orden = 4;

INSERT INTO orden (id_orden, fecha_hora, modalidad, mesa) VALUES (5, '2026-11-25 10:20:00', 'LOCAL', 1);
INSERT INTO detalle_orden VALUES (5, 12, 'Ponche navideño', 38.00, 1), (5, 13, 'Rosca (rebanada)', 32.00, 2);
INSERT INTO pago (id_orden, fecha_hora, importe, metodo) VALUES (5, '2026-11-25 10:50:00', 102.00, 'TARJETA');
UPDATE orden SET estado = 'EN_PREPARACION' WHERE id_orden = 5;
UPDATE orden SET estado = 'LISTA'          WHERE id_orden = 5;
UPDATE orden SET estado = 'ENTREGADA'      WHERE id_orden = 5;

-- ---------------- Día 26/11/2026 ----------------
-- Pagada pero aún LISTA (espera ser entregada)
INSERT INTO orden (id_orden, fecha_hora, modalidad, mesa) VALUES (6, '2026-11-26 17:45:00', 'LOCAL', 2);
INSERT INTO detalle_orden VALUES (6, 3, 'Té chai', 40.00, 1), (6, 8, 'Pan dulce (concha)', 22.00, 1);
INSERT INTO pago (id_orden, fecha_hora, importe, metodo) VALUES (6, '2026-11-26 18:00:00', 62.00, 'EFECTIVO');
UPDATE orden SET estado = 'EN_PREPARACION' WHERE id_orden = 6;
UPDATE orden SET estado = 'LISTA'          WHERE id_orden = 6;

-- Recibida, sin pago
INSERT INTO orden (id_orden, fecha_hora, modalidad, mesa) VALUES (7, '2026-11-26 18:10:00', 'LLEVAR', NULL);
INSERT INTO detalle_orden VALUES (7, 7, 'Limonada', 30.00, 2);

-- En preparación, sin pago
INSERT INTO orden (id_orden, fecha_hora, modalidad, mesa) VALUES (8, '2026-11-26 18:20:00', 'LOCAL', 4);
INSERT INTO detalle_orden VALUES (8, 4, 'Chocolate caliente', 45.00, 1), (8, 10, 'Sándwich de jamón y queso', 65.00, 1);
UPDATE orden SET estado = 'EN_PREPARACION' WHERE id_orden = 8;

-- El smoothie se vendió el 24/11 y luego se desactivó (sirve para P06)
CALL sp_producto_cambiar_disponibilidad(14, 0);

-- Comprobación rápida
SELECT fn_ingresos_dia('2026-11-24') AS ingresos_24,
       fn_ingresos_dia('2026-11-25') AS ingresos_25,
       fn_ingresos_dia('2026-11-26') AS ingresos_26,
       fn_ingresos_periodo('2026-11-24','2026-11-26') AS periodo,
       fn_ingresos_dia('2026-11-23') AS sin_pagos;
