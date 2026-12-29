"""Panel de solo lectura. No recibe datos del usuario: solo atiende tres rutas fijas con GET."""

import json
import time
from datetime import UTC, datetime
from pathlib import Path

from jinja2 import Environment, FileSystemLoader, StrictUndefined
from waitress import serve

from . import almacen, config
from .registro import registrar

WEB = Path(__file__).parent / "web"
ESTILO = (WEB / "estilo.css").read_bytes()
SEGUNDOS_EN_MEMORIA = 60
CABECERAS = [
    ("Content-Security-Policy",
     "default-src 'none'; style-src 'self'; base-uri 'none'; form-action 'none'; "
     "frame-ancestors 'none'"),
    ("X-Content-Type-Options", "nosniff"),
    ("Referrer-Policy", "no-referrer"),
    ("Strict-Transport-Security", "max-age=31536000"),
]  # fmt: skip


def euros(valor: float | None) -> str:
    return "—" if valor is None else f"{valor:,.0f} €".replace(",", ".")


def adjudicatarios(adjudicaciones: list[dict] | None) -> list[tuple[str, float | None]]:
    """Una línea por empresa, con la suma de sus lotes. Un acuerdo marco se publica con importe 0,
    que no significa «gratis»: en ese caso no se enseña importe."""
    sumas: dict[str, float] = {}
    for a in adjudicaciones or []:
        sumas[a["empresa"]] = sumas.get(a["empresa"], 0) + (a["importe"] or 0)
    return [(empresa, suma or None) for empresa, suma in sumas.items()]


# autoescape: los títulos vienen de fuera y podrían contener HTML.
plantillas = Environment(
    loader=FileSystemLoader(WEB), autoescape=True, undefined=StrictUndefined, trim_blocks=True
)
plantillas.filters["euros"] = euros
plantillas.filters["adjudicatarios"] = adjudicatarios

_memoria: dict = {"caduca": 0.0, "datos": (None, None)}


def _datos() -> tuple[dict | None, dict | None]:
    """El último panel y su estado. Se guardan un minuto para no leer del almacén en cada visita."""
    if time.monotonic() > _memoria["caduca"]:
        _memoria["datos"] = (
            almacen.leer_json(almacen.LISTO, "panel.json"),
            almacen.leer_json(almacen.LISTO, "estado.json"),
        )
        _memoria["caduca"] = time.monotonic() + SEGUNDOS_EN_MEMORIA
    return _memoria["datos"]


def _pagina() -> tuple[str, str, bytes]:
    panel, estado = _datos()
    cargado = datetime.fromisoformat(estado["cargado"]) if estado else None
    horas = (datetime.now(UTC) - cargado).total_seconds() / 3600 if cargado else None
    html = plantillas.get_template("panel.html").render(
        panel=panel, cargado=cargado, atrasado=horas is None or horas > config.HORAS_MAXIMAS
    )
    return "200 OK", "text/html; charset=utf-8", html.encode()


def aplicacion(entorno, responder):
    ruta, metodo = entorno.get("PATH_INFO", "/"), entorno["REQUEST_METHOD"]
    try:
        if metodo not in ("GET", "HEAD"):
            estado, tipo, cuerpo = "405 Method Not Allowed", "text/plain", b""
        elif ruta == "/":
            estado, tipo, cuerpo = _pagina()
        elif ruta == "/estilo.css":
            estado, tipo, cuerpo = "200 OK", "text/css; charset=utf-8", ESTILO
        elif ruta == "/salud":
            estado, tipo, cuerpo = "200 OK", "application/json", json.dumps({"ok": True}).encode()
        else:
            estado, tipo, cuerpo = "404 Not Found", "text/plain", b""
    except Exception as error:
        # El detalle queda en el registro; al visitante no se le cuenta nada.
        registrar("panel_fallido", tipo=type(error).__name__, error=str(error))
        estado, tipo, cuerpo = "503 Service Unavailable", "text/plain", b""
    responder(estado, [("Content-Type", tipo), ("Content-Length", str(len(cuerpo))), *CABECERAS])
    return [] if metodo == "HEAD" else [cuerpo]


def servir() -> None:
    """Arranca el servidor web en el puerto 8080."""
    registrar("panel_iniciado", puerto=8080)
    serve(aplicacion, host="0.0.0.0", port=8080, threads=4, ident=None)
