-- =====================================================================
-- 03_procedimientos.sql  ·  Procedimientos almacenados (altas y cambios)
-- Todos los errores de negocio se comunican con SIGNAL SQLSTATE '45000'
-- y un mensaje comprensible; el programa nunca informa éxito si fallan.
-- =====================================================================
SET NAMES utf8mb4;
USE cafeteria_taza_alegre;

DROP PROCEDURE IF EXISTS sp_categoria_insertar;
DROP PROCEDURE IF EXISTS sp_categoria_actualizar;
DROP PROCEDURE IF EXISTS sp_categoria_cambiar_estado;
DROP PROCEDURE IF EXISTS sp_producto_insertar;
DROP PROCEDURE IF EXISTS sp_producto_actualizar;
DROP PROCEDURE IF EXISTS sp_producto_cambiar_disponibilidad;
DROP PROCEDURE IF EXISTS sp_aux_cargar_items;
DROP PROCEDURE IF EXISTS sp_orden_crear;
DROP PROCEDURE IF EXISTS sp_orden_actualizar;
DROP PROCEDURE IF EXISTS sp_orden_cambiar_estado;
DROP PROCEDURE IF EXISTS sp_pago_registrar;

DELIMITER $$

-- ---------------------------------------------------------------------
-- CATEGORÍAS
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_categoria_insertar(
  IN  p_nombre VARCHAR(60),
  OUT p_id_categoria INT UNSIGNED)
BEGIN
  DECLARE v_nombre VARCHAR(60) DEFAULT TRIM(p_nombre);
  IF v_nombre IS NULL OR v_nombre = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El nombre de la categoría es obligatorio.';
  END IF;
  IF EXISTS (SELECT 1 FROM categoria WHERE nombre = v_nombre) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Ya existe una categoría con ese nombre.';
  END IF;
  INSERT INTO categoria (nombre) VALUES (v_nombre);
  SET p_id_categoria = LAST_INSERT_ID();
END$$

CREATE PROCEDURE sp_categoria_actualizar(
  IN p_id_categoria INT UNSIGNED,
  IN p_nombre VARCHAR(60))
BEGIN
  DECLARE v_nombre VARCHAR(60) DEFAULT TRIM(p_nombre);
  IF NOT EXISTS (SELECT 1 FROM categoria WHERE id_categoria = p_id_categoria) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La categoría indicada no existe.';
  END IF;
  IF v_nombre IS NULL OR v_nombre = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El nombre de la categoría es obligatorio.';
  END IF;
  IF EXISTS (SELECT 1 FROM categoria WHERE nombre = v_nombre AND id_categoria <> p_id_categoria) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Ya existe otra categoría con ese nombre.';
  END IF;
  UPDATE categoria SET nombre = v_nombre WHERE id_categoria = p_id_categoria;
END$$

-- Desactivar/reactivar. Nunca se borra: el historial de ventas se conserva.
CREATE PROCEDURE sp_categoria_cambiar_estado(
  IN p_id_categoria INT UNSIGNED,
  IN p_activa TINYINT)
BEGIN
  IF NOT EXISTS (SELECT 1 FROM categoria WHERE id_categoria = p_id_categoria) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La categoría indicada no existe.';
  END IF;
  IF p_activa IS NULL OR p_activa NOT IN (0,1) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El estado de la categoría debe ser 0 (inactiva) o 1 (activa).';
  END IF;
  UPDATE categoria SET activa = p_activa WHERE id_categoria = p_id_categoria;
END$$

-- ---------------------------------------------------------------------
-- PRODUCTOS
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_producto_insertar(
  IN  p_nombre       VARCHAR(80),
  IN  p_descripcion  VARCHAR(200),
  IN  p_id_categoria INT UNSIGNED,
  IN  p_precio       DECIMAL(10,2),
  OUT p_id_producto  INT UNSIGNED)
