from datetime import datetime

import pytest
from conftest import entrada, feed

from plataforma import fuente
from plataforma.fuente import ErrorDeFuente, comprobar_url, interpretar, obtener, recorrer

URL = "https://contrataciondelestado.es/feed.atom"


@pytest.mark.parametrize(
    "contenido",
    [
        b"<html><body>Error interno</body></html>",  # 200 con un error dentro
        b"no es xml",
        b"",
        feed(),  # sin entradas
        b'<!DOCTYPE f [<!ENTITY a "aaa">]><feed xmlns="http://www.w3.org/2005/Atom">&a;</feed>',
    ],
)
def test_rechaza_lo_que_no_es_un_feed(contenido):
    with pytest.raises(ErrorDeFuente):
        interpretar(URL, contenido)


@pytest.mark.parametrize(
    "url",
    [
        "http://contrataciondelestado.es/x",
        "https://169.254.169.254/metadata/identity",
        "https://contrataciondelestado.es.example.org/x",
        "https://contrataciondelestado.es@example.org/x",
        "file:///etc/passwd",
    ],
)
def test_solo_sigue_enlaces_a_la_fuente(url):
    with pytest.raises(ErrorDeFuente):
        comprobar_url(url)


def test_reintenta_y_acaba_fallando(monkeypatch):
    llamadas = []
    monkeypatch.setattr(fuente, "descargar", lambda u: llamadas.append(u) or b"<html/>")
    with pytest.raises(ErrorDeFuente):
        obtener(URL, espera=0)
    assert len(llamadas) == 3


def paginas(*dias):
    """Una cadena de páginas, de la más nueva a la más antigua."""
    urls = [f"https://contrataciondelestado.es/{d}.atom" for d in dias]
    return {
        u: interpretar(u, feed(entrada(), fecha=f"2026-12-{d:02}T20:00:00+01:00", siguiente=sig))
        for u, d, sig in zip(urls, dias, [*urls[1:], None], strict=True)
    }, urls[0]


def recorrido(dias, desde, maximo):
    cadena, primera = paginas(*dias)
    desde = desde and datetime.fromisoformat(f"2026-12-{desde:02}T20:00:00+01:00")
    return [(p.fecha.day, c) for p, c in recorrer(primera, desde, maximo, cadena.__getitem__)]


def test_para_al_enlazar_con_la_ultima_carga():
    assert recorrido([20, 19, 18, 17], desde=18, maximo=10) == [
        (20, False), (19, False), (18, True),
    ]  # fmt: skip


def test_avisa_del_hueco_si_no_llega_a_enlazar():
    assert recorrido([20, 19, 18, 17], desde=17, maximo=2) == [(20, False), (19, False)]


def test_la_primera_carga_se_conforma_con_el_maximo():
    assert recorrido([20, 19, 18], desde=None, maximo=2) == [(20, False), (19, True)]


def test_sin_mas_paginas_esta_completa():
    assert recorrido([20, 19], desde=1, maximo=10) == [(20, False), (19, True)]
