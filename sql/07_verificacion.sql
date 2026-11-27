-- =====================================================================
-- 07_verificacion.sql  ·  Consultas de verificación (solo lectura)
-- Útiles en Workbench como evidencia complementaria de la matriz de pruebas.
-- =====================================================================
SET NAMES utf8mb4;
USE cafeteria_taza_alegre;

-- Objetos implementados
SELECT TABLE_NAME, TABLE_TYPE FROM information_schema.TABLES
 WHERE TABLE_SCHEMA = 'cafeteria_taza_alegre' ORDER BY TABLE_TYPE, TABLE_NAME;

SELECT ROUTINE_TYPE, ROUTINE_NAME FROM information_schema.ROUTINES
 WHERE ROUTINE_SCHEMA = 'cafeteria_taza_alegre' ORDER BY ROUTINE_TYPE, ROUTINE_NAME;

SELECT TRIGGER_NAME, ACTION_TIMING, EVENT_MANIPULATION, EVENT_OBJECT_TABLE
  FROM information_schema.TRIGGERS
 WHERE TRIGGER_SCHEMA = 'cafeteria_taza_alegre' ORDER BY EVENT_OBJECT_TABLE, TRIGGER_NAME;

-- Permisos de la cuenta de aplicación (P02)
SHOW GRANTS FOR 'cafeteria_app'@'localhost';

-- P17: funciones vs. cálculo manual sobre la tabla de pagos
SELECT DATE(fecha_hora) AS fecha,
       SUM(importe)                       AS suma_manual,
       fn_ingresos_dia(DATE(fecha_hora))  AS fn_ingresos_dia
  FROM pago GROUP BY DATE(fecha_hora) ORDER BY fecha;

SELECT fn_ingresos_periodo('2026-11-24','2026-11-26') AS periodo_24_26,   -- esperado 767.00
       fn_ingresos_dia('2026-11-23')                  AS dia_sin_pagos;    -- esperado 0.00

SELECT o.id_orden,
       (SELECT SUM(cantidad*precio_unitario) FROM detalle_orden d WHERE d.id_orden=o.id_orden) AS suma_manual,
       fn_total_orden(o.id_orden) AS fn_total_orden
  FROM orden o ORDER BY o.id_orden;

-- P14: cada pago corresponde a una orden marcada como pagada (debe dar 0 filas)
SELECT p.id_pago, o.id_orden, o.pagada
  FROM pago p JOIN orden o ON o.id_orden = p.id_orden WHERE o.pagada <> 1;

-- Regla: ninguna orden ENTREGADA sin pago (debe dar 0 filas)
SELECT o.id_orden FROM orden o LEFT JOIN pago p ON p.id_orden = o.id_orden
 WHERE o.estado = 'ENTREGADA' AND p.id_pago IS NULL;

-- Regla: el importe pagado coincide con el total (debe dar 0 filas)
SELECT p.id_orden, p.importe, fn_total_orden(p.id_orden) AS total
  FROM pago p WHERE p.importe <> fn_total_orden(p.id_orden);

-- Vistas que consume el programa
SELECT * FROM vw_orden_detalle WHERE id_orden = 3;
SELECT * FROM vw_ordenes_pendientes;
SELECT * FROM vw_ingresos_diarios ORDER BY fecha;
SELECT nombre_producto, SUM(cantidad) AS vendidos
  FROM vw_productos_vendidos GROUP BY nombre_producto ORDER BY vendidos DESC;
