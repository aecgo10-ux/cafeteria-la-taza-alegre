"""Ejecuta la matriz de pruebas P01–P22 con la CUENTA DE APLICACIÓN.

Requisitos: base preparada con sql/01..06 (datos de ejemplo recién cargados)
y la variable de entorno CAFE_DB_PASSWORD con la contraseña de 'cafeteria_app'.

    python pruebas/ejecutar_pruebas.py            # imprime y guarda la evidencia

La salida se guarda en docs/evidencias/salida_pruebas.txt (sin contraseñas).
"""
from __future__ import annotations

import io
import os
import subprocess
import sys
from contextlib import redirect_stdout
from datetime import date
from decimal import Decimal
from pathlib import Path

RAIZ = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(RAIZ / "app"))

import mysql.connector  # noqa: E402

from config import cargar_config  # noqa: E402
from db import BaseDatos, ErrorNegocio  # noqa: E402
from modelos import Categoria, ItemOrden, Orden, Producto  # noqa: E402
from servicios import (ServicioCategorias, ServicioInformes, ServicioOrdenes,  # noqa: E402
                       ServicioPagos, ServicioProductos)

RESULTADOS: list[tuple[str, str, str]] = []


def registrar(pid: str, aprobada: bool, evidencia: str) -> None:
    estado = "Aprobada" if aprobada else "No aprobada"
    RESULTADOS.append((pid, estado, evidencia))
    print(f"\n[{pid}] {estado}\n{evidencia}")


def espera_error(fn, *a, **k) -> str | None:
    try:
        fn(*a, **k)
    except ErrorNegocio as e:
        return str(e)
    return None


def ejecutar_cli(entrada: str) -> str:
    r = subprocess.run([sys.executable, str(RAIZ / "app" / "main.py")], input=entrada,
                       capture_output=True, text=True, encoding="utf-8", env=os.environ.copy(), timeout=60)
    return r.stdout + r.stderr