BEGIN
  DECLARE v_nombre VARCHAR(80)  DEFAULT TRIM(p_nombre);
  DECLARE v_desc   VARCHAR(200) DEFAULT TRIM(p_descripcion);
  IF v_nombre IS NULL OR v_nombre = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El nombre del producto es obligatorio.';
  END IF;
  IF v_desc IS NULL OR v_desc = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La descripción del producto es obligatoria.';
  END IF;
  IF p_precio IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El precio del producto es obligatorio.';
  END IF;
  IF p_precio < 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El precio no puede ser negativo.';
  END IF;
  IF p_id_categoria IS NULL OR NOT EXISTS (SELECT 1 FROM categoria WHERE id_categoria = p_id_categoria) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La categoría indicada no existe.';
  END IF;
  IF EXISTS (SELECT 1 FROM categoria WHERE id_categoria = p_id_categoria AND activa = 0) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'No se pueden agregar productos a una categoría desactivada.';
  END IF;
  IF EXISTS (SELECT 1 FROM producto WHERE nombre = v_nombre) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Ya existe un producto con ese nombre.';
  END IF;
  INSERT INTO producto (nombre, descripcion, id_categoria, precio)
  VALUES (v_nombre, v_desc, p_id_categoria, p_precio);
  SET p_id_producto = LAST_INSERT_ID();
END$$

-- Modifica los datos del catálogo. Las órdenes confirmadas NO cambian,
-- porque guardan su propio nombre y precio en detalle_orden.
CREATE PROCEDURE sp_producto_actualizar(
  IN p_id_producto  INT UNSIGNED,
  IN p_nombre       VARCHAR(80),
  IN p_descripcion  VARCHAR(200),
  IN p_id_categoria INT UNSIGNED,
  IN p_precio       DECIMAL(10,2))
BEGIN
  DECLARE v_nombre VARCHAR(80)  DEFAULT TRIM(p_nombre);
  DECLARE v_desc   VARCHAR(200) DEFAULT TRIM(p_descripcion);
  IF NOT EXISTS (SELECT 1 FROM producto WHERE id_producto = p_id_producto) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El producto indicado no existe.';
  END IF;
  IF v_nombre IS NULL OR v_nombre = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El nombre del producto es obligatorio.';
  END IF;
  IF v_desc IS NULL OR v_desc = '' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La descripción del producto es obligatoria.';
  END IF;
  IF p_precio IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El precio del producto es obligatorio.';
  END IF;
  IF p_precio < 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El precio no puede ser negativo.';
  END IF;
  IF p_id_categoria IS NULL OR NOT EXISTS (SELECT 1 FROM categoria WHERE id_categoria = p_id_categoria) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La categoría indicada no existe.';
  END IF;
  IF EXISTS (SELECT 1 FROM producto WHERE nombre = v_nombre AND id_producto <> p_id_producto) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Ya existe otro producto con ese nombre.';
  END IF;
  UPDATE producto
     SET nombre = v_nombre, descripcion = v_desc,
         id_categoria = p_id_categoria, precio = p_precio
   WHERE id_producto = p_id_producto;
END$$

CREATE PROCEDURE sp_producto_cambiar_disponibilidad(
  IN p_id_producto INT UNSIGNED,
  IN p_disponible TINYINT)
BEGIN
  IF NOT EXISTS (SELECT 1 FROM producto WHERE id_producto = p_id_producto) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El producto indicado no existe.';
  END IF;
  IF p_disponible IS NULL OR p_disponible NOT IN (0,1) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La disponibilidad debe ser 0 (desactivado) o 1 (disponible).';
  END IF;
  UPDATE producto SET disponible = p_disponible WHERE id_producto = p_id_producto;
END$$

