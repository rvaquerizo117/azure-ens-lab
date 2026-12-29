"""Registro en JSON, una línea por evento. La alerta de Azure busca el campo «evento»."""

import json
import sys
from datetime import UTC, datetime


def registrar(evento: str, **datos) -> None:
    """Escribe un evento en la salida, con su hora y sus datos."""
    linea = {"hora": datetime.now(UTC).isoformat(timespec="seconds"), "evento": evento, **datos}
    print(json.dumps(linea, ensure_ascii=False, default=str), file=sys.stdout, flush=True)
