-- =====================================================================
-- 04_triggers.sql  ·  Triggers que automatizan y protegen reglas
-- =====================================================================
SET NAMES utf8mb4;
USE cafeteria_taza_alegre;

DROP TRIGGER IF EXISTS trg_pago_bi;
DROP TRIGGER IF EXISTS trg_pago_ai;
DROP TRIGGER IF EXISTS trg_pago_bu;
DROP TRIGGER IF EXISTS trg_pago_bd;
DROP TRIGGER IF EXISTS trg_orden_bi;
DROP TRIGGER IF EXISTS trg_orden_bu;
DROP TRIGGER IF EXISTS trg_detalle_bi;
DROP TRIGGER IF EXISTS trg_detalle_bu;
DROP TRIGGER IF EXISTS trg_detalle_bd;

DELIMITER $$

-- ---------------------------------------------------------------------
-- PAGO
-- ---------------------------------------------------------------------
-- BEFORE INSERT: valida el pago aunque se inserte sin el procedimiento.
CREATE TRIGGER trg_pago_bi BEFORE INSERT ON pago
FOR EACH ROW
BEGIN
  DECLARE v_estado VARCHAR(20);
  DECLARE v_pagada TINYINT;
  DECLARE v_total  DECIMAL(10,2);
  DECLARE v_msg    VARCHAR(255);

  SELECT estado, pagada INTO v_estado, v_pagada FROM orden WHERE id_orden = NEW.id_orden;
  IF v_estado IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'No se puede pagar: la orden indicada no existe.';
  END IF;
  IF v_estado = 'CANCELADA' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'No se puede pagar una orden cancelada.';
  END IF;
  IF v_pagada = 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La orden ya tiene un pago registrado; no se admite un segundo pago.';
  END IF;
  SET v_total = fn_total_orden(NEW.id_orden);
  IF v_total IS NULL OR v_total <= 0 OR NEW.importe <> v_total THEN
    SET v_msg = CONCAT('El importe (', NEW.importe, ') no coincide con el total de la orden (', COALESCE(v_total,0), ').');
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
  END IF;
END$$

-- AFTER INSERT: al registrarse correctamente el pago, marca la orden como
-- pagada. Si algo falla, InnoDB revierte el INSERT y la marca juntos.
CREATE TRIGGER trg_pago_ai AFTER INSERT ON pago
FOR EACH ROW
BEGIN
  SET @cafe_marcar_pago = 1;
  UPDATE orden SET pagada = 1 WHERE id_orden = NEW.id_orden;
  SET @cafe_marcar_pago = NULL;
END$$

-- Los pagos son historial: no se modifican ni se eliminan.
CREATE TRIGGER trg_pago_bu BEFORE UPDATE ON pago
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Los pagos registrados no se pueden modificar.';
END$$

CREATE TRIGGER trg_pago_bd BEFORE DELETE ON pago
FOR EACH ROW
BEGIN
  SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Los pagos registrados no se pueden eliminar.';
END$$

-- ---------------------------------------------------------------------
-- ORDEN
-- ---------------------------------------------------------------------
-- Una orden nueva siempre nace RECIBIDA y sin pagar.
CREATE TRIGGER trg_orden_bi BEFORE INSERT ON orden
FOR EACH ROW
BEGIN
  IF NEW.estado <> 'RECIBIDA' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Una orden nueva debe iniciar en estado RECIBIDA.';
  END IF;
  IF NEW.pagada <> 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Una orden nueva no puede nacer pagada; registre el pago.';
  END IF;
END$$

-- Protege el flujo de estados y el indicador de cobro.
CREATE TRIGGER trg_orden_bu BEFORE UPDATE ON orden
FOR EACH ROW
BEGIN
  DECLARE v_msg VARCHAR(255);

  -- El indicador "pagada" solo lo cambia trg_pago_ai, y solo de 0 a 1
  IF NEW.pagada <> OLD.pagada THEN
    IF NOT (OLD.pagada = 0 AND NEW.pagada = 1 AND @cafe_marcar_pago = 1) THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El indicador de pago solo se actualiza al registrar un pago.';
    END IF;
  END IF;

  IF NEW.estado <> OLD.estado THEN
    IF NOT (   (OLD.estado = 'RECIBIDA'       AND NEW.estado IN ('EN_PREPARACION','CANCELADA'))
            OR (OLD.estado = 'EN_PREPARACION' AND NEW.estado = 'LISTA')
            OR (OLD.estado = 'LISTA'          AND NEW.estado = 'ENTREGADA')) THEN
      SET v_msg = CONCAT('Cambio de estado no permitido: ', OLD.estado, ' -> ', NEW.estado, '.');
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = v_msg;
    END IF;
    IF NEW.estado = 'ENTREGADA' AND NEW.pagada = 0 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'No se puede entregar la orden: falta registrar el pago.';
    END IF;
    IF NEW.estado = 'CANCELADA' AND NEW.pagada = 1 THEN
      SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'No se puede cancelar una orden que ya tiene pago registrado.';
    END IF;
  END IF;

  -- Modalidad y mesa solo se corrigen mientras la orden está RECIBIDA
  IF (NEW.modalidad <> OLD.modalidad OR NOT (NEW.mesa <=> OLD.mesa))
     AND OLD.estado <> 'RECIBIDA' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La orden ya no se puede editar porque su preparación comenzó.';
  END IF;

  IF NEW.fecha_hora <> OLD.fecha_hora THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La fecha de una orden no se puede modificar.';
  END IF;
END$$

-- ---------------------------------------------------------------------
-- DETALLE_ORDEN: bloqueo de productos/cantidades fuera de RECIBIDA
-- ---------------------------------------------------------------------
CREATE TRIGGER trg_detalle_bi BEFORE INSERT ON detalle_orden
FOR EACH ROW
BEGIN
  IF (SELECT estado FROM orden WHERE id_orden = NEW.id_orden) <> 'RECIBIDA'
     OR (SELECT pagada FROM orden WHERE id_orden = NEW.id_orden) = 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La orden ya no se puede editar: sus productos y cantidades están bloqueados.';
  END IF;
END$$

CREATE TRIGGER trg_detalle_bu BEFORE UPDATE ON detalle_orden
FOR EACH ROW
BEGIN
  IF (SELECT estado FROM orden WHERE id_orden = OLD.id_orden) <> 'RECIBIDA'
     OR (SELECT pagada FROM orden WHERE id_orden = OLD.id_orden) = 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La orden ya no se puede editar: sus productos y cantidades están bloqueados.';
  END IF;
  IF NEW.precio_unitario <> OLD.precio_unitario OR NEW.nombre_producto <> OLD.nombre_producto
     OR NEW.id_orden <> OLD.id_orden OR NEW.id_producto <> OLD.id_producto THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El precio y nombre acordados de un producto en la orden no se modifican.';
  END IF;
END$$

CREATE TRIGGER trg_detalle_bd BEFORE DELETE ON detalle_orden
FOR EACH ROW
BEGIN
  IF (SELECT estado FROM orden WHERE id_orden = OLD.id_orden) <> 'RECIBIDA'
     OR (SELECT pagada FROM orden WHERE id_orden = OLD.id_orden) = 1 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La orden ya no se puede editar: sus productos y cantidades están bloqueados.';
  END IF;
END$$

DELIMITER ;