-- ---------------------------------------------------------------------
-- AUXILIAR: valida la lista de productos (JSON) y la deja en tmp_items
--   Formato: [{"id_producto": 1, "cantidad": 2}, ...]
-- ---------------------------------------------------------------------
CREATE PROCEDURE sp_aux_cargar_items(IN p_items JSON)
BEGIN
  DECLARE v_msg  VARCHAR(255);
  DECLARE v_id   INT;
  DECLARE v_bad  INT DEFAULT 0;

  IF p_items IS NULL OR JSON_VALID(p_items) = 0 OR JSON_TYPE(p_items) <> 'ARRAY' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La lista de productos no tiene un formato válido.';
  END IF;
  IF JSON_LENGTH(p_items) = 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La orden debe incluir al menos un producto.';
  END IF;

  DROP TEMPORARY TABLE IF EXISTS tmp_items_raw;
  CREATE TEMPORARY TABLE tmp_items_raw (id_producto INT NULL, cantidad INT NULL);
  INSERT INTO tmp_items_raw (id_producto, cantidad)
  SELECT jt.id_producto, jt.cantidad
    FROM JSON_TABLE(p_items, '$[*]'
         COLUMNS (id_producto INT PATH '$.id_producto',
                  cantidad    INT PATH '$.cantidad')) AS jt;

  SELECT COUNT(*) INTO v_bad FROM tmp_items_raw WHERE id_producto IS NULL OR cantidad IS NULL;
  IF v_bad > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cada producto de la orden debe indicar su identificador y su cantidad.';
  END IF;
  SELECT COUNT(*) INTO v_bad FROM tmp_items_raw WHERE cantidad <= 0;
  IF v_bad > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La cantidad de cada producto debe ser un número entero mayor que cero.';
  END IF;

  DROP TEMPORARY TABLE IF EXISTS tmp_items;
  CREATE TEMPORARY TABLE tmp_items (
    id_producto INT UNSIGNED NOT NULL PRIMARY KEY,
    cantidad    INT NOT NULL);
  INSERT INTO tmp_items (id_producto, cantidad)
  SELECT id_producto, SUM(cantidad) FROM tmp_items_raw GROUP BY id_producto;
  DROP TEMPORARY TABLE IF EXISTS tmp_items_raw;

  SELECT COUNT(*) INTO v_bad FROM tmp_items WHERE cantidad > 65535;
  IF v_bad > 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La cantidad solicitada de un producto es demasiado grande.';
  END IF;

  SET v_id = NULL;
  SELECT t.id_producto INTO v_id
    FROM tmp_items t LEFT JOIN producto p ON p.id_producto = t.id_producto
   WHERE p.id_producto IS NULL LIMIT 1;
  IF v_id IS NOT NULL THEN
    SET v_msg = CONCAT('El producto con id ', v_id, ' no existe.');
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;
END$$

-- ---------------------------------------------------------------------
-- ÓRDENES
-- ---------------------------------------------------------------------
-- Crea y confirma una orden con todos sus productos en UNA transacción.
-- Aplica el precio vigente del catálogo y lo congela en detalle_orden.
CREATE PROCEDURE sp_orden_crear(
  IN  p_modalidad VARCHAR(10),
  IN  p_mesa      SMALLINT,
  IN  p_items     JSON,
  OUT p_id_orden  INT UNSIGNED)
BEGIN
  DECLARE v_msg  VARCHAR(255);
  DECLARE v_nom  VARCHAR(80);
  DECLARE v_id   INT UNSIGNED;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    DROP TEMPORARY TABLE IF EXISTS tmp_items;
    SET p_id_orden = NULL;
    RESIGNAL;
  END;

  SET p_modalidad = UPPER(TRIM(p_modalidad));
  IF p_modalidad IS NULL OR p_modalidad NOT IN ('LOCAL','LLEVAR') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La modalidad debe ser LOCAL (consumir en el local) o LLEVAR.';
  END IF;
  IF p_modalidad = 'LOCAL' AND (p_mesa IS NULL OR p_mesa <= 0) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Para consumir en el local se debe indicar un número de mesa válido.';
  END IF;
  IF p_modalidad = 'LLEVAR' THEN
    SET p_mesa = NULL;
  END IF;

  START TRANSACTION;
  CALL sp_aux_cargar_items(p_items);

  -- Solo productos disponibles y de categoría activa
  SET v_id = NULL;
  SELECT p.id_producto, p.nombre INTO v_id, v_nom
    FROM tmp_items t
    JOIN producto  p ON p.id_producto  = t.id_producto
    JOIN categoria c ON c.id_categoria = p.id_categoria
   WHERE p.disponible = 0 OR c.activa = 0
   LIMIT 1;
  IF v_id IS NOT NULL THEN
    SET v_msg = CONCAT('El producto "', v_nom, '" está desactivado y no puede agregarse a una orden.');
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  INSERT INTO orden (modalidad, mesa) VALUES (p_modalidad, p_mesa);
  SET p_id_orden = LAST_INSERT_ID();

  INSERT INTO detalle_orden (id_orden, id_producto, nombre_producto, precio_unitario, cantidad)
  SELECT p_id_orden, p.id_producto, p.nombre, p.precio, t.cantidad
    FROM tmp_items t
    JOIN producto p ON p.id_producto = t.id_producto;

  DROP TEMPORARY TABLE IF EXISTS tmp_items;
  COMMIT;
