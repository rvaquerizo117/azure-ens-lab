"""Ajustes de la carga y del panel.

Todo llega por variables de entorno; no hay valores secretos por defecto.
"""

import os

ORIGEN = os.environ.get(
    "ORIGEN_URL",
    "https://contrataciondelestado.es/sindicacion/sindicacion_643/"
    "licitacionesPerfilesContratanteCompleto3.atom",
)
# El feed enlaza a la página siguiente: solo se siguen enlaces a estos servidores.
SERVIDORES_PERMITIDOS = frozenset(
    os.environ.get(
        "SERVIDORES_PERMITIDOS",
        "contrataciondelestado.es,contrataciondelsectorpublico.gob.es",
    ).split(",")
)
MAX_PAGINAS = int(os.environ.get("MAX_PAGINAS", "15"))
HORAS_MAXIMAS = float(os.environ.get("HORAS_MAXIMAS", "26"))
