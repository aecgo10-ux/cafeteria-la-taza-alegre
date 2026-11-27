"""Servicios del negocio. Escrituras -> procedimientos almacenados.
Lecturas e informes -> vistas y funciones almacenadas. Todo parametrizado."""
from __future__ import annotations

from datetime import date
from decimal import Decimal

from db import BaseDatos, ErrorNegocio
from modelos import Categoria, Orden, Producto, ESTADOS, MODALIDADES, METODOS_PAGO


class ServicioBase:
    def __init__(self, bd: BaseDatos):
        self.bd = bd


class ServicioCategorias(ServicioBase):
    def crear(self, c: Categoria) -> int:
        c.validar()
        return self.bd.llamar("sp_categoria_insertar", (c.nombre.strip(), 0))[1]

    def actualizar(self, id_categoria: int, nombre: str) -> None:
        Categoria(nombre).validar()
        self.bd.llamar("sp_categoria_actualizar", (id_categoria, nombre.strip()))

    def cambiar_estado(self, id_categoria: int, activa: bool) -> None:
        self.bd.llamar("sp_categoria_cambiar_estado", (id_categoria, 1 if activa else 0))

    def listar(self) -> list[dict]:
        return self.bd.consultar("SELECT * FROM vw_categorias ORDER BY id_categoria")

    def obtener(self, id_categoria: int) -> dict | None:
        return self.bd.consultar_uno("SELECT * FROM vw_categorias WHERE id_categoria = %s", (id_categoria,))

    def buscar(self, texto: str) -> list[dict]:
        return self.bd.consultar("SELECT * FROM vw_categorias WHERE nombre LIKE %s ORDER BY nombre",
                                 (f"%{texto}%",))


class ServicioProductos(ServicioBase):
    def crear(self, p: Producto) -> int:
        p.validar()
        return self.bd.llamar("sp_producto_insertar",
                              (p.nombre.strip(), p.descripcion.strip(), p.id_categoria, p.precio, 0))[4]

    def actualizar(self, p: Producto) -> None:
        p.validar()
        self.bd.llamar("sp_producto_actualizar",
                       (p.id_producto, p.nombre.strip(), p.descripcion.strip(), p.id_categoria, p.precio))

    def cambiar_disponibilidad(self, id_producto: int, disponible: bool) -> None:
        self.bd.llamar("sp_producto_cambiar_disponibilidad", (id_producto, 1 if disponible else 0))

    def listar(self, solo_vendibles: bool = False) -> list[dict]:
        sql = "SELECT * FROM vw_catalogo"
        if solo_vendibles:
            sql += " WHERE se_puede_vender = 1"
        return self.bd.consultar(sql + " ORDER BY categoria, nombre")

    def obtener(self, id_producto: int) -> dict | None:
        return self.bd.consultar_uno("SELECT * FROM vw_catalogo WHERE id_producto = %s", (id_producto,))

    def buscar(self, texto: str) -> list[dict]:
        return self.bd.consultar(
            "SELECT * FROM vw_catalogo WHERE nombre LIKE %s OR descripcion LIKE %s ORDER BY nombre",
            (f"%{texto}%", f"%{texto}%"))


class ServicioOrdenes(ServicioBase):
    def crear(self, o: Orden) -> int:
        o.validar()
        res = self.bd.llamar("sp_orden_crear", (o.modalidad, o.mesa, o.items_json(), 0))
        if not res[3]:
            raise ErrorNegocio("La orden no se pudo registrar.")
        return res[3]

    def actualizar(self, o: Orden) -> None:
        o.validar()
        self.bd.llamar("sp_orden_actualizar", (o.id_orden, o.modalidad, o.mesa, o.items_json()))

    def cambiar_estado(self, id_orden: int, nuevo_estado: str) -> None:
        if nuevo_estado not in ESTADOS:
            raise ErrorNegocio("Estado desconocido.")
        self.bd.llamar("sp_orden_cambiar_estado", (id_orden, nuevo_estado))

    def resumen(self, id_orden: int) -> dict | None:
        return self.bd.consultar_uno("SELECT * FROM vw_orden_resumen WHERE id_orden = %s", (id_orden,))

    def detalle(self, id_orden: int) -> list[dict]:
        return self.bd.consultar(
            "SELECT * FROM vw_orden_detalle WHERE id_orden = %s ORDER BY nombre_producto", (id_orden,))

    def total(self, id_orden: int) -> Decimal | None:
        fila = self.bd.consultar_uno("SELECT fn_total_orden(%s) AS total", (id_orden,))
        return fila["total"] if fila else None

    def pendientes(self) -> list[dict]:
        return self.bd.consultar("SELECT * FROM vw_ordenes_pendientes ORDER BY fecha_hora")

    def buscar(self, id_orden: int | None = None, fecha: date | None = None,
               estado: str | None = None, modalidad: str | None = None) -> list[dict]:
        # Los nombres de columna son fijos; solo los VALORES van como parámetros.
        condiciones, params = [], []
        if id_orden is not None:
            condiciones.append("id_orden = %s"); params.append(id_orden)
        if fecha is not None:
            condiciones.append("fecha = %s"); params.append(fecha)
        if estado:
            if estado not in ESTADOS:
                raise ErrorNegocio("Estado desconocido.")
            condiciones.append("estado = %s"); params.append(estado)
        if modalidad:
            if modalidad not in MODALIDADES:
                raise ErrorNegocio("Modalidad desconocida.")
            condiciones.append("modalidad = %s"); params.append(modalidad)
        sql = "SELECT * FROM vw_orden_resumen"
        if condiciones:
            sql += " WHERE " + " AND ".join(condiciones)
        return self.bd.consultar(sql + " ORDER BY fecha_hora DESC", params)


class ServicioPagos(ServicioBase):
    def registrar(self, id_orden: int, importe: Decimal, metodo: str) -> int:
        if metodo not in METODOS_PAGO:
            raise ErrorNegocio("El método de pago debe ser EFECTIVO, TARJETA o TRANSFERENCIA.")
        res = self.bd.llamar("sp_pago_registrar", (id_orden, importe, metodo, 0))
        if not res[3]:
            raise ErrorNegocio("El pago no se pudo registrar.")
        return res[3]


class ServicioInformes(ServicioBase):
    def ingresos_dia(self, dia: date) -> Decimal:
        return self.bd.consultar_uno("SELECT fn_ingresos_dia(%s) AS t", (dia,))["t"]

    def ingresos_periodo(self, desde: date, hasta: date) -> tuple[Decimal, list[dict]]:
        if desde > hasta:
            raise ErrorNegocio("La fecha inicial no puede ser posterior a la final.")
        total = self.bd.consultar_uno("SELECT fn_ingresos_periodo(%s, %s) AS t", (desde, hasta))["t"]
        dias = self.bd.consultar(
            "SELECT * FROM vw_ingresos_diarios WHERE fecha BETWEEN %s AND %s ORDER BY fecha", (desde, hasta))
        return total, dias

    def productos_vendidos(self, desde: date, hasta: date) -> list[dict]:
        if desde > hasta:
            raise ErrorNegocio("La fecha inicial no puede ser posterior a la final.")
        return self.bd.consultar(
            """SELECT id_producto, nombre_producto,
                      CAST(SUM(cantidad) AS UNSIGNED) AS cantidad, SUM(importe) AS importe
                 FROM vw_productos_vendidos
                WHERE fecha BETWEEN %s AND %s
                GROUP BY id_producto, nombre_producto
                ORDER BY cantidad DESC, importe DESC""", (desde, hasta))
