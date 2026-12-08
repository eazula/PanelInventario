"""Panel de seguimiento del inventario.

Sirve una página web que consulta Oracle periódicamente y muestra:
  - las líneas inventariadas con grandes diferencias frente al stock original
  - las ubicaciones que todavía no se han inventariado
  - el mapa del almacén por pasillos con el avance del recuento

Uso:  python app.py   (configuración en config.ini; ver README.md)
"""

import configparser
import datetime as dt
import logging
import random
import re
import threading
from logging.handlers import RotatingFileHandler
from pathlib import Path

from flask import Flask, jsonify, send_from_directory

BASE = Path(__file__).parent
SQL_DIR = BASE / "sql"

# interpolation=None: la contraseña puede llevar "%" sin romper la lectura
# inline_comment_prefixes: admite "port = 5000   ; comentario" (el ";" debe ir precedido de un espacio)
cfg = configparser.ConfigParser(interpolation=None, inline_comment_prefixes=(";", "#"))
if not cfg.read(BASE / "config.ini", encoding="utf-8-sig"):
    raise SystemExit("Falta config.ini (copia config.ini.example y rellénalo)")

DEMO = cfg.getboolean("panel", "demo", fallback=False)
FILTROS = dict(cfg["filtros"])
REFRESCO = max(5, cfg.getint("panel", "refresco", fallback=30))
TIMEOUT_MS = 1000 * cfg.getint("oracle", "timeout", fallback=60)

# Registro en logs/panel.log (rota a los 5 MB, guarda 5 ficheros)
(BASE / "logs").mkdir(exist_ok=True)
log = logging.getLogger("panel")
log.setLevel(logging.INFO)
_h = RotatingFileHandler(BASE / "logs" / "panel.log", maxBytes=5_000_000, backupCount=5, encoding="utf-8")
_h.setFormatter(logging.Formatter("%(asctime)s %(levelname)s %(message)s"))
log.addHandler(_h)
log.addHandler(logging.StreamHandler())

app = Flask(__name__, static_folder="static")
# Los navegadores revalidan siempre los ficheros: tras actualizar el panel no hace falta Ctrl+F5
app.config["SEND_FILE_MAX_AGE_DEFAULT"] = 0

pool = None
_pool_lock = threading.Lock()


def get_pool():
    global pool
    with _pool_lock:  # evita crear dos pools si llegan peticiones a la vez
        if pool is None:
            import oracledb

            pool = oracledb.create_pool(
                user=cfg["oracle"]["user"],
                password=cfg["oracle"]["password"],
                dsn=cfg["oracle"]["dsn"],
                min=1,
                max=4,
                getmode=oracledb.POOL_GETMODE_TIMEDWAIT,
                wait_timeout=TIMEOUT_MS,
                ping_interval=60,  # descarta conexiones muertas (reinicio de BD, red…)
            )
    return pool


def consulta(nombre, params=None):
    """Ejecuta sql/<nombre>.sql y devuelve una lista de dicts (columnas en minúscula).

    Solo se pasan los parámetros que aparecen en la consulta (:empresa, :almacen, :zona),
    porque Oracle rechaza variables de enlace que no se usan.
    """
    sql = (SQL_DIR / f"{nombre}.sql").read_text(encoding="utf-8")
    usados = set(re.findall(r":(\w+)", re.sub(r"--[^\n]*", "", sql)))
    binds = {k: v for k, v in (params or {}).items() if k in usados}
    with get_pool().acquire() as conn:
        conn.call_timeout = TIMEOUT_MS  # una consulta colgada no bloquea el panel
        with conn.cursor() as cur:
            cur.execute(sql, binds)
            cols = [c[0].lower() for c in cur.description]
            return [dict(zip(cols, fila)) for fila in cur]


# Ubicaciones demo con formato PP-CCC-NN-HH (pasillo, profundidad, altura, hueco)
DEMO_UBIS = [f"{p:02d}{c:03d}{n:02d}00" for p in range(1, 7) for c in range(1, 21) for n in (1, 2)]


def datos_demo():
    rnd = random.Random(dt.datetime.now().minute)  # cambia un poco cada minuto
    diferencias = []
    for u in rnd.sample(DEMO_UBIS, 160):
        for _ in range(rnd.randint(1, 3)):
            stock = rnd.choice([0, 1, 2, 5, 10, 12, 24, 50, 100, 240])
            dev = rnd.choice([1, 1, 1, 1, 0.98, 1.02, 0.9, 0.5, 1.3, 0, 2])
            cant = round(stock * dev) if stock else rnd.choice([0, 0, 3])
            diferencias.append({
                "almacen": "01", "zona": "01", "ubicacion": u,
                "articulo": (art := f"ART{rnd.randint(10000, 99999)}"),
                "descripcion": f"Descripción de ejemplo del artículo {art}",
                "canti_invent": cant, "stock_original": stock,
                "diferencia": cant - stock,
                "porcentaje": round(cant * 100 / stock, 2) if stock else None,
            })
    hechas = {d["ubicacion"] for d in diferencias}
    pendientes = [{"codigo_empresa": "001", "codigo_almacen": "01",
                   "codigo_zona": "01", "numero_ubicacion": u}
                  for u in DEMO_UBIS if u not in hechas]
    return diferencias, pendientes, len(DEMO_UBIS)


def error(e):
    log.exception("Error consultando Oracle")
    return jsonify({"error": str(e)}), 500


@app.get("/")
def index():
    return send_from_directory(app.static_folder, "index.html")


@app.get("/api/datos")
def api_datos():
    try:
        if DEMO:
            diferencias, pendientes, total = datos_demo()
        else:
            diferencias = consulta("diferencias", FILTROS)
            pendientes = consulta("no_inventariadas", FILTROS)
            total = consulta("total_ubicaciones", FILTROS)[0]["total"]
    except Exception as e:  # se muestra en el panel sin tumbar el servidor
        return error(e)

    return jsonify({
        "actualizado": dt.datetime.now().strftime("%d/%m/%Y %H:%M:%S"),
        "demo": DEMO,
        "filtros": FILTROS,
        "refresco": REFRESCO,
        "total_ubicaciones": total,
        "diferencias": diferencias,
        "pendientes": pendientes,
    })


@app.get("/api/mapa")
def api_mapa():
    try:
        if DEMO:
            return jsonify([{"ubicacion": u, "pasillo": u[:2], "profundidad": u[2:5], "altura": u[5:7]}
                            for u in DEMO_UBIS])
        return jsonify(consulta("mapa", FILTROS))
    except Exception as e:
        return error(e)


@app.get("/api/salud")
def api_salud():
    """Para monitorización: 200 si Oracle responde, 503 si no."""
    if DEMO:
        return jsonify({"ok": True, "demo": True})
    try:
        with get_pool().acquire() as conn, conn.cursor() as cur:
            cur.execute("select 1 from dual")
        return jsonify({"ok": True})
    except Exception as e:
        log.warning("Salud: Oracle no responde: %s", e)
        return jsonify({"ok": False, "error": str(e)}), 503


if __name__ == "__main__":
    host = cfg.get("panel", "host", fallback="127.0.0.1")
    port = cfg.getint("panel", "port", fallback=5000)
    log.info("Panel de inventario en http://localhost:%s%s", port, "  [MODO DEMO]" if DEMO else "")
    try:
        from waitress import serve  # servidor de producción
    except ImportError:
        log.warning("waitress no instalado: usando el servidor de desarrollo de Flask")
        app.run(host=host, port=port)
    else:
        serve(app, host=host, port=port, threads=8, ident="panel-inventario")
