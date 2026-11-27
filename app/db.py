"""Capa de acceso a datos: conexión y ejecución segura (siempre parametrizada)."""
from __future__ import annotations

from typing import Any, Sequence

import mysql.connector
from mysql.connector import errorcode

from config import ConfigBD


class ErrorNegocio(Exception):
    """Error comprensible para el usuario (regla de negocio o de acceso)."""


_MENSAJES = {
    errorcode.ER_DUP_ENTRY: "El registro ya existe (dato duplicado).",
    errorcode.ER_ROW_IS_REFERENCED_2: "No se puede eliminar: hay registros relacionados.",
    errorcode.ER_NO_REFERENCED_ROW_2: "El registro relacionado no existe.",
    errorcode.ER_TABLEACCESS_DENIED_ERROR: "La cuenta de la aplicación no tiene permiso para esa operación.",
    errorcode.ER_DBACCESS_DENIED_ERROR: "La cuenta de la aplicación no tiene acceso a esa base de datos.",
    errorcode.ER_ACCESS_DENIED_ERROR: "Usuario o contraseña incorrectos.",
    errorcode.ER_SPECIFIC_ACCESS_DENIED_ERROR: "La cuenta de la aplicación no tiene privilegios administrativos.",
    errorcode.ER_PROCACCESS_DENIED_ERROR: "La cuenta de la aplicación no puede ejecutar esa rutina.",
    errorcode.CR_CONN_HOST_ERROR: "No se pudo conectar con el servidor de base de datos.",
    3819: "Un dato no cumple las reglas de la base de datos (restricción CHECK).",  # MySQL
    4025: "Un dato no cumple las reglas de la base de datos (restricción CHECK).",  # MariaDB
}


def traducir_error(err: mysql.connector.Error) -> ErrorNegocio:
    if err.errno == 1644:  # SIGNAL SQLSTATE '45000' desde procedimientos/triggers
        return ErrorNegocio(err.msg)
    return ErrorNegocio(_MENSAJES.get(err.errno, f"Error de base de datos ({err.errno}): {err.msg}"))


class BaseDatos:
    """Envuelve la conexión. autocommit=True: cada procedimiento maneja su
    propia transacción (START TRANSACTION / COMMIT / ROLLBACK)."""

    def __init__(self, cfg: ConfigBD):
        self._cfg = cfg
        self._cn = None

    def conectar(self) -> None:
        try:
            self._cn = mysql.connector.connect(
                host=self._cfg.host, port=self._cfg.puerto, user=self._cfg.usuario,
                password=self._cfg.contrasena, database=self._cfg.base,
                autocommit=True, charset="utf8mb4", collation="utf8mb4_unicode_ci",
                use_pure=True)
        except mysql.connector.Error as e:
            raise traducir_error(e) from e

    def cerrar(self) -> None:
        if self._cn is not None and self._cn.is_connected():
            self._cn.close()

    @property
    def usuario_actual(self) -> str:
        return self.consultar_uno("SELECT CURRENT_USER() AS u")["u"]

    def _asegurar(self) -> None:
        if self._cn is None:
            self.conectar()
        elif not self._cn.is_connected():
            self._cn.reconnect(attempts=2, delay=1)

    def consultar(self, sql: str, params: Sequence[Any] = ()) -> list[dict]:
        self._asegurar()
        try:
            cur = self._cn.cursor(dictionary=True)
            cur.execute(sql, tuple(params))
            filas = cur.fetchall()
            cur.close()
            return filas
        except mysql.connector.Error as e:
            raise traducir_error(e) from e

    def consultar_uno(self, sql: str, params: Sequence[Any] = ()) -> dict | None:
        filas = self.consultar(sql, params)
        return filas[0] if filas else None

    def llamar(self, nombre: str, args: Sequence[Any] = ()) -> tuple:
        """Ejecuta un procedimiento almacenado y devuelve sus argumentos
        (incluidos los OUT). Si el procedimiento lanza SIGNAL se eleva ErrorNegocio."""
        self._asegurar()
        try:
            cur = self._cn.cursor()
            resultado = cur.callproc(nombre, tuple(args))
            for _ in cur.stored_results():
                pass
            cur.close()
            return tuple(resultado)
        except mysql.connector.Error as e:
            raise traducir_error(e) from e
