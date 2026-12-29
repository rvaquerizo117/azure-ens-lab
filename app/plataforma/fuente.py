"""Descarga del feed de licitaciones, página a página.

La fuente es lenta y a veces contesta 200 con un error dentro, así que no basta con mirar el código
HTTP: una página solo es válida si es un feed Atom con fecha y con entradas.
"""

import re
import time
import urllib.request
from collections.abc import Callable, Iterator
from dataclasses import dataclass
from datetime import datetime
from urllib.parse import urljoin, urlsplit
from xml.etree.ElementTree import Element, ParseError

from defusedxml import DefusedXmlException
from defusedxml.ElementTree import fromstring

from . import config
from .registro import registrar

ATOM = "{http://www.w3.org/2005/Atom}"
TAMANO_MAXIMO = 80 * 1024 * 1024
PLAZO_SEGUNDOS = 300


class ErrorDeFuente(Exception):
    pass


@dataclass(frozen=True)
class Pagina:
    """Una página del feed ya comprobada e interpretada."""

    url: str
    fecha: datetime
    siguiente: str | None
    raiz: Element

    @property
    def nombre(self) -> str:
        """Identifica la página. La fecha sola no basta: un día grande se parte en varias páginas
        con la misma fecha, y solo las distingue el sufijo de su dirección (…_203126_1.atom).
        La portada no lleva fecha en la dirección, y la suya puede ser la de una archivada."""
        archivada = re.search(r"_(\d{8}_\d{6}(?:_\d+)?)\.atom$", self.url)
        return archivada[1] if archivada else self.fecha.strftime("%Y%m%d_%H%M%S_portada")


def comprobar_url(url: str) -> str:
    partes = urlsplit(url)
    if partes.scheme != "https" or partes.hostname not in config.SERVIDORES_PERMITIDOS:
        raise ErrorDeFuente(f"dirección no permitida: {url}")
    return url


class _RedireccionSegura(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return super().redirect_request(req, fp, code, msg, headers, comprobar_url(newurl))


_abridor = urllib.request.build_opener(_RedireccionSegura)


def descargar(url: str) -> bytes:
    comprobar_url(url)
    limite = time.monotonic() + PLAZO_SEGUNDOS
    peticion = urllib.request.Request(url, headers={"User-Agent": "azure-ens-lab/1.0"})
    trozos, total = [], 0
    with _abridor.open(peticion, timeout=60) as respuesta:
        while trozo := respuesta.read(1 << 16):
            total += len(trozo)
            if total > TAMANO_MAXIMO:
                raise ErrorDeFuente("la página supera el tamaño máximo")
            if time.monotonic() > limite:
                raise ErrorDeFuente("la descarga supera el plazo")
            trozos.append(trozo)
    return b"".join(trozos)


def interpretar(url: str, contenido: bytes) -> Pagina:
    try:
        raiz = fromstring(contenido, forbid_dtd=True)
    except (ParseError, DefusedXmlException) as error:
        raise ErrorDeFuente(f"la respuesta no es un XML válido: {error}") from error
    fecha = raiz.findtext(f"{ATOM}updated")
    if raiz.tag != f"{ATOM}feed" or not fecha or raiz.find(f"{ATOM}entry") is None:
        raise ErrorDeFuente("la respuesta no es un feed con entradas")
    siguiente = next(
        (e.get("href") for e in raiz.findall(f"{ATOM}link") if e.get("rel") == "next"), None
    )
    return Pagina(
        url=url,
        fecha=datetime.fromisoformat(fecha),
        siguiente=urljoin(url, siguiente) if siguiente else None,
        raiz=raiz,
    )


def obtener(url: str, intentos: int = 3, espera: float = 5) -> Pagina:
    for intento in range(1, intentos + 1):
        try:
            return interpretar(url, descargar(url))
        except (ErrorDeFuente, OSError) as error:
            registrar("pagina_fallida", url=url, intento=intento, error=str(error))
            if intento == intentos:
                raise ErrorDeFuente(f"sin respuesta válida tras {intentos} intentos") from error
            time.sleep(espera * 3 ** (intento - 1))
    raise AssertionError("inalcanzable")


def recorrer(
    url: str, desde: datetime | None, max_paginas: int, pedir: Callable[[str], Pagina] = obtener
) -> Iterator[tuple[Pagina, bool]]:
    """Va de la página más nueva a la más antigua, hasta enlazar con la última ya cargada.

    Junto a cada página indica si con ella la carga queda completa. Si se agota max_paginas antes de
    enlazar, ninguna lo está: hay un hueco, y quien llama debe tratarlo como un fallo.
    """
    for numero in range(1, max_paginas + 1):
        pagina = pedir(url)
        ultima = pagina.siguiente is None
        # En la primera carga no hay nada con lo que enlazar: basta con las páginas pedidas.
        completa = ultima or (numero == max_paginas if desde is None else pagina.fecha <= desde)
        yield pagina, completa
        if completa:
            return
        url = pagina.siguiente
