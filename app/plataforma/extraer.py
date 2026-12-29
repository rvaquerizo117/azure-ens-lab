"""Convierte cada entrada del feed en un registro con lo justo.

El feed trae datos personales: contactos y, si gana un autónomo, su nombre y su DNI. Aquí se queda
solo lo que el panel necesita. Un adjudicatario se publica únicamente si su NIF es de una entidad;
ante la duda, no se publica. El título y el organismo son texto libre y pasan por privacidad.py.
"""

import re
import zlib
from urllib.parse import urlsplit
from xml.etree.ElementTree import Element

from . import config
from .fuente import ATOM, Pagina
from .privacidad import LETRAS_DNI, tapar

# Letras de NIF de entidades. Faltan a propósito E (comunidades de bienes), H (comunidades de
# propietarios) y J (sociedades civiles): su nombre suele ser el de sus socios.
NIF_ENTIDAD = re.compile(r"[ABCDFGNPQRSUVW]\d{7}[0-9A-J]")
NO_PUBLICADO = "No publicado (posible persona física)"


def _local(elemento: Element) -> str:
    return elemento.tag.rsplit("}", 1)[-1]


def _hijos(elemento: Element | None, *ruta: str) -> list[Element]:
    """Descendientes que siguen esa ruta de nombres.

    Sin mirar el prefijo, porque los del esquema CODICE cambian entre versiones.
    """
    actuales = [] if elemento is None else [elemento]
    for nombre in ruta:
        actuales = [h for e in actuales for h in e if _local(h) == nombre]
    return actuales


def _texto(elemento: Element | None, *ruta: str) -> str | None:
    for e in _hijos(elemento, *ruta):
        if e.text and e.text.strip():
            return " ".join(e.text.split())
    return None


def _numero(texto: str | None) -> float | None:
    try:
        return float(texto) if texto else None
    except ValueError:
        return None


def _enlace(entrada: Element) -> str | None:
    enlace = entrada.find(f"{ATOM}link")
    href = enlace.get("href", "") if enlace is not None else ""
    partes = urlsplit(href)
    valido = partes.scheme == "https" and partes.hostname in config.SERVIDORES_PERMITIDOS
    return href if valido else None


def nombre_publicable(ganador: Element) -> str:
    identificadores = [
        re.sub(r"[\s.\-]", "", e.text or "").upper()
        for e in _hijos(ganador, "PartyIdentification", "ID")
    ]
    if identificadores and all(NIF_ENTIDAD.fullmatch(i) for i in identificadores):
        return _texto(ganador, "PartyName", "Name") or "Sin nombre"
    return NO_PUBLICADO


def _personas(expediente: Element | None) -> list[str]:
    """Nombres de los ganadores que no se publican, para que tampoco salgan en el título.

    El contacto no se usa: la fuente pone ahí el nombre del organismo, no el de una persona.
    """
    return [
        nombre
        for ganador in _hijos(expediente, "TenderResult", "WinningParty")
        if nombre_publicable(ganador) == NO_PUBLICADO
        and (nombre := _texto(ganador, "PartyName", "Name"))
    ]


def _adjudicaciones(expediente: Element) -> list[dict]:
    salida = []
    for resultado in _hijos(expediente, "TenderResult"):
        importe = _texto(
            resultado, "AwardedTenderedProject", "LegalMonetaryTotal", "TaxExclusiveAmount"
        )
        for ganador in _hijos(resultado, "WinningParty"):
            salida.append(
                {
                    "empresa": nombre_publicable(ganador),
                    "importe": _numero(importe),
                    "fecha": _texto(resultado, "AwardDate"),
                }
            )
    return salida


def con_personas_ficticias(registro: dict) -> dict:
    """El registro con un nombre y un DNI ficticios donde el ganador puede ser una persona.

    Es lo que guarda «bruto», y lo que el ataque 1 intenta leer. Sale solo del id de la licitación,
    no de la persona, y la letra del DNI es incorrecta a propósito: no vale como DNI de nadie.
    """
    adjudicaciones = []
    for i, adjudicacion in enumerate(registro["adjudicaciones"]):
        if adjudicacion["empresa"] == NO_PUBLICADO:
            numero = zlib.crc32(f"{registro['id']}/{i}".encode()) % 10**8
            dni = f"{numero:08}{LETRAS_DNI[(numero + 1) % 23]}"
            adjudicacion = adjudicacion | {
                "empresa": f"Persona Ficticia {numero % 10**4:04}",
                "dni": dni,
            }
        adjudicaciones.append(adjudicacion)
    return registro | {"adjudicaciones": adjudicaciones}


def extraer(pagina: Pagina) -> list[dict]:
    """Un registro por licitación, solo con los campos que usa el panel."""
    registros = []
    for entrada in pagina.raiz.findall(f"{ATOM}entry"):
        expediente = next(iter(_hijos(entrada, "ContractFolderStatus")), None)
        proyecto = next(iter(_hijos(expediente, "ProcurementProject")), None)
        cpv = [
            e.text.strip()
            for e in _hijos(proyecto, "RequiredCommodityClassification", "ItemClassificationCode")
            if e.text
        ]
        registros.append(
            {
                "id": (entrada.findtext(f"{ATOM}id") or "").rsplit("/", 1)[-1],
                "estado": _texto(expediente, "ContractFolderStatusCode"),
                "titulo": tapar(_texto(proyecto, "Name"), _personas(expediente)),
                "organo": tapar(
                    _texto(expediente, "LocatedContractingParty", "Party", "PartyName", "Name")
                ),
                "lugar": _texto(proyecto, "RealizedLocation", "CountrySubentity"),
                "importe": _numero(_texto(proyecto, "BudgetAmount", "TaxExclusiveAmount")),
                "cpv": sorted(set(cpv)),
                "fecha_limite": _texto(
                    expediente, "TenderingProcess", "TenderSubmissionDeadlinePeriod", "EndDate"
                ),
                "enlace": _enlace(entrada),
                "actualizado": entrada.findtext(f"{ATOM}updated"),
                "adjudicaciones": _adjudicaciones(expediente),
            }
        )
    return registros
