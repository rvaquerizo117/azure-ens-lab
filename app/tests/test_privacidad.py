"""Los nombres, números y correos son inventados."""

import pytest

from plataforma.privacidad import RETIRADO, tapar


@pytest.mark.parametrize(
    "dato",
    [
        "12345678Z",
        "12.345.678-Z",
        "12345678 z",
        "X1234567L",
        "x-1234567-l",
        "persona@example.org",
        "612345678",
        "+34 612 345 678",
        "612 34 56 78",
        "91 234 56 78",
    ],
)
def test_tapa_documentos_correos_y_telefonos(dato):
    assert tapar(f"Soporte ({dato}), lote 2") == f"Soporte ({RETIRADO}), lote 2"


def test_tapa_el_documento_pegado_a_su_sigla():
    assert tapar("Servicio de DNI12345678Z") == f"Servicio de DNI{RETIRADO}"


def test_una_y_delante_del_documento_no_lo_salva():
    assert "12345678" not in tapar("Ana Inventada y 12345678Z")


def test_tapa_el_nombre_en_cualquier_orden():
    texto = "Obra de PÉREZ GIL, ANA y otra de Ana Perez Gil"
    assert tapar(texto, ["Ana Pérez Gil"]) == f"Obra de {RETIRADO} y otra de {RETIRADO}"


def test_un_nombre_de_una_palabra_no_se_busca():
    assert tapar("Jardín Botánico de Ana", ["Ana"]) == "Jardín Botánico de Ana"


@pytest.mark.parametrize(
    "texto",
    [
        "Expediente 12345678A",  # la letra no corresponde al número
        "Empresa B12345678",
        "Lote 2026/000612345678",
        "Presupuesto de 612.345,67 euros",
        "Contrato 2026-2028 de 24 meses",
        "Licencias Microsoft 365 y Windows 11",
        "",
        None,
    ],
)
def test_no_toca_lo_demas(texto):
    assert tapar(texto) == texto