def main() -> None:
    cfg = cargar_config(pedir_contrasena=False)
    bd = BaseDatos(cfg)
    bd.conectar()
    cat, prod, ords = ServicioCategorias(bd), ServicioProductos(bd), ServicioOrdenes(bd)
    pagos, inf = ServicioPagos(bd), ServicioInformes(bd)
    base_hoy = inf.ingresos_dia(date.today())  # por si ya hubo pagos hoy antes de las pruebas

    # P01 ------------------------------------------------------------------
    salida = ejecutar_cli("0\n")
    ok = "Conectado como cafeteria_app@" in salida and "MENÚ PRINCIPAL" in salida
    registrar("P01", ok, "\n".join(l for l in salida.splitlines()[:16]))

    # P02 ------------------------------------------------------------------
    ev = [f"CURRENT_USER() = {bd.usuario_actual}"]
    import re
    ev += ["  " + re.sub(r"(IDENTIFIED BY (PASSWORD )?)'[^']*'", r"\1'***'", list(g.values())[0])
           for g in bd.consultar("SHOW GRANTS")]
    intentos = {
        "Leer otra base (mysql.user)": "SELECT user FROM mysql.user",
        "Leer tabla base sin vista (producto)": "SELECT * FROM producto",
        "Modificar tabla base directamente": "UPDATE orden SET pagada = 1 WHERE id_orden = 7",
        "Acción administrativa (CREATE USER)": "CREATE USER 'intruso'@'%' IDENTIFIED BY 'x'",
        "Acción administrativa (DROP DATABASE)": "DROP DATABASE cafeteria_taza_alegre",
        "Crear otra base": "CREATE DATABASE otra_base",
    }
    denegados = 0
    for nombre, sql in intentos.items():
        msg = espera_error(bd.consultar, sql)
        denegados += msg is not None
        ev.append(f"  {nombre}: {'DENEGADO -> ' + msg if msg else 'PERMITIDO (!)'}")
    try:
        mysql.connector.connect(host=cfg.host, port=cfg.puerto, user=cfg.usuario,
                                password=cfg.contrasena, database="mysql").close()
        ev.append("  Conexión a base 'mysql': PERMITIDA (!)")
        otra = False
    except mysql.connector.Error as e:
        ev.append(f"  Conexión a base 'mysql': DENEGADA -> {e.msg}")
        otra = True
    acceso_ok = len(prod.listar()) > 0
    ev.append(f"  Acceso al proyecto (vw_catalogo): {'OK' if acceso_ok else 'FALLA'}")
    registrar("P02", denegados == len(intentos) and otra and acceso_ok and "root" not in bd.usuario_actual,
              "\n".join(ev))

    # P03 ------------------------------------------------------------------
    idc = cat.crear(Categoria("Postres"))
    dup = espera_error(cat.crear, Categoria("Postres"))
    encontrada = cat.buscar("Postres")
    registrar("P03", len(encontrada) == 1 and dup is not None,
              f"sp_categoria_insertar -> id {idc}; búsqueda: {encontrada}\n"
              f"  Segundo intento con el mismo nombre: {dup}")

    # P04 ------------------------------------------------------------------
    idp = prod.crear(Producto("Pay de queso", "Rebanada de pay de queso horneado", idc, Decimal("42.00")))
    antes = prod.obtener(idp)["precio"]
    prod.actualizar(Producto("Pay de queso", "Rebanada de pay de queso horneado", idc, Decimal("45.50"), idp))
    despues = prod.buscar("Pay de queso")
    registrar("P04", len(despues) == 1 and despues[0]["precio"] == Decimal("45.50"),
              f"sp_producto_insertar -> id {idp}, precio {antes}; sp_producto_actualizar -> precio "
              f"{despues[0]['precio']}; registros con ese nombre: {len(despues)}")

    # P05 ------------------------------------------------------------------
    n0 = len(prod.listar())
    casos = {
        "sin nombre": Producto("", "desc", idc, Decimal("10")),
        "sin descripción": Producto("Galleta", "  ", idc, Decimal("10")),
        "precio negativo": Producto("Galleta", "Galleta de avena", idc, Decimal("-5")),
        "categoría inexistente": Producto("Galleta", "Galleta de avena", 9999, Decimal("10")),
    }
    ev = [f"  {k}: {espera_error(prod.crear, v)}" for k, v in casos.items()]
    # también directo al procedimiento, saltando la validación de Python
    ev.append("  precio negativo directo al SP: "
              + str(espera_error(bd.llamar, "sp_producto_insertar", ("Galleta", "x", idc, Decimal("-1"), 0))))
    n1 = len(prod.listar())
    registrar("P05", n0 == n1 and all("None" not in e for e in ev),
              "\n".join(ev) + f"\n  Productos antes/después: {n0}/{n1}")

    # P06 ------------------------------------------------------------------
    smoothie = prod.obtener(14)
    vendible = [p["id_producto"] for p in prod.listar(True)]
    err = espera_error(ords.crear, Orden("LLEVAR", None, [ItemOrden(14, 1)]))
    hist = [d for d in ords.detalle(3) if d["id_producto"] == 14]
    registrar("P06", 14 not in vendible and err is not None and hist and hist[0]["precio_unitario"] == Decimal("58.00"),
              f"  Producto 14 disponible={smoothie['disponible']}; en lista vendible: {14 in vendible}\n"
              f"  Intento de orden nueva: {err}\n"
              f"  Orden histórica #3 conserva: {hist[0]['nombre_producto']} x{hist[0]['cantidad']} "
              f"a {hist[0]['precio_unitario']}; total orden 3 = {ords.total(3)}")

    # P07 ------------------------------------------------------------------
    o7 = ords.crear(Orden("LOCAL", 6, [ItemOrden(2, 2), ItemOrden(9, 3)]))  # 2*48 + 3*28 = 180
    r = ords.resumen(o7)
    det = ords.detalle(o7)
    registrar("P07", r["modalidad"] == "LOCAL" and r["mesa"] == 6 and r["total"] == Decimal("180.00") and len(det) == 2,
              f"  Orden #{o7}: {r['modalidad']} mesa {r['mesa']} estado {r['estado']}\n"
              + "\n".join(f"  {d['nombre_producto']} x{d['cantidad']} @ {d['precio_unitario']} = {d['subtotal']}" for d in det)
              + f"\n  Total = {r['total']} (esperado 180.00)")

    # P08 ------------------------------------------------------------------
    o8 = ords.crear(Orden("LLEVAR", None, [ItemOrden(5, 1)]))
    r8 = ords.resumen(o8)
    registrar("P08", r8["modalidad"] == "LLEVAR" and r8["mesa"] is None,
              f"  Orden #{o8}: modalidad {r8['modalidad']}, mesa {r8['mesa']}, total {r8['total']}")

    # P09 ------------------------------------------------------------------
    n0 = len(ords.buscar())
    ev = [
        "  LOCAL sin mesa (Python): " + str(espera_error(ords.crear, Orden("LOCAL", None, [ItemOrden(1, 1)]))),
        "  LOCAL sin mesa (SP directo): " + str(espera_error(bd.llamar, "sp_orden_crear", ("LOCAL", None, '[{"id_producto":1,"cantidad":1}]', 0))),
        "  Sin productos (SP directo): " + str(espera_error(bd.llamar, "sp_orden_crear", ("LLEVAR", None, "[]", 0))),
        "  Cantidad cero (SP directo): " + str(espera_error(bd.llamar, "sp_orden_crear", ("LLEVAR", None, '[{"id_producto":1,"cantidad":0}]', 0))),
        "  Cantidad negativa (SP directo): " + str(espera_error(bd.llamar, "sp_orden_crear", ("LLEVAR", None, '[{"id_producto":1,"cantidad":-2}]', 0))),
        "  Cantidad negativa (Python): " + str(espera_error(ords.crear, Orden("LLEVAR", None, [ItemOrden(1, -2)]))),
    ]
    n1 = len(ords.buscar())
    registrar("P09", n0 == n1 and all("None" not in e for e in ev), "\n".join(ev) + f"\n  Órdenes antes/después: {n0}/{n1}")

    # P10 ------------------------------------------------------------------
    total_antes = ords.total(o7)
    p2 = prod.obtener(2)
    prod.actualizar(Producto(p2["nombre"], p2["descripcion"], p2["id_categoria"], Decimal("52.00"), 2))
    det = [d for d in ords.detalle(o7) if d["id_producto"] == 2][0]
    registrar("P10", prod.obtener(2)["precio"] == Decimal("52.00") and det["precio_unitario"] == Decimal("48.00")
              and ords.total(o7) == total_antes,
              f"  Catálogo Capuchino: 48.00 -> {prod.obtener(2)['precio']}\n"
              f"  Orden #{o7} conserva Capuchino a {det['precio_unitario']}; total {total_antes} -> {ords.total(o7)}")

    # P11 ------------------------------------------------------------------
    buf = io.StringIO()
    from main import AppCafeteria
    app = AppCafeteria(bd)
    with redirect_stdout(buf):
        app.mostrar_orden(o7)
    registrar("P11", "Capuchino" in buf.getvalue() and "180.00" in buf.getvalue(),
              "  Fuente: SELECT * FROM vw_orden_resumen / vw_orden_detalle WHERE id_orden = %s\n" + buf.getvalue())

    # P12 ------------------------------------------------------------------
    o12 = ords.crear(Orden("LLEVAR", None, [ItemOrden(7, 1)]))  # 30.00
    ev = ["  Salto RECIBIDA -> ENTREGADA: " + str(espera_error(ords.cambiar_estado, o12, "ENTREGADA")),
          "  Salto RECIBIDA -> LISTA: " + str(espera_error(ords.cambiar_estado, o12, "LISTA"))]
    ords.cambiar_estado(o12, "EN_PREPARACION"); ev.append("  RECIBIDA -> EN_PREPARACION: OK")
    ev.append("  Retroceso EN_PREPARACION -> RECIBIDA: " + str(espera_error(ords.cambiar_estado, o12, "RECIBIDA")))
    ords.cambiar_estado(o12, "LISTA"); ev.append("  EN_PREPARACION -> LISTA: OK")
    pagos.registrar(o12, Decimal("30.00"), "EFECTIVO"); ev.append("  Pago registrado 30.00")
    ords.cambiar_estado(o12, "ENTREGADA"); ev.append("  LISTA -> ENTREGADA: OK")
    ev.append("  Después de ENTREGADA -> LISTA: " + str(espera_error(ords.cambiar_estado, o12, "LISTA")))
    registrar("P12", ords.resumen(o12)["estado"] == "ENTREGADA" and sum("None" in e for e in ev) == 0, "\n".join(ev))

    # P13 ------------------------------------------------------------------
    ords.cambiar_estado(o7, "EN_PREPARACION")
    orden_mod = Orden("LOCAL", 6, [ItemOrden(2, 5)], id_orden=o7)
    err = espera_error(ords.actualizar, orden_mod)
    det = ords.detalle(o7)
    # Corrección permitida mientras está RECIBIDA (orden 8 de prueba)
    ords.actualizar(Orden("LLEVAR", None, [ItemOrden(5, 2), ItemOrden(8, 1)], id_orden=o8))
    registrar("P13", err is not None and len(det) == 2,
              f"  Orden #{o7} EN_PREPARACION, intento de cambiar cantidades: {err}\n"
              f"  Detalle sin cambios: " + ", ".join(f"{d['nombre_producto']} x{d['cantidad']}" for d in det) +
              f"\n  (Control) Orden #{o8} RECIBIDA sí se corrigió: total ahora {ords.total(o8)}")

    # P14 ------------------------------------------------------------------
    antes = ords.resumen(o7)["estado_cobro"]
    id_pago = pagos.registrar(o7, Decimal("180.00"), "TARJETA")
    r = ords.resumen(o7)
    registrar("P14", r["pagada"] == 1 and r["id_pago"] == id_pago,
              f"  Orden #{o7}: cobro antes '{antes}' -> sp_pago_registrar -> pago #{id_pago}\n"
              f"  trg_pago_ai marcó: pagada={r['pagada']} ('{r['estado_cobro']}'), importe {r['pago_importe']} {r['pago_metodo']}")

    # P15 ------------------------------------------------------------------
    ev = ["  Orden inexistente: " + str(espera_error(pagos.registrar, 99999, Decimal("10"), "EFECTIVO")),
          "  Importe distinto (orden 7 total 60.00, paga 50.00): "
          + str(espera_error(pagos.registrar, 7, Decimal("50.00"), "EFECTIVO")),
          "  Segundo pago a la orden #%d: " % o7 + str(espera_error(pagos.registrar, o7, Decimal("180.00"), "EFECTIVO"))]
    r7 = ords.resumen(7)
    pagos_o7 = bd.consultar("SELECT COUNT(*) n FROM vw_orden_resumen WHERE id_orden=%s AND id_pago IS NOT NULL", (o7,))[0]["n"]
    ev.append(f"  Orden 7 sigue: {r7['estado_cobro']}; pagos de la orden #{o7}: {pagos_o7}")
    registrar("P15", r7["pagada"] == 0 and pagos_o7 == 1 and sum("None" in e for e in ev[:3]) == 0, "\n".join(ev))

    # P16 ------------------------------------------------------------------
    ords.cambiar_estado(o8, "EN_PREPARACION"); ords.cambiar_estado(o8, "LISTA")
    err = espera_error(ords.cambiar_estado, o8, "ENTREGADA")
    registrar("P16", err is not None and ords.resumen(o8)["estado"] == "LISTA",
              f"  Orden #{o8} LISTA sin pago -> ENTREGADA: {err}\n  Estado final: {ords.resumen(o8)['estado']}")

    # P17 ------------------------------------------------------------------
    esperado = {date(2026, 11, 24): Decimal("442.00"), date(2026, 11, 25): Decimal("263.00"),
                date(2026, 11, 26): Decimal("62.00"), date(2026, 11, 23): Decimal("0.00")}
    ev, ok = [], True
    for d, e in esperado.items():
        v = inf.ingresos_dia(d); ok &= v == e
        ev.append(f"  fn_ingresos_dia({d}) = {v}  (manual {e})")
    vper = inf.ingresos_periodo(date(2026, 11, 24), date(2026, 11, 26))[0]; ok &= vper == Decimal("767.00")
    ev.append(f"  fn_ingresos_periodo(2026-11-24, 2026-11-26) = {vper}  (manual 92+113+237+161+102+62 = 767.00)")
    vnada = inf.ingresos_periodo(date(2026, 1, 1), date(2026, 1, 31))[0]; ok &= vnada == Decimal("0.00")
    ev.append(f"  fn_ingresos_periodo(2026-01-01, 2026-01-31) = {vnada}  (sin pagos)")
    for o, e in ((1, "92.00"), (3, "237.00"), (o7, "180.00")):
        v = ords.total(o); ok &= v == Decimal(e)
        ev.append(f"  fn_total_orden({o}) = {v}  (manual {e})")
    hoy = date.today()
    ev.append(f"  fn_ingresos_dia(hoy {hoy}) = {inf.ingresos_dia(hoy)}  (previo {base_hoy} + pagos de prueba 30.00 + 180.00)")
    ok &= inf.ingresos_dia(hoy) == base_hoy + Decimal("210.00")
    registrar("P17", ok, "\n".join(ev))

    # P18 ------------------------------------------------------------------
    buf = io.StringIO()
    with redirect_stdout(buf):
        print("  vw_ordenes_pendientes:"); app.listar_pendientes()
        import builtins
        respuestas = iter(["2026-11-24", "2026-11-26", "2026-11-24", "2026-11-26"])
        orig = builtins.input
        builtins.input = lambda *_: next(respuestas)
        try:
            print("  vw_ingresos_diarios + fn_ingresos_periodo:"); app.inf_periodo()
            print("  vw_productos_vendidos:"); app.inf_productos()
        finally:
            builtins.input = orig
    top = inf.productos_vendidos(date(2026, 11, 24), date(2026, 11, 26))
    registrar("P18", top[0]["nombre_producto"] == "Café americano" and top[0]["cantidad"] == 5 and "767.00" in buf.getvalue(),
              buf.getvalue())

    # P19 ------------------------------------------------------------------
    cat.cambiar_estado(5, False)  # Temporada (Ponche y Rosca vendidos en orden 5)
    err = espera_error(ords.crear, Orden("LLEVAR", None, [ItemOrden(12, 1)]))
    hist = ords.detalle(5)
    c5 = cat.obtener(5)
    registrar("P19", c5["activa"] == 0 and err is not None and len(hist) == 2 and ords.total(5) == Decimal("102.00"),
              f"  Categoría 5 '{c5['nombre']}' activa={c5['activa']} (no se borra; {c5['total_productos']} productos siguen ligados)\n"
              f"  Orden nueva con Ponche: {err}\n"
              f"  Orden histórica #5 intacta: " + ", ".join(f"{d['nombre_producto']} x{d['cantidad']}" for d in hist)
              + f"; total {ords.total(5)}")

    # P20 ------------------------------------------------------------------
    n0 = len(ords.buscar()); ing0 = inf.ingresos_dia(hoy)
    err1 = espera_error(bd.llamar, "sp_orden_crear",
                        ("LOCAL", 9, '[{"id_producto":1,"cantidad":2},{"id_producto":3,"cantidad":1},{"id_producto":424242,"cantidad":1}]', 0))
    err2 = espera_error(bd.llamar, "sp_orden_crear",
                        ("LOCAL", 9, '[{"id_producto":1,"cantidad":2},{"id_producto":14,"cantidad":1}]', 0))
    err3 = espera_error(pagos.registrar, 7, Decimal("60.01"), "EFECTIVO")
    n1 = len(ords.buscar()); ing1 = inf.ingresos_dia(hoy)
    registrar("P20", n0 == n1 and ing0 == ing1 and None not in (err1, err2, err3) and ords.resumen(7)["pagada"] == 0,
              f"  Orden con 3 productos, el 3º inexistente: {err1}\n"
              f"  Orden con 2 productos, el 2º desactivado: {err2}\n"
              f"  Pago con importe inválido: {err3}\n"
              f"  Órdenes antes/después: {n0}/{n1}; ingresos de hoy antes/después: {ing0}/{ing1}; orden 7 pagada={ords.resumen(7)['pagada']}")

    # P21 ------------------------------------------------------------------
    malicioso = "x' OR '1'='1"
    r1 = prod.buscar(malicioso)
    r2 = cat.buscar("'; DROP TABLE producto; --")
    nombre_raro = 'Café "Especial" O\'Hara; DROP TABLE orden;--'
    idr = cat.crear(Categoria(nombre_raro))
    guardado = cat.obtener(idr)["nombre"]
    sigue = len(prod.listar())
    registrar("P21", r1 == [] and r2 == [] and guardado == nombre_raro and sigue > 0,
              f"  Búsqueda producto {malicioso!r}: {len(r1)} resultados (no devuelve todo el catálogo)\n"
              f"  Búsqueda categoría \"'; DROP TABLE producto; --\": {len(r2)} resultados\n"
              f"  Categoría guardada literalmente: {guardado!r}\n"
              f"  Tablas intactas: el catálogo sigue con {sigue} productos")

    # P22 ------------------------------------------------------------------
    s1 = ejecutar_cli("1\n2\nPrueba persistencia\n0\n0\n")
    s2 = ejecutar_cli("1\n3\npersistencia\n0\n4\n3\n%d\n0\n0\n" % o7)
    ok = "Prueba persistencia" in s2 and any(l.strip().startswith(f"{o7} ") and "180.00" in l for l in s2.splitlines())
    extracto = [l for l in s2.splitlines() if "persistencia" in l.lower() or f"| {o7} " in l or l.strip().startswith(f"{o7} ")]
    registrar("P22", ok, "  1ª ejecución: alta de categoría 'Prueba persistencia' y salida (0).\n"
              "  2ª ejecución (nuevo proceso): búsqueda de la categoría y de la orden #%d:\n  " % o7
              + "\n  ".join(extracto))

    bd.cerrar()
    print("\n" + "=" * 60)
    for pid, est, _ in RESULTADOS:
        print(f"{pid}: {est}")
    aprob = sum(1 for _, e, _ in RESULTADOS if e == "Aprobada")
    print(f"Aprobadas: {aprob}/{len(RESULTADOS)}")


if __name__ == "__main__":
    salida = io.StringIO()

    class Tee(io.TextIOBase):
        def write(self, s):
            sys.__stdout__.write(s)
            salida.write(s)
            return len(s)

    sys.stdout = Tee()
    try:
        main()
    finally:
        sys.stdout = sys.__stdout__
        destino = RAIZ / "docs" / "evidencias" / "salida_pruebas.txt"
        destino.parent.mkdir(parents=True, exist_ok=True)
        destino.write_text(salida.getvalue(), encoding="utf-8")
        print(f"\nEvidencia guardada en {destino.relative_to(RAIZ)}")
