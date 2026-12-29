"""Tapa datos personales en los textos que escribe cada organismo.

Son reglas fijas: el mismo texto da siempre el mismo resultado. Reconoce DNI, NIE, correos,
teléfonos y el nombre del ganador cuando puede ser una persona. No reconoce cualquier nombre, así
que reduce el riesgo, pero no equivale a anonimizar.
"""

import re
import unicodedata
from collections.abc import Iterable

RETIRADO = "[dato retirado]"
LETRAS_DNI = "TRWAGMYFPDXBNJZSQVHLCKE"

DOCUMENTO = re.compile(
    r"(?:(?<![A-Z0-9])|(?<=DNI)|(?<=NIF)|(?<=NIE))"
    r"([XYZ]?)[ .-]{0,2}(\d{1,2}\.?\d{3}\.?\d{3})[ .-]{0,2}([A-Z])(?![A-Z0-9])",
    re.IGNORECASE,
)
CORREO = re.compile(r"[\w.+-]+@[\w-]+(?:\.[\w-]+)+")
TELEFONO = re.compile(
    r"(?<![\w.,/-])(?:(?:\+|00)34[ .-]?)?"
    r"(?:[6-9]\d{2}[ .-]?\d{3}[ .-]?\d{3}"
    r"|[6-9]\d{2}[ .-]\d{2}[ .-]\d{2}[ .-]\d{2}"
    r"|[89]\d[ .-]\d{3}[ .-]\d{2}[ .-]\d{2})"
    r"(?![\w/-]|[.,]\d)"
)


def _documento(hallado: re.Match) -> str:
    """Tapa un DNI o NIE solo si la letra corresponde al número. Si no, es otro código."""
    inicial, numero, letra = hallado.groups()
    numero = numero.replace(".", "")
    posibles = [numero]
    if inicial:  # puede ser la de un NIE o una «y» suelta delante de un DNI
        posibles.append(str("XYZ".index(inicial.upper())) + numero)
    valido = any(len(n) <= 8 and LETRAS_DNI[int(n) % 23] == letra.upper() for n in posibles)
    return RETIRADO if valido else hallado[0]


def _palabras(texto: str) -> list[tuple[str, int, int]]:
    """Cada palabra sin acentos ni mayúsculas, con su posición en el texto original."""
    return [
        (
            unicodedata.normalize("NFD", p[0]).encode("ascii", "ignore").decode().lower(),
            p.start(),
            p.end(),
        )
        for p in re.finditer(r"[^\W\d_]+", texto)
    ]


def _tapar_nombre(texto: str, nombre: str) -> str:
    """Tapa un nombre en cualquier orden: la fuente escribe «Ana Pérez Gil» y «Pérez Gil, Ana»."""
    buscado = sorted(p for p, _, _ in _palabras(nombre))
    if len(buscado) < 2:  # una palabra suelta coincidiría con demasiadas cosas
        return texto
    palabras = _palabras(texto)
    for i in range(len(palabras) - len(buscado), -1, -1):
        tramo = palabras[i : i + len(buscado)]
        if sorted(p for p, _, _ in tramo) == buscado:
            return _tapar_nombre(texto[: tramo[0][1]] + RETIRADO + texto[tramo[-1][2] :], nombre)
    return texto


def tapar(texto: str | None, nombres: Iterable[str] = ()) -> str | None:
    """Cambia por RETIRADO los documentos, correos, teléfonos y nombres dados que encuentre."""
    if not texto:
        return texto
    for nombre in nombres:
        texto = _tapar_nombre(texto, nombre)
    texto = CORREO.sub(RETIRADO, texto)
    texto = DOCUMENTO.sub(_documento, texto)
    return TELEFONO.sub(RETIRADO, texto)
