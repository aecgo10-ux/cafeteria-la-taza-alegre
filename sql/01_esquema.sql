-- =====================================================================
-- Cafetería La Taza Alegre
-- 01_esquema.sql  ·  Base de datos, tablas, claves y restricciones
-- Ejecutar con una cuenta ADMINISTRADORA (root) solo durante la preparación.
-- Compatible con MySQL 8.0.16+ y MariaDB 10.6+
-- =====================================================================
SET NAMES utf8mb4;

DROP DATABASE IF EXISTS cafeteria_taza_alegre;
CREATE DATABASE cafeteria_taza_alegre
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE cafeteria_taza_alegre;

-- ---------------------------------------------------------------------
-- CATEGORIA: agrupa los productos del catálogo
-- ---------------------------------------------------------------------
CREATE TABLE categoria (
  id_categoria   INT UNSIGNED  NOT NULL AUTO_INCREMENT,
  nombre         VARCHAR(60)   NOT NULL,
  activa         TINYINT(1)    NOT NULL DEFAULT 1,
  creada_en      DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT pk_categoria        PRIMARY KEY (id_categoria),
  CONSTRAINT uq_categoria_nombre UNIQUE (nombre),
  CONSTRAINT ck_categoria_nombre CHECK (CHAR_LENGTH(TRIM(nombre)) > 0),
  CONSTRAINT ck_categoria_activa CHECK (activa IN (0, 1))
) ENGINE = InnoDB;

-- ---------------------------------------------------------------------
-- PRODUCTO: catálogo vigente (precio actual y disponibilidad)
-- ---------------------------------------------------------------------
CREATE TABLE producto (
  id_producto    INT UNSIGNED   NOT NULL AUTO_INCREMENT,
  id_categoria   INT UNSIGNED   NOT NULL,
  nombre         VARCHAR(80)    NOT NULL,
  descripcion    VARCHAR(200)   NOT NULL,
  precio         DECIMAL(10,2)  NOT NULL,
  disponible     TINYINT(1)     NOT NULL DEFAULT 1,
  creado_en      DATETIME       NOT NULL DEFAULT CURRENT_TIMESTAMP,
  actualizado_en DATETIME       NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT pk_producto            PRIMARY KEY (id_producto),
  CONSTRAINT uq_producto_nombre     UNIQUE (nombre),
  CONSTRAINT fk_producto_categoria  FOREIGN KEY (id_categoria)
             REFERENCES categoria (id_categoria)
             ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT ck_producto_nombre     CHECK (CHAR_LENGTH(TRIM(nombre)) > 0),
  CONSTRAINT ck_producto_desc       CHECK (CHAR_LENGTH(TRIM(descripcion)) > 0),
  CONSTRAINT ck_producto_precio     CHECK (precio >= 0),
  CONSTRAINT ck_producto_disponible CHECK (disponible IN (0, 1))
) ENGINE = InnoDB;

CREATE INDEX ix_producto_categoria ON producto (id_categoria);

-- ---------------------------------------------------------------------
-- ORDEN: encabezado del pedido
--   modalidad LOCAL exige mesa; LLEVAR exige mesa NULL
--   estado sigue el flujo RECIBIDA -> EN_PREPARACION -> LISTA -> ENTREGADA
--   (CANCELADA solo desde RECIBIDA y sin pago)
--   pagada es mantenida exclusivamente por el trigger de PAGO
--   El total NO se almacena: se calcula con fn_total_orden (sin redundancia)
-- ---------------------------------------------------------------------
CREATE TABLE orden (
  id_orden       INT UNSIGNED  NOT NULL AUTO_INCREMENT,
  fecha_hora     DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
  modalidad      ENUM('LOCAL','LLEVAR') NOT NULL,
  mesa           SMALLINT UNSIGNED NULL,
  estado         ENUM('RECIBIDA','EN_PREPARACION','LISTA','ENTREGADA','CANCELADA')
                 NOT NULL DEFAULT 'RECIBIDA',
  pagada         TINYINT(1)    NOT NULL DEFAULT 0,
  actualizada_en DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  CONSTRAINT pk_orden PRIMARY KEY (id_orden),
  CONSTRAINT ck_orden_mesa CHECK (
        (modalidad = 'LOCAL'  AND mesa IS NOT NULL AND mesa > 0)
     OR (modalidad = 'LLEVAR' AND mesa IS NULL)),
  CONSTRAINT ck_orden_pagada CHECK (pagada IN (0, 1)),
  CONSTRAINT ck_orden_entregada_pagada CHECK (estado <> 'ENTREGADA' OR pagada = 1)
) ENGINE = InnoDB;

CREATE INDEX ix_orden_fecha  ON orden (fecha_hora);
CREATE INDEX ix_orden_estado ON orden (estado);

-- ---------------------------------------------------------------------
-- DETALLE_ORDEN: productos de cada orden (entidad asociativa N:M)
--   nombre_producto y precio_unitario son una "foto" del catálogo al
--   confirmar la orden: así el historial no cambia si cambia el catálogo.
-- ---------------------------------------------------------------------
CREATE TABLE detalle_orden (
  id_orden         INT UNSIGNED   NOT NULL,
  id_producto      INT UNSIGNED   NOT NULL,
  nombre_producto  VARCHAR(80)    NOT NULL,
  precio_unitario  DECIMAL(10,2)  NOT NULL,
  cantidad         SMALLINT UNSIGNED NOT NULL,
  CONSTRAINT pk_detalle_orden PRIMARY KEY (id_orden, id_producto),
  CONSTRAINT fk_detalle_orden    FOREIGN KEY (id_orden)
             REFERENCES orden (id_orden)
             ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT fk_detalle_producto FOREIGN KEY (id_producto)
             REFERENCES producto (id_producto)
             ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT ck_detalle_cantidad CHECK (cantidad > 0),
  CONSTRAINT ck_detalle_precio   CHECK (precio_unitario >= 0)
) ENGINE = InnoDB;

CREATE INDEX ix_detalle_producto ON detalle_orden (id_producto);

-- ---------------------------------------------------------------------
-- PAGO: un único pago por orden (UNIQUE id_orden => relación 1:0..1)
-- ---------------------------------------------------------------------
CREATE TABLE pago (
  id_pago     INT UNSIGNED   NOT NULL AUTO_INCREMENT,
  id_orden    INT UNSIGNED   NOT NULL,
  fecha_hora  DATETIME       NOT NULL DEFAULT CURRENT_TIMESTAMP,
  importe     DECIMAL(10,2)  NOT NULL,
  metodo      ENUM('EFECTIVO','TARJETA','TRANSFERENCIA') NOT NULL,
  CONSTRAINT pk_pago       PRIMARY KEY (id_pago),
  CONSTRAINT uq_pago_orden UNIQUE (id_orden),
  CONSTRAINT fk_pago_orden FOREIGN KEY (id_orden)
             REFERENCES orden (id_orden)
             ON UPDATE RESTRICT ON DELETE RESTRICT,
  CONSTRAINT ck_pago_importe CHECK (importe > 0)
) ENGINE = InnoDB;

CREATE INDEX ix_pago_fecha ON pago (fecha_hora);
