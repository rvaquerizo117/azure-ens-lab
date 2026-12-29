import json

import pytest
from conftest import entrada, feed, ganador

from plataforma.extraer import NO_PUBLICADO, con_personas_ficticias, extraer
from plataforma.fuente import interpretar
from plataforma.privacidad import LETRAS_DNI, RETIRADO


def registros(*entradas):
    return extraer(interpretar("https://contrataciondelestado.es/f", feed(*entradas)))


def empresa(*nifs):
    return registros(entrada(premio=ganador("Nombre", *nifs)))[0]["adjudicaciones"][0]["empresa"]


@pytest.mark.parametrize("nif", ["B12345678", "A-12.345.678", "U12345678", "Q1234567J"])
def test_publica_entidades(nif):
    assert empresa(nif) == "Nombre"


@pytest.mark.parametrize(
    "nifs",
    [
        ("12345678Z",),  # DNI
        ("X1234567L",),  # NIE
        ("***4567**",),  # DNI tapado en origen
        ("E12345678",),  # comunidad de bienes
        ("DE123456789",),  # extranjero: no se sabe qué es
        ("B12345678", "12345678Z"),  # empresa y persona a la vez
        (),
    ],
)
def test_ante_la_duda_no_publica(nifs):
    assert empresa(*nifs) == NO_PUBLICADO


def test_el_dni_ficticio_no_es_valido_ni_depende_del_real():
    def ficticio(numero, nombre, nif):
        registro = registros(entrada(numero, premio=ganador(nombre, nif)))[0]
        return con_personas_ficticias(registro)["adjudicaciones"][0]

    for numero in range(200):
        dni = ficticio(numero, "Ana Inventada", "12345678Z")["dni"]
        assert len(dni) == 9 and LETRAS_DNI[int(dni[:8]) % 23] != dni[8]
    assert ficticio(1, "Ana Inventada", "12345678Z") == ficticio(1, "Luis Otro", "X1234567L")
    assert ficticio(1, "Ana", "12345678Z") != ficticio(2, "Ana", "12345678Z")


def test_no_guarda_contactos_ni_dni():
    texto = json.dumps(registros(entrada(premio=ganador("Ana Inventada", "12345678Z"))))
    for dato in ("Persona Contacto", "example.org", "12345678Z", "Ana Inventada"):
        assert dato not in texto


def test_el_titulo_no_nombra_al_autonomo_ni_su_dni():
    titulo = "Soporte prestado por INVENTADA GIL, ANA (12345678Z)"
    persona = ganador("Ana Inventada Gil", "12345678Z")
    tapado = f"Soporte prestado por {RETIRADO} ({RETIRADO})"
    assert registros(entrada(titulo=titulo, premio=persona))[0]["titulo"] == tapado


def test_el_titulo_conserva_el_nombre_de_una_empresa():
    titulo = "Soporte de Programas Inventados SL"
    empresa = ganador("Programas Inventados SL", "B12345678")
    assert registros(entrada(titulo=titulo, premio=empresa))[0]["titulo"] == titulo


def test_descarta_enlaces_peligrosos():
    malos = ["javascript:alert(1)", "https://example.org/x", "http://contrataciondelestado.es/x"]
    assert [r["enlace"] for r in registros(*(entrada(enlace=e) for e in malos))] == [None] * 3


def test_extrae_los_campos():
    r = registros(entrada(numero=7, premio=ganador("Empresa SL", "B12345678")))[0]
    assert (r["id"], r["organo"]) == ("7", "Ayuntamiento Inventado")
    assert "EXP-7" not in json.dumps(r)  # puede tener forma de DNI y la web no lo usa
    assert (r["importe"], r["cpv"], r["fecha_limite"]) == (1000.0, ["72000000"], "2099-01-31")
    assert r["adjudicaciones"] == [
        {"empresa": "Empresa SL", "importe": 900.5, "fecha": "2026-12-01"}
    ]
