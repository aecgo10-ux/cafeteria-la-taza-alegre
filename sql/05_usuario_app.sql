-- =====================================================================
-- 05_usuario_app.sql  ·  Cuenta exclusiva de la aplicación (mínimo privilegio)
-- Ejecutar como administrador. ANTES de ejecutar, reemplace
-- <ESCRIBA_AQUI_UNA_CONTRASENA> por una contraseña de prueba propia.
-- No guarde este archivo con la contraseña real en el repositorio.
-- =====================================================================
SET NAMES utf8mb4;

DROP USER IF EXISTS 'cafeteria_app'@'localhost';
CREATE USER 'cafeteria_app'@'localhost'
  IDENTIFIED BY '<ESCRIBA_AQUI_UNA_CONTRASENA>';

-- La cuenta NO tiene permisos sobre las tablas base.
-- Solo puede LEER vistas y EJECUTAR procedimientos/funciones del proyecto.
-- Los procedimientos y vistas usan SQL SECURITY DEFINER, por lo que las
-- reglas de negocio se aplican siempre y no pueden saltarse con SQL directo.

GRANT EXECUTE ON cafeteria_taza_alegre.* TO 'cafeteria_app'@'localhost';

GRANT SELECT ON cafeteria_taza_alegre.vw_categorias         TO 'cafeteria_app'@'localhost';
GRANT SELECT ON cafeteria_taza_alegre.vw_catalogo           TO 'cafeteria_app'@'localhost';
GRANT SELECT ON cafeteria_taza_alegre.vw_orden_resumen      TO 'cafeteria_app'@'localhost';
GRANT SELECT ON cafeteria_taza_alegre.vw_orden_detalle      TO 'cafeteria_app'@'localhost';
GRANT SELECT ON cafeteria_taza_alegre.vw_ordenes_pendientes TO 'cafeteria_app'@'localhost';
GRANT SELECT ON cafeteria_taza_alegre.vw_ingresos_diarios   TO 'cafeteria_app'@'localhost';
GRANT SELECT ON cafeteria_taza_alegre.vw_productos_vendidos TO 'cafeteria_app'@'localhost';

FLUSH PRIVILEGES;

-- Evidencia (P02)
SHOW GRANTS FOR 'cafeteria_app'@'localhost';
