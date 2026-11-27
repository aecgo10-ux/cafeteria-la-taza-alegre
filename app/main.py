"""Cafetería La Taza Alegre · Programa de consola (CLI)

Ejecutar:  python app/main.py
"""
from __future__ import annotations

import sys
from datetime import date
from decimal import Decimal

from config import cargar_config
from db import BaseDatos, ErrorNegocio
from modelos import (Categoria, ItemOrden, Orden, Producto, ESTADOS, METODOS_PAGO,
                     SIGUIENTE_ESTADO, a_decimal, a_entero_positivo, a_fecha)
from servicios import (ServicioCategorias, ServicioInformes, ServicioOrdenes,
                       ServicioPagos, ServicioProductos)

LINEA = "-" * 72


# ---------------------------------------------------------------------------
# Utilidades de consola
# ---------------------------------------------------------------------------
class Consola:
    @staticmethod
    def pedir(msg: str, obligatorio: bool = True, defecto: str | None = None) -> str:
        sufijo = f" [{defecto}]" if defecto not in (None, "") else ""
        while True:
            v = input(f"{msg}{sufijo}: ").strip()
            if not v and defecto is not None:
                return str(defecto)
            if v or not obligatorio:
                return v
            print("  ! Este dato es obligatorio.")

    @staticmethod
    def confirmar(msg: str) -> bool:
        return input(f"{msg} (s/n): ").strip().lower() in ("s", "si", "sí")

    @staticmethod
    def elegir(msg: str, opciones: tuple[str, ...]) -> str:
        for i, o in enumerate(opciones, 1):
            print(f"   {i}. {o}")
        while True:
            v = input(f"{msg}: ").strip()
            if v.isdigit() and 1 <= int(v) <= len(opciones):
                return opciones[int(v) - 1]
            if v.upper() in opciones:
                return v.upper()
            print("  ! Opción no válida.")

    @staticmethod
    def tabla(filas: list[dict], columnas: list[tuple[str, str]]) -> None:
        if not filas:
            print("  (sin resultados)")
            return
        def fmt(v):
            if v is None:
                return "-"
            if isinstance(v, Decimal):
                return f"{v:,.2f}"
            return str(v)
        anchos = [max(len(t), *(len(fmt(f.get(c))) for f in filas)) for c, t in columnas]
        print("  " + " | ".join(t.ljust(a) for (c, t), a in zip(columnas, anchos)))
        print("  " + "-+-".join("-" * a for a in anchos))
        for f in filas:
            print("  " + " | ".join(fmt(f.get(c)).ljust(a) for (c, _), a in zip(columnas, anchos)))

    @staticmethod
    def ok(msg: str) -> None:
        print(f"\n  ✔ {msg}")

    @staticmethod
    def error(msg: str) -> None:
        print(f"\n  ✖ No se pudo completar la operación: {msg}")


C = Consola


