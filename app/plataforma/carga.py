"""La carga diaria: bruto → limpio → listo."""

import gzip
import json
import os
import subprocess
import tempfile
from datetime import UTC, datetime
from decimal import Decimal
from pathlib import Path

import duckdb

from . import almacen, config
from .extraer import con_personas_ficticias, extraer
from .fuente import recorrer
from .registro import registrar

ESTADO = "estado.json"
PANEL = "panel.json"
DBT = Path(__file__).resolve().parent.parent / "dbt"


class ErrorDeCarga(Exception):
    pass


def _fecha(estado: dict | None, campo: str) -> datetime | None:
    valor = (estado or {}).get(campo)
    return datetime.fromisoformat(valor) if valor else None


def descargar_novedades(desde: datetime | None) -> tuple[datetime | None, bool]:
    """Guarda las páginas nuevas. Devuelve la fecha de la última y si no queda ningún hueco."""
    mas_nueva, sin_huecos, nombres = None, False, set()
    for pagina, sin_huecos in recorrer(  # noqa: B007 (vale el último)
        config.ORIGEN, desde, config.MAX_PAGINAS
    ):
        mas_nueva = mas_nueva or pagina.fecha
        if pagina.nombre in nombres:
            raise ErrorDeCarga(f"dos páginas con el mismo nombre: {pagina.nombre}")
        nombres.add(pagina.nombre)
        registros = extraer(pagina)
        # El original no se guarda en ningún sitio: lleva nombres, DNI y contactos reales.
        for capa, filas in (
            (almacen.BRUTO, map(con_personas_ficticias, registros)),
            (almacen.LIMPIO, registros),
        ):
            lineas = "".join(json.dumps(r, ensure_ascii=False) + "\n" for r in filas)
            almacen.escribir(
                capa, f"{pagina.nombre}.jsonl.gz", gzip.compress(lineas.encode(), mtime=0)
            )
        registrar("pagina_cargada", pagina=pagina.nombre, licitaciones=len(registros))
    return mas_nueva, sin_huecos


def transformar(carpeta: Path) -> dict:
    """Ejecuta dbt con sus pruebas. Si alguna falla, no devuelve datos y no se publica nada."""
    limpio = carpeta / "limpio"
    limpio.mkdir()
    # shortcut: se rehace todo desde «limpio» en cada carga; con años de datos, pasar a incremental.
    for nombre in almacen.listar(almacen.LIMPIO):
        (limpio / Path(nombre).name).write_bytes(almacen.leer(almacen.LIMPIO, nombre))
    base = carpeta / "datos.duckdb"
    # En un proceso aparte: dentro del mismo, dbt deja abierta la base de datos.
    opciones = {"project-dir": DBT, "profiles-dir": DBT, "target-path": carpeta / "target"}
    opciones["log-path"] = carpeta / "logs"
    proceso = subprocess.run(
        ["dbt", "--quiet", "build", *(f"--{k}={v}" for k, v in opciones.items())],
        env=os.environ | {"DUCKDB_RUTA": str(base), "LIMPIO_RUTA": str(limpio)},
        capture_output=True,
        text=True,
    )
    if proceso.returncode != 0:
        raise ErrorDeCarga(f"dbt ha fallado: {proceso.stdout.strip()[-1500:]}")

    tabla = carpeta / "tecnologia.parquet"
    with duckdb.connect(str(base), read_only=True) as con:
        con.execute(
            "copy (from licitaciones_tecnologia order by actualizado desc) to "
            f"'{tabla}' (format parquet)"
        )
        resumen = _filas(con, "from resumen")[0]
        filas = _filas(
            con,
            """select titulo, organo, lugar, estado_texto, importe, fecha_limite, enlace,
                      ciberseguridad, adjudicaciones
               from licitaciones_tecnologia
               order by ciberseguridad desc, actualizado desc limit 200""",
        )
    almacen.escribir(almacen.LISTO, tabla.name, tabla.read_bytes())
    return {"resumen": resumen, "licitaciones": filas}


def _filas(con: duckdb.DuckDBPyConnection, consulta: str) -> list[dict]:
    cursor = con.execute(consulta)
    columnas = [c[0] for c in cursor.description]
    return [dict(zip(columnas, fila, strict=True)) for fila in cursor.fetchall()]


def cargar() -> None:
    """Descarga lo nuevo, lo transforma y lo publica. Si queda un hueco, falla."""
    almacen.preparar_local()
    estado = almacen.leer_json(almacen.LISTO, ESTADO)
    desde = _fecha(estado, "hasta")
    registrar("carga_iniciada", desde=desde)

    hasta, completa = descargar_novedades(desde)
    with tempfile.TemporaryDirectory() as carpeta:
        panel = transformar(Path(carpeta))
    almacen.escribir(
        almacen.LISTO, PANEL, json.dumps(panel, ensure_ascii=False, default=_a_json).encode()
    )
    if not completa:
        # «hasta» no avanza: la próxima carga vuelve a intentar cubrir el hueco.
        raise ErrorDeCarga(
            f"quedan páginas por cargar entre {desde} y las {config.MAX_PAGINAS} descargadas; "
            "sube MAX_PAGINAS y repite"
        )
    nuevo = {"hasta": hasta.isoformat(), "cargado": datetime.now(UTC).isoformat()}
    almacen.escribir(almacen.LISTO, ESTADO, json.dumps(nuevo).encode())
    registrar("carga_completa", hasta=hasta, **panel["resumen"])


def _a_json(valor):
    return float(valor) if isinstance(valor, Decimal) else str(valor)


def horas_sin_cargar() -> float | None:
    """Horas desde la última carga completa, o None si no ha habido ninguna."""
    cargado = _fecha(almacen.leer_json(almacen.LISTO, ESTADO), "cargado")
    return None if cargado is None else (datetime.now(UTC) - cargado).total_seconds() / 3600
