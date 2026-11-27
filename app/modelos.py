"""Entidades del dominio y validaciones previas (antes de llegar a la BD)."""
from __future__ import annotations

import json
from dataclasses import dataclass, field
from datetime import date
from decimal import Decimal, InvalidOperation

from db import ErrorNegocio

MODALIDADES = ("LOCAL", "LLEVAR")
ESTADOS = ("RECIBIDA", "EN_PREPARACION", "LISTA", "ENTREGADA", "CANCELADA")
SIGUIENTE_ESTADO = {"RECIBIDA": "EN_PREPARACION", "EN_PREPARACION": "LISTA", "LISTA": "ENTREGADA"}
METODOS_PAGO = ("EFECTIVO", "TARJETA", "TRANSFERENCIA")


def a_decimal(valor: str, campo: str = "importe") -> Decimal:
    try:
        d = Decimal(str(valor).strip().replace(",", "."))
    except (InvalidOperation, AttributeError):
        raise ErrorNegocio(f"El {campo} debe ser un número (ejemplo: 35.50).")
    if not d.is_finite():
        raise ErrorNegocio(f"El {campo} debe ser un número válido.")
    if d < 0:
        raise ErrorNegocio(f"El {campo} no puede ser negativo.")
    if d.as_tuple().exponent < -2:
        raise ErrorNegocio(f"El {campo} admite como máximo dos decimales.")
    return d.quantize(Decimal("0.01"))


def a_entero_positivo(valor: str, campo: str) -> int:
    try:
        n = int(str(valor).strip())
    except ValueError:
        raise ErrorNegocio(f"La {campo} debe ser un número entero.")
    if n <= 0:
        raise ErrorNegocio(f"La {campo} debe ser mayor que cero.")
    return n


def a_fecha(valor: str) -> date:
    try:
        return date.fromisoformat(str(valor).strip())
    except ValueError:
        raise ErrorNegocio("La fecha debe tener el formato AAAA-MM-DD (ejemplo: 2026-11-24).")


@dataclass
class Categoria:
    nombre: str
    id_categoria: int | None = None
    activa: bool = True

    def validar(self) -> None:
        if not self.nombre or not self.nombre.strip():
            raise ErrorNegocio("El nombre de la categoría es obligatorio.")
        if len(self.nombre.strip()) > 60:
            raise ErrorNegocio("El nombre de la categoría admite máximo 60 caracteres.")


@dataclass
class Producto:
    nombre: str
    descripcion: str
    id_categoria: int
    precio: Decimal
    id_producto: int | None = None
    disponible: bool = True

    def validar(self) -> None:
        if not self.nombre or not self.nombre.strip():
            raise ErrorNegocio("El nombre del producto es obligatorio.")
        if not self.descripcion or not self.descripcion.strip():
            raise ErrorNegocio("La descripción del producto es obligatoria.")
        if len(self.nombre.strip()) > 80 or len(self.descripcion.strip()) > 200:
            raise ErrorNegocio("Nombre (máx. 80) o descripción (máx. 200) demasiado largos.")
        if self.precio is None:
            raise ErrorNegocio("El precio del producto es obligatorio.")
        if self.precio < 0:
            raise ErrorNegocio("El precio no puede ser negativo.")


@dataclass
class ItemOrden:
    id_producto: int
    cantidad: int
    nombre: str = ""
    precio: Decimal = Decimal("0")

    @property
    def subtotal(self) -> Decimal:
        return self.precio * self.cantidad


@dataclass
class Orden:
    modalidad: str
    mesa: int | None = None
    items: list[ItemOrden] = field(default_factory=list)
    id_orden: int | None = None

    def agregar(self, item: ItemOrden) -> None:
        for it in self.items:          # mismo producto: se acumula la cantidad
            if it.id_producto == item.id_producto:
                it.cantidad += item.cantidad
                return
        self.items.append(item)

    def quitar(self, id_producto: int) -> None:
        self.items = [i for i in self.items if i.id_producto != id_producto]

    @property
    def total_estimado(self) -> Decimal:
        return sum((i.subtotal for i in self.items), Decimal("0.00"))

    def validar(self) -> None:
        if self.modalidad not in MODALIDADES:
            raise ErrorNegocio("La modalidad debe ser LOCAL o LLEVAR.")
        if self.modalidad == "LOCAL" and (self.mesa is None or self.mesa <= 0):
            raise ErrorNegocio("Para consumir en el local se debe indicar un número de mesa válido.")
        if self.modalidad == "LLEVAR":
            self.mesa = None
        if not self.items:
            raise ErrorNegocio("La orden debe incluir al menos un producto.")
        for it in self.items:
            if it.cantidad <= 0:
                raise ErrorNegocio("La cantidad de cada producto debe ser mayor que cero.")

    def items_json(self) -> str:
        return json.dumps([{"id_producto": i.id_producto, "cantidad": i.cantidad} for i in self.items])
