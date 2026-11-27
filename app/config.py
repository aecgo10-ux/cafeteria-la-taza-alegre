"""Carga de la configuración de conexión.

Prioridad: variables de entorno  >  archivo config.ini local  >  valores por defecto.
La contraseña NUNCA se guarda en el repositorio: se toma de la variable de
entorno CAFE_DB_PASSWORD o se pide al iniciar (sin mostrarla en pantalla).
"""
from __future__ import annotations

import configparser
import getpass
import os
from dataclasses import dataclass
from pathlib import Path

RUTA_CONFIG = Path(__file__).resolve().parent.parent / "config.ini"


@dataclass(frozen=True)
class ConfigBD:
    host: str
    puerto: int
    usuario: str
    base: str
    contrasena: str

    def __repr__(self) -> str:  # nunca imprimir la contraseña
        return (f"ConfigBD(host={self.host!r}, puerto={self.puerto}, "
                f"usuario={self.usuario!r}, base={self.base!r}, contrasena='***')")


def cargar_config(ruta: Path = RUTA_CONFIG, pedir_contrasena: bool = True) -> ConfigBD:
    ini = configparser.ConfigParser()
    if ruta.exists():
        ini.read(ruta, encoding="utf-8")
    sec = ini["mysql"] if ini.has_section("mysql") else {}

    host = os.getenv("CAFE_DB_HOST", sec.get("host", "localhost"))
    puerto = int(os.getenv("CAFE_DB_PORT", sec.get("port", "3306")))
    usuario = os.getenv("CAFE_DB_USER", sec.get("user", "cafeteria_app"))
    base = os.getenv("CAFE_DB_NAME", sec.get("database", "cafeteria_taza_alegre"))
    contrasena = os.getenv("CAFE_DB_PASSWORD")

    if usuario.lower() == "root":
        raise SystemExit("Por seguridad el programa no se conecta como 'root'. "
                         "Use la cuenta de aplicación 'cafeteria_app'.")

    if contrasena is None:
        if not pedir_contrasena:
            raise SystemExit("Falta la variable de entorno CAFE_DB_PASSWORD.")
        contrasena = getpass.getpass(f"Contraseña de la cuenta '{usuario}': ")

    return ConfigBD(host, puerto, usuario, base, contrasena)
