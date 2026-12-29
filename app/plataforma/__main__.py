"""Lanza la carga, la comprobación o el panel.

Uso: python -m plataforma cargar | comprobar | panel
"""

import sys

from .registro import registrar


def main() -> int:
    orden = sys.argv[1] if len(sys.argv) == 2 else ""
    if orden == "cargar":
        from .carga import cargar

        try:
            cargar()
        except Exception as error:
            registrar("carga_fallida", tipo=type(error).__name__, error=str(error))
            return 1
        return 0
    if orden == "comprobar":
        from . import config
        from .carga import horas_sin_cargar

        horas = horas_sin_cargar()
        al_dia = horas is not None and horas <= config.HORAS_MAXIMAS
        registrar("datos_al_dia" if al_dia else "falta_una_carga", horas_desde_la_ultima=horas)
        return 0 if al_dia else 1
    if orden == "panel":
        from .panel import servir

        servir()
        return 0
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main())