# ---------------------------------------------------------------------------
# Aplicación
# ---------------------------------------------------------------------------
class AppCafeteria:
    def __init__(self, bd: BaseDatos):
        self.bd = bd
        self.categorias = ServicioCategorias(bd)
        self.productos = ServicioProductos(bd)
        self.ordenes = ServicioOrdenes(bd)
        self.pagos = ServicioPagos(bd)
        self.informes = ServicioInformes(bd)

    # ---- ciclo de menú genérico ------------------------------------------
    def _menu(self, titulo: str, opciones: list[tuple[str, callable]]) -> None:
        while True:
            print(f"\n{LINEA}\n  {titulo}\n{LINEA}")
            for i, (txt, _) in enumerate(opciones, 1):
                print(f"  {i}. {txt}")
            print("  0. Volver" if titulo != "MENÚ PRINCIPAL" else "  0. Salir")
            op = input("Seleccione una opción: ").strip()
            if op == "0":
                return
            if not op.isdigit() or not 1 <= int(op) <= len(opciones):
                print("  ! Opción no válida.")
                continue
            try:
                opciones[int(op) - 1][1]()
            except ErrorNegocio as e:
                C.error(str(e))
            except (KeyboardInterrupt, EOFError):
                raise
            except Exception as e:  # noqa: BLE001 - nunca dejar caer el programa
                C.error(f"error inesperado ({type(e).__name__}): {e}")

    def ejecutar(self) -> None:
        print(f"\n  Conectado como {self.bd.usuario_actual}")
        self._menu("MENÚ PRINCIPAL", [
            ("Categorías", self.menu_categorias),
            ("Productos (catálogo)", self.menu_productos),
            ("Crear orden", self.crear_orden),
            ("Consultar / buscar órdenes", self.menu_consultas_ordenes),
            ("Corregir orden (solo RECIBIDA)", self.corregir_orden),
            ("Actualizar estado de una orden", self.cambiar_estado),
            ("Registrar pago", self.registrar_pago),
            ("Informes", self.menu_informes),
        ])
        print("\n  Hasta luego.\n")

    # ---- CATEGORÍAS --------------------------------------------------------
    def menu_categorias(self):
        self._menu("CATEGORÍAS", [
            ("Listar categorías", self.listar_categorias),
            ("Registrar categoría", self.alta_categoria),
            ("Buscar categoría", self.buscar_categoria),
            ("Modificar nombre", self.modificar_categoria),
            ("Desactivar / reactivar", self.estado_categoria),
        ])

    _COLS_CAT = [("id_categoria", "ID"), ("nombre", "Nombre"), ("activa", "Activa"),
                 ("total_productos", "Productos"), ("productos_disponibles", "Disponibles")]

    def listar_categorias(self):
        C.tabla(self.categorias.listar(), self._COLS_CAT)

    def alta_categoria(self):
        nombre = C.pedir("Nombre de la categoría")
        nuevo = self.categorias.crear(Categoria(nombre))
        C.ok(f"Categoría registrada con ID {nuevo}.")
        C.tabla([self.categorias.obtener(nuevo)], self._COLS_CAT)

    def buscar_categoria(self):
        C.tabla(self.categorias.buscar(C.pedir("Texto a buscar")), self._COLS_CAT)

    def modificar_categoria(self):
        self.listar_categorias()
        idc = a_entero_positivo(C.pedir("ID de la categoría"), "ID")
        actual = self.categorias.obtener(idc)
        if not actual:
            raise ErrorNegocio("La categoría indicada no existe.")
        self.categorias.actualizar(idc, C.pedir("Nuevo nombre", defecto=actual["nombre"]))
        C.ok("Categoría actualizada.")

    def estado_categoria(self):
        self.listar_categorias()
        idc = a_entero_positivo(C.pedir("ID de la categoría"), "ID")
        activa = C.confirmar("¿Dejarla ACTIVA? (n = desactivar)")
        self.categorias.cambiar_estado(idc, activa)
        C.ok("Categoría " + ("activada." if activa else
             "desactivada. Sus productos ya no podrán agregarse a órdenes nuevas; el historial se conserva."))

    # ---- PRODUCTOS ---------------------------------------------------------
    def menu_productos(self):
        self._menu("PRODUCTOS", [
            ("Ver catálogo completo", lambda: self.listar_productos(False)),
            ("Ver productos disponibles para vender", lambda: self.listar_productos(True)),
            ("Buscar producto", self.buscar_producto),
            ("Registrar producto", self.alta_producto),
            ("Modificar producto (nombre, descripción, categoría, precio)", self.modificar_producto),
            ("Desactivar / reactivar producto", self.disponibilidad_producto),
        ])

    _COLS_PROD = [("id_producto", "ID"), ("nombre", "Producto"), ("categoria", "Categoría"),
                  ("precio", "Precio"), ("disponible", "Disp."), ("se_puede_vender", "Vendible"),
                  ("descripcion", "Descripción")]

    def listar_productos(self, solo_vendibles: bool):
        C.tabla(self.productos.listar(solo_vendibles), self._COLS_PROD)

    def buscar_producto(self):
        C.tabla(self.productos.buscar(C.pedir("Texto a buscar")), self._COLS_PROD)

    def _pedir_producto(self, base: dict | None = None) -> Producto:
        b = base or {}
        nombre = C.pedir("Nombre", defecto=b.get("nombre"))
        desc = C.pedir("Descripción breve", defecto=b.get("descripcion"))
        self.listar_categorias()
        idc = a_entero_positivo(C.pedir("ID de categoría", defecto=b.get("id_categoria")), "categoría")
        precio = a_decimal(C.pedir("Precio vigente", defecto=b.get("precio")), "precio")
        return Producto(nombre, desc, idc, precio, b.get("id_producto"))

    def alta_producto(self):
        p = self._pedir_producto()
        nuevo = self.productos.crear(p)
        C.ok(f"Producto registrado con ID {nuevo}.")
        C.tabla([self.productos.obtener(nuevo)], self._COLS_PROD)

    def modificar_producto(self):
        idp = a_entero_positivo(C.pedir("ID del producto"), "ID")
        actual = self.productos.obtener(idp)
        if not actual:
            raise ErrorNegocio("El producto indicado no existe.")
        C.tabla([actual], self._COLS_PROD)
        p = self._pedir_producto(actual)
        self.productos.actualizar(p)
        C.ok("Producto actualizado. Las órdenes ya confirmadas conservan su precio acordado.")
        C.tabla([self.productos.obtener(idp)], self._COLS_PROD)

    def disponibilidad_producto(self):
        idp = a_entero_positivo(C.pedir("ID del producto"), "ID")
        disp = C.confirmar("¿Dejarlo DISPONIBLE? (n = desactivar)")
        self.productos.cambiar_disponibilidad(idp, disp)
        C.ok("Producto " + ("disponible." if disp else "desactivado; ya no se ofrece en órdenes nuevas."))

    # ---- ÓRDENES -----------------------------------------------------------
    def _capturar_items(self, orden: Orden) -> None:
        vendibles = {p["id_producto"]: p for p in self.productos.listar(True)}
        print("\n  Productos disponibles:")
        C.tabla(list(vendibles.values()), self._COLS_PROD[:4])
        while True:
            self._mostrar_borrador(orden)
            print("  [A] Agregar  [Q] Quitar  [L] Ver catálogo  [C] Continuar  [X] Cancelar")
            op = input("  Opción: ").strip().upper()
            if op == "L":
                C.tabla(list(vendibles.values()), self._COLS_PROD[:4])
            elif op == "A":
                try:
                    idp = a_entero_positivo(C.pedir("ID del producto"), "ID")
                    if idp not in vendibles:
                        raise ErrorNegocio("Ese producto no existe o está desactivado.")
                    cant = a_entero_positivo(C.pedir("Cantidad"), "cantidad")
                    p = vendibles[idp]
                    orden.agregar(ItemOrden(idp, cant, p["nombre"], p["precio"]))
                except ErrorNegocio as e:
                    print(f"  ! {e}")
            elif op == "Q":
                try:
                    orden.quitar(a_entero_positivo(C.pedir("ID del producto a quitar"), "ID"))
                except ErrorNegocio as e:
                    print(f"  ! {e}")
            elif op == "C":
                return
            elif op == "X":
                raise ErrorNegocio("Captura cancelada por el usuario; no se guardó nada.")

    @staticmethod
    def _mostrar_borrador(o: Orden) -> None:
        print(f"\n  Borrador · {o.modalidad}" + (f" · Mesa {o.mesa}" if o.mesa else ""))
        filas = [{"id": i.id_producto, "p": i.nombre, "c": i.cantidad, "pu": i.precio, "s": i.subtotal}
                 for i in o.items]
        C.tabla(filas, [("id", "ID"), ("p", "Producto"), ("c", "Cant."), ("pu", "Precio"), ("s", "Subtotal")])
        print(f"  Total estimado: {o.total_estimado:,.2f}")

    def _pedir_modalidad(self, orden: Orden | None = None) -> tuple[str, int | None]:
        print("  Modalidad:")
        mod = C.elegir("Seleccione", ("LOCAL", "LLEVAR"))
        mesa = None
        if mod == "LOCAL":
            mesa = a_entero_positivo(C.pedir("Número de mesa",
                                             defecto=orden.mesa if orden and orden.mesa else None), "mesa")
        return mod, mesa

    def crear_orden(self):
        print("\n  NUEVA ORDEN")
        mod, mesa = self._pedir_modalidad()
        orden = Orden(mod, mesa)
        self._capturar_items(orden)
        orden.validar()
        self._mostrar_borrador(orden)
        if not C.confirmar("¿Confirmar la orden? Se aplicará el precio vigente del catálogo"):
            raise ErrorNegocio("Orden no confirmada; no se guardó nada.")
        nuevo = self.ordenes.crear(orden)
        C.ok(f"Orden #{nuevo} registrada en estado RECIBIDA.")
        self.mostrar_orden(nuevo)

    def corregir_orden(self):
        ido = a_entero_positivo(C.pedir("Número de orden"), "orden")
        res = self.ordenes.resumen(ido)
        if not res:
            raise ErrorNegocio("La orden indicada no existe.")
        if res["estado"] != "RECIBIDA" or res["pagada"]:
            raise ErrorNegocio(f"La orden está {res['estado']}"
                               + (" y pagada" if res["pagada"] else "")
                               + "; ya no se puede editar.")
        orden = Orden(res["modalidad"], res["mesa"], id_orden=ido)
        for d in self.ordenes.detalle(ido):
            orden.items.append(ItemOrden(d["id_producto"], d["cantidad"], d["nombre_producto"], d["precio_unitario"]))
        if C.confirmar("¿Cambiar modalidad/mesa?"):
            orden.modalidad, orden.mesa = self._pedir_modalidad(orden)
        self._capturar_items(orden)
        orden.validar()
        self.ordenes.actualizar(orden)
        C.ok(f"Orden #{ido} corregida.")
        self.mostrar_orden(ido)

    def mostrar_orden(self, id_orden: int | None = None):
        if id_orden is None:
            id_orden = a_entero_positivo(C.pedir("Número de orden"), "orden")
        r = self.ordenes.resumen(id_orden)
        if not r:
            raise ErrorNegocio("La orden indicada no existe.")
        print(f"\n  ORDEN #{r['id_orden']}   Fecha: {r['fecha_hora']}   Modalidad: {r['modalidad']}"
              + (f"   Mesa: {r['mesa']}" if r["mesa"] else ""))
        print(f"  Estado: {r['estado']}   Cobro: {r['estado_cobro']}")
        C.tabla(self.ordenes.detalle(id_orden),
                [("nombre_producto", "Producto"), ("cantidad", "Cant."),
                 ("precio_unitario", "Precio aplicado"), ("subtotal", "Subtotal")])
        print(f"  TOTAL: {r['total']:,.2f}")
        if r["id_pago"]:
            print(f"  Pago #{r['id_pago']}: {r['pago_importe']:,.2f} · {r['pago_metodo']} · {r['pago_fecha']}")
        else:
            print("  Pago: PENDIENTE DE COBRO")

    _COLS_ORD = [("id_orden", "#"), ("fecha_hora", "Fecha"), ("modalidad", "Modalidad"), ("mesa", "Mesa"),
                 ("estado", "Estado"), ("estado_cobro", "Cobro"), ("piezas", "Piezas"), ("total", "Total")]

    def menu_consultas_ordenes(self):
        self._menu("CONSULTAR ÓRDENES", [
            ("Ver detalle de una orden", self.mostrar_orden),
            ("Órdenes pendientes (recibidas, en preparación o listas)", self.listar_pendientes),
            ("Buscar por número", lambda: self._buscar(id_orden=a_entero_positivo(C.pedir("Número"), "orden"))),
            ("Buscar por fecha", lambda: self._buscar(fecha=a_fecha(C.pedir("Fecha AAAA-MM-DD",
                                                                              defecto=date.today().isoformat())))),
            ("Buscar por estado", lambda: self._buscar(estado=C.elegir("Estado", ESTADOS))),
            ("Buscar por modalidad", lambda: self._buscar(modalidad=C.elegir("Modalidad", ("LOCAL", "LLEVAR")))),
        ])

    def _buscar(self, **filtros):
        C.tabla(self.ordenes.buscar(**filtros), self._COLS_ORD)

    def listar_pendientes(self):
        C.tabla(self.ordenes.pendientes(), self._COLS_ORD)

    def cambiar_estado(self):
        self.listar_pendientes()
        ido = a_entero_positivo(C.pedir("Número de orden"), "orden")
        r = self.ordenes.resumen(ido)
        if not r:
            raise ErrorNegocio("La orden indicada no existe.")
        sugerido = SIGUIENTE_ESTADO.get(r["estado"])
        print(f"  Estado actual: {r['estado']}" + (f"  → siguiente: {sugerido}" if sugerido else ""))
        nuevo = C.elegir("Nuevo estado", ESTADOS)
        self.ordenes.cambiar_estado(ido, nuevo)
        C.ok(f"Orden #{ido} ahora está {nuevo}.")

    def registrar_pago(self):
        ido = a_entero_positivo(C.pedir("Número de orden"), "orden")
        r = self.ordenes.resumen(ido)
        if not r:
            raise ErrorNegocio("No se puede pagar: la orden indicada no existe.")
        print(f"  Total a cobrar de la orden #{ido}: {r['total']:,.2f}   ({r['estado_cobro']})")
        importe = a_decimal(C.pedir("Importe recibido", defecto=r["total"]), "importe")
        metodo = C.elegir("Método de pago", METODOS_PAGO)
        id_pago = self.pagos.registrar(ido, importe, metodo)
        C.ok(f"Pago #{id_pago} registrado. La orden #{ido} quedó PAGADA.")

    # ---- INFORMES ----------------------------------------------------------
    def menu_informes(self):
        self._menu("INFORMES", [
            ("Ingresos de un día", self.inf_dia),
            ("Ingresos por intervalo de fechas", self.inf_periodo),
            ("Productos más vendidos en un periodo", self.inf_productos),
            ("Total de una orden", self.inf_total_orden),
            ("Órdenes pendientes", self.listar_pendientes),
        ])

    def _pedir_periodo(self) -> tuple[date, date]:
        hoy = date.today().isoformat()
        return a_fecha(C.pedir("Desde AAAA-MM-DD", defecto=hoy)), a_fecha(C.pedir("Hasta AAAA-MM-DD", defecto=hoy))

    def inf_dia(self):
        dia = a_fecha(C.pedir("Fecha AAAA-MM-DD", defecto=date.today().isoformat()))
        print(f"\n  Ingresos del {dia}: {self.informes.ingresos_dia(dia):,.2f}")

    def inf_periodo(self):
        d, h = self._pedir_periodo()
        total, dias = self.informes.ingresos_periodo(d, h)
        C.tabla(dias, [("fecha", "Fecha"), ("num_pagos", "Pagos"), ("efectivo", "Efectivo"),
                       ("tarjeta", "Tarjeta"), ("transferencia", "Transferencia"), ("total", "Total")])
        print(f"  TOTAL DEL PERIODO {d} a {h}: {total:,.2f}")

    def inf_productos(self):
        d, h = self._pedir_periodo()
        C.tabla(self.informes.productos_vendidos(d, h),
                [("id_producto", "ID"), ("nombre_producto", "Producto"),
                 ("cantidad", "Cantidad vendida"), ("importe", "Importe")])

    def inf_total_orden(self):
        ido = a_entero_positivo(C.pedir("Número de orden"), "orden")
        t = self.ordenes.total(ido)
        if t is None:
            raise ErrorNegocio("La orden indicada no existe.")
        print(f"\n  Total de la orden #{ido} (fn_total_orden): {t:,.2f}")


def main() -> int:
    for flujo in (sys.stdout, sys.stderr):
        try:
            flujo.reconfigure(encoding="utf-8", errors="replace")
        except (AttributeError, ValueError):
            pass
    print("=" * 72)
    print("   CAFETERÍA LA TAZA ALEGRE · Sistema de pedidos y ventas")
    print("=" * 72)
    try:
        cfg = cargar_config()
        bd = BaseDatos(cfg)
        bd.conectar()
    except ErrorNegocio as e:
        print(f"\n  ✖ No fue posible conectar: {e}")
        return 1
    try:
        AppCafeteria(bd).ejecutar()
    except (KeyboardInterrupt, EOFError):
        print("\n  Programa terminado.")
    finally:
        bd.cerrar()
    return 0


if __name__ == "__main__":
    sys.exit(main())
