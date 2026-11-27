-- =====================================================================
-- 02_funciones_vistas.sql  ·  Funciones almacenadas y vistas
-- =====================================================================
SET NAMES utf8mb4;
USE cafeteria_taza_alegre;

DROP FUNCTION IF EXISTS fn_total_orden;
DROP FUNCTION IF EXISTS fn_ingresos_periodo;
DROP FUNCTION IF EXISTS fn_ingresos_dia;

DELIMITER $$

-- Total de una orden = SUM(cantidad * precio_unitario) de sus detalles.
-- Usa los precios congelados al confirmar; NO depende del catálogo vigente.
-- Devuelve 0.00 si la orden no tiene detalles; NULL si la orden no existe.
CREATE FUNCTION fn_total_orden(p_id_orden INT UNSIGNED)
RETURNS DECIMAL(10,2)
READS SQL DATA
BEGIN
  DECLARE v_existe INT DEFAULT 0;
  DECLARE v_total  DECIMAL(10,2);
  SELECT COUNT(*) INTO v_existe FROM orden WHERE id_orden = p_id_orden;
  IF v_existe = 0 THEN
    RETURN NULL;
  END IF;
  SELECT COALESCE(SUM(d.cantidad * d.precio_unitario), 0.00)
    INTO v_total
    FROM detalle_orden d
   WHERE d.id_orden = p_id_orden;
  RETURN v_total;
END$$

-- Ingresos (pagos registrados) entre dos fechas, ambas inclusive.
-- Devuelve 0.00 cuando no hay pagos en el periodo.
CREATE FUNCTION fn_ingresos_periodo(p_desde DATE, p_hasta DATE)
RETURNS DECIMAL(12,2)
READS SQL DATA
BEGIN
  DECLARE v_total DECIMAL(12,2);
  IF p_desde IS NULL OR p_hasta IS NULL OR p_desde > p_hasta THEN
    RETURN NULL;
  END IF;
  SELECT COALESCE(SUM(importe), 0.00)
    INTO v_total
    FROM pago
   WHERE fecha_hora >= p_desde
     AND fecha_hora <  DATE_ADD(p_hasta, INTERVAL 1 DAY);
  RETURN v_total;
END$$

-- Ingresos de un solo día.
CREATE FUNCTION fn_ingresos_dia(p_fecha DATE)
RETURNS DECIMAL(12,2)
READS SQL DATA
BEGIN
  RETURN fn_ingresos_periodo(p_fecha, p_fecha);
END$$

DELIMITER ;

-- ---------------------------------------------------------------------
-- VISTAS
-- ---------------------------------------------------------------------

-- Categorías con número de productos
CREATE OR REPLACE VIEW vw_categorias AS
SELECT c.id_categoria,
       c.nombre,
       c.activa,
       COUNT(p.id_producto)                         AS total_productos,
       COALESCE(SUM(p.disponible), 0)               AS productos_disponibles
  FROM categoria c
  LEFT JOIN producto p ON p.id_categoria = c.id_categoria
 GROUP BY c.id_categoria, c.nombre, c.activa;

-- Catálogo completo con su categoría y si puede venderse
CREATE OR REPLACE VIEW vw_catalogo AS
SELECT p.id_producto,
       p.nombre,
       p.descripcion,
       p.precio,
       p.disponible,
       c.id_categoria,
       c.nombre  AS categoria,
       c.activa  AS categoria_activa,
       (p.disponible = 1 AND c.activa = 1) AS se_puede_vender
  FROM producto p
  JOIN categoria c ON c.id_categoria = p.id_categoria;

-- Resumen de cada orden (una fila por orden)
CREATE OR REPLACE VIEW vw_orden_resumen AS
SELECT o.id_orden,
       o.fecha_hora,
       DATE(o.fecha_hora)                      AS fecha,
       o.modalidad,
       o.mesa,
       o.estado,
       o.pagada,
       CASE WHEN o.pagada = 1 THEN 'PAGADA' ELSE 'PENDIENTE DE COBRO' END AS estado_cobro,
       (SELECT COUNT(*)            FROM detalle_orden d WHERE d.id_orden = o.id_orden) AS renglones,
       (SELECT CAST(COALESCE(SUM(d.cantidad),0) AS UNSIGNED) FROM detalle_orden d WHERE d.id_orden = o.id_orden) AS piezas,
       fn_total_orden(o.id_orden)              AS total,
       pg.id_pago,
       pg.fecha_hora                           AS pago_fecha,
       pg.importe                              AS pago_importe,
       pg.metodo                               AS pago_metodo
  FROM orden o
  LEFT JOIN pago pg ON pg.id_orden = o.id_orden;

-- Detalle legible de las órdenes (una fila por producto de la orden)
CREATE OR REPLACE VIEW vw_orden_detalle AS
SELECT o.id_orden,
       o.fecha_hora,
       o.modalidad,
       o.mesa,
       o.estado,
       CASE WHEN o.pagada = 1 THEN 'PAGADA' ELSE 'PENDIENTE DE COBRO' END AS estado_cobro,
       d.id_producto,
       d.nombre_producto,
       d.cantidad,
       d.precio_unitario,
       (d.cantidad * d.precio_unitario)        AS subtotal,
       fn_total_orden(o.id_orden)              AS total_orden,
       pg.fecha_hora                           AS pago_fecha,
       pg.importe                              AS pago_importe,
       pg.metodo                               AS pago_metodo
  FROM orden o
  JOIN detalle_orden d ON d.id_orden = o.id_orden
  LEFT JOIN pago pg    ON pg.id_orden = o.id_orden;

-- Órdenes que siguen en proceso (recibidas, en preparación o listas)
CREATE OR REPLACE VIEW vw_ordenes_pendientes AS
SELECT id_orden, fecha_hora, modalidad, mesa, estado, estado_cobro, piezas, total
  FROM vw_orden_resumen
 WHERE estado IN ('RECIBIDA','EN_PREPARACION','LISTA');

-- Ingresos por día (a partir de los pagos registrados)
CREATE OR REPLACE VIEW vw_ingresos_diarios AS
SELECT DATE(pg.fecha_hora)                                        AS fecha,
       COUNT(*)                                                   AS num_pagos,
       SUM(pg.importe)                                            AS total,
       SUM(CASE WHEN pg.metodo = 'EFECTIVO'      THEN pg.importe ELSE 0 END) AS efectivo,
       SUM(CASE WHEN pg.metodo = 'TARJETA'       THEN pg.importe ELSE 0 END) AS tarjeta,
       SUM(CASE WHEN pg.metodo = 'TRANSFERENCIA' THEN pg.importe ELSE 0 END) AS transferencia
  FROM pago pg
 GROUP BY DATE(pg.fecha_hora);

-- Productos vendidos: renglones de órdenes PAGADAS, fechados por el pago.
-- El programa agrupa por producto filtrando por periodo.
CREATE OR REPLACE VIEW vw_productos_vendidos AS
SELECT DATE(pg.fecha_hora)                 AS fecha,
       d.id_orden,
       d.id_producto,
       d.nombre_producto,
       d.cantidad,
       d.precio_unitario,
       (d.cantidad * d.precio_unitario)    AS importe
  FROM detalle_orden d
  JOIN orden o  ON o.id_orden  = d.id_orden
  JOIN pago  pg ON pg.id_orden = d.id_orden
 WHERE o.estado <> 'CANCELADA';