END$$

-- Corrige una orden (modalidad, mesa y productos) solo si sigue RECIBIDA
-- y sin pago. Los productos que ya estaban conservan su precio acordado;
-- los productos nuevos toman el precio vigente del catálogo.
CREATE PROCEDURE sp_orden_actualizar(
  IN p_id_orden  INT UNSIGNED,
  IN p_modalidad VARCHAR(10),
  IN p_mesa      SMALLINT,
  IN p_items     JSON)
BEGIN
  DECLARE v_msg    VARCHAR(255);
  DECLARE v_nom    VARCHAR(80);
  DECLARE v_id     INT UNSIGNED;
  DECLARE v_estado VARCHAR(20);
  DECLARE v_pagada TINYINT;

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    DROP TEMPORARY TABLE IF EXISTS tmp_items;
    RESIGNAL;
  END;

  SET p_modalidad = UPPER(TRIM(p_modalidad));
  IF p_modalidad IS NULL OR p_modalidad NOT IN ('LOCAL','LLEVAR') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La modalidad debe ser LOCAL (consumir en el local) o LLEVAR.';
  END IF;
  IF p_modalidad = 'LOCAL' AND (p_mesa IS NULL OR p_mesa <= 0) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Para consumir en el local se debe indicar un número de mesa válido.';
  END IF;
  IF p_modalidad = 'LLEVAR' THEN
    SET p_mesa = NULL;
  END IF;

  START TRANSACTION;
  SELECT estado, pagada INTO v_estado, v_pagada
    FROM orden WHERE id_orden = p_id_orden FOR UPDATE;
  IF v_estado IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La orden indicada no existe.';
  END IF;
  IF v_estado <> 'RECIBIDA' THEN
    SET v_msg = CONCAT('La orden ya está en estado ', v_estado, ' y no se puede editar; solo se corrigen órdenes RECIBIDAS.');
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;
  IF v_pagada = 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La orden ya fue pagada; no se pueden cambiar sus productos.';
  END IF;

  CALL sp_aux_cargar_items(p_items);

  -- Los productos NUEVOS en la orden deben estar disponibles
  SET v_id = NULL;
  SELECT p.id_producto, p.nombre INTO v_id, v_nom
    FROM tmp_items t
    JOIN producto  p ON p.id_producto  = t.id_producto
    JOIN categoria c ON c.id_categoria = p.id_categoria
    LEFT JOIN detalle_orden d ON d.id_orden = p_id_orden AND d.id_producto = t.id_producto
   WHERE d.id_producto IS NULL AND (p.disponible = 0 OR c.activa = 0)
   LIMIT 1;
  IF v_id IS NOT NULL THEN
    SET v_msg = CONCAT('El producto "', v_nom, '" está desactivado y no puede agregarse a una orden.');
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  UPDATE orden SET modalidad = p_modalidad, mesa = p_mesa WHERE id_orden = p_id_orden;

  -- Quitar los que ya no están
  DELETE FROM detalle_orden
   WHERE id_orden = p_id_orden
     AND id_producto NOT IN (SELECT id_producto FROM tmp_items);

  -- Actualizar cantidades de los que siguen (conservan su precio acordado)
  UPDATE detalle_orden d
    JOIN tmp_items t ON t.id_producto = d.id_producto
     SET d.cantidad = t.cantidad
   WHERE d.id_orden = p_id_orden;

  -- Agregar los nuevos con el precio vigente
  INSERT INTO detalle_orden (id_orden, id_producto, nombre_producto, precio_unitario, cantidad)
  SELECT p_id_orden, p.id_producto, p.nombre, p.precio, t.cantidad
    FROM tmp_items t
    JOIN producto p ON p.id_producto = t.id_producto
   WHERE NOT EXISTS (SELECT 1 FROM detalle_orden d
                      WHERE d.id_orden = p_id_orden AND d.id_producto = t.id_producto);

  DROP TEMPORARY TABLE IF EXISTS tmp_items;
  COMMIT;
END$$

-- Avanza el estado respetando el flujo; ENTREGADA exige pago registrado.
-- RECIBIDA -> EN_PREPARACION -> LISTA -> ENTREGADA ; RECIBIDA -> CANCELADA (sin pago)
CREATE PROCEDURE sp_orden_cambiar_estado(
  IN p_id_orden     INT UNSIGNED,
  IN p_nuevo_estado VARCHAR(20))
BEGIN
  DECLARE v_estado VARCHAR(20);
  DECLARE v_pagada TINYINT;
  DECLARE v_esperado VARCHAR(20);
  DECLARE v_msg VARCHAR(255);

  SET p_nuevo_estado = UPPER(TRIM(p_nuevo_estado));
  SELECT estado, pagada INTO v_estado, v_pagada FROM orden WHERE id_orden = p_id_orden;
  IF v_estado IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La orden indicada no existe.';
  END IF;
  IF p_nuevo_estado NOT IN ('RECIBIDA','EN_PREPARACION','LISTA','ENTREGADA','CANCELADA') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Estado desconocido.';
  END IF;

  IF p_nuevo_estado = 'CANCELADA' THEN
    IF v_estado <> 'RECIBIDA' THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Solo se puede cancelar una orden que sigue RECIBIDA.';
    END IF;
    IF v_pagada = 1 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'No se puede cancelar una orden que ya tiene pago registrado.';
    END IF;
  ELSE
    SET v_esperado = CASE v_estado
                       WHEN 'RECIBIDA'       THEN 'EN_PREPARACION'
                       WHEN 'EN_PREPARACION' THEN 'LISTA'
                       WHEN 'LISTA'          THEN 'ENTREGADA'
                       ELSE NULL END;
    IF v_esperado IS NULL THEN
      SET v_msg = CONCAT('La orden está ', v_estado, ' y ya no puede cambiar de estado.');
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
    IF p_nuevo_estado <> v_esperado THEN
      SET v_msg = CONCAT('Cambio no permitido: de ', v_estado, ' solo se puede pasar a ', v_esperado, '.');
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
    IF p_nuevo_estado = 'ENTREGADA' AND v_pagada = 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'No se puede entregar la orden: falta registrar el pago.';
    END IF;
  END IF;

  UPDATE orden SET estado = p_nuevo_estado WHERE id_orden = p_id_orden;
END$$

-- ---------------------------------------------------------------------
-- PAGOS
-- ---------------------------------------------------------------------
-- Registra el único pago de una orden. El trigger trg_pago_bi revalida y
-- trg_pago_ai marca la orden como pagada en la misma transacción.
CREATE PROCEDURE sp_pago_registrar(
  IN  p_id_orden INT UNSIGNED,
  IN  p_importe  DECIMAL(10,2),
  IN  p_metodo   VARCHAR(15),
  OUT p_id_pago  INT UNSIGNED)
BEGIN
  DECLARE v_estado VARCHAR(20);
  DECLARE v_total  DECIMAL(10,2);
  DECLARE v_msg    VARCHAR(255);

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    SET p_id_pago = NULL;
    RESIGNAL;
  END;

  SET p_metodo = UPPER(TRIM(p_metodo));
  IF p_metodo IS NULL OR p_metodo NOT IN ('EFECTIVO','TARJETA','TRANSFERENCIA') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El método de pago debe ser EFECTIVO, TARJETA o TRANSFERENCIA.';
  END IF;
  IF p_importe IS NULL OR p_importe <= 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El importe del pago debe ser mayor que cero.';
  END IF;

  START TRANSACTION;
  SELECT estado INTO v_estado FROM orden WHERE id_orden = p_id_orden FOR UPDATE;
  IF v_estado IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'No se puede pagar: la orden indicada no existe.';
  END IF;
  IF v_estado = 'CANCELADA' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'No se puede pagar una orden cancelada.';
  END IF;
  IF EXISTS (SELECT 1 FROM pago WHERE id_orden = p_id_orden) THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La orden ya tiene un pago registrado; no se admite un segundo pago.';
  END IF;
  SET v_total = fn_total_orden(p_id_orden);
  IF p_importe <> v_total THEN
    SET v_msg = CONCAT('El importe (', p_importe, ') no coincide con el total de la orden (', v_total, ').');
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;

  INSERT INTO pago (id_orden, importe, metodo) VALUES (p_id_orden, p_importe, p_metodo);
  SET p_id_pago = LAST_INSERT_ID();
  COMMIT;
END$$

DELIMITER ;
