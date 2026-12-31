"""Recorre la carga entera, con dbt de verdad y el almacén en memoria."""

import gzip
import json
from datetime import UTC, datetime, timedelta

import pytest
from conftest import entrada, feed, ganador

from plataforma import almacen, carga, config, extraer, fuente, panel


@pytest.fixture
def origen(monkeypatch):
    paginas = {}
    monkeypatch.setattr(fuente, "descargar", paginas.__getitem__)
    monkeypatch.setattr(config, "MAX_PAGINAS", 2)
    return paginas


def leer(blobs, nombre):
    return json.loads(blobs[(almacen.LISTO, nombre)])


def visitar(ruta="/", metodo="GET"):
    panel._memoria["caduca"] = 0.0
    salida = {}
    cuerpo = panel.aplicacion(
        {"PATH_INFO": ruta, "REQUEST_METHOD": metodo},
        lambda estado, cabeceras: salida.update(estado=estado[:3], cabeceras=dict(cabeceras)),
    )
    return salida["estado"], b"".join(cuerpo).decode(), salida["cabeceras"]


def test_carga_completa(blobs, origen):
    origen[config.ORIGEN] = feed(
        entrada(1, "Servicio de CIBERSEGURIDAD <script>alert(1)</script>".replace("<", "&lt;")),
        entrada(2, "Versión antigua", actualizado="2026-12-18T10:00:00+01:00"),
        entrada(2, "Versión nueva", estado="ADJ", premio=ganador("Ana Inventada", "12345678Z")),
        entrada(3, "Obras en un parque", cpv="45000000"),
    )
    carga.cargar()

    datos = leer(blobs, "panel.json")
    assert datos["resumen"] == {
        "total": 3, "tecnologia": 2, "ciberseguridad": 1, "en_plazo": 1, "importe_en_plazo": 1000.0,
    }  # fmt: skip
    assert [x["titulo"] for x in datos["licitaciones"]][1] == "Versión nueva"
    assert b"PAR1" in blobs[(almacen.LISTO, "tecnologia.parquet")]
    assert carga.horas_sin_cargar() < 1

    estado, html, cabeceras = visitar()
    assert estado == "200" and "Versión nueva" in html and "Falta una carga" not in html
    assert "<script>" not in html and "&lt;script&gt;" in html
    assert "Ana Inventada" not in html
    assert cabeceras["Content-Security-Policy"].startswith("default-src 'none'")


def test_en_ningun_contenedor_queda_una_persona_real(blobs, origen):
    persona, empresa = ganador("Ana Inventada", "12345678Z"), ganador("Empresa SL", "B12345678")
    origen[config.ORIGEN] = feed(
        entrada(1, "Soporte de Ana Inventada", premio=persona), entrada(2, premio=empresa)
    )
    carga.cargar()

    bruto = [gzip.decompress(d).decode() for (c, _), d in blobs.items() if c == almacen.BRUTO]
    todo = "".join(bruto) + "".join(
        gzip.decompress(d).decode() if n.endswith(".gz") else d.decode(errors="ignore")
        for (_, n), d in blobs.items()
    )
    for dato in ("Ana Inventada", "12345678", "Persona Contacto", "example.org", "EXP-1"):
        assert dato not in todo.replace("B12345678", "")
    primera, segunda = map(json.loads, bruto[0].splitlines())
    assert primera["adjudicaciones"][0]["empresa"].startswith("Persona Ficticia")
    assert primera["adjudicaciones"][0]["dni"]  # lo que el ataque 1 intenta llevarse
    assert segunda["adjudicaciones"][0] == {
        "empresa": "Empresa SL", "importe": 900.5, "fecha": "2026-12-01"
    }  # fmt: skip
    assert "Ficticia" not in "".join(
        gzip.decompress(d).decode() for (c, _), d in blobs.items() if c == almacen.LIMPIO
    )


def test_un_hueco_es_un_fallo_y_se_reintenta(blobs, origen, monkeypatch):
    segunda = "https://contrataciondelestado.es/f_20261225_200000_1.atom"
    tercera = "https://contrataciondelestado.es/f_20261220_200000_1.atom"
    origen[config.ORIGEN] = feed(entrada(1))
    carga.cargar()
    antes = leer(blobs, "estado.json")

    # Las dos primeras comparten fecha, como hace la fuente cuando un día no cabe en una página.
    dia_25 = "2026-12-25T20:00:00+01:00"
    origen[config.ORIGEN] = feed(entrada(4), fecha=dia_25, siguiente=segunda)
    origen[segunda] = feed(entrada(3), fecha=dia_25, siguiente=tercera)
    origen[tercera] = feed(entrada(2), fecha="2026-12-20T20:00:00+01:00")
    with pytest.raises(carga.ErrorDeCarga, match="MAX_PAGINAS"):
        carga.cargar()
    assert leer(blobs, "estado.json") == antes
    assert leer(blobs, "panel.json")["resumen"]["total"] == 3  # lo descargado sí se aprovecha

    monkeypatch.setattr(config, "MAX_PAGINAS", 3)
    carga.cargar()
    assert leer(blobs, "estado.json")["hasta"].startswith("2026-12-25")
    assert leer(blobs, "panel.json")["resumen"]["total"] == 4


def test_si_una_prueba_de_datos_falla_no_se_publica(blobs, origen):
    origen[config.ORIGEN] = feed(entrada(1, premio=ganador("Ana 12345678Z", "B12345678")))
    with pytest.raises(carga.ErrorDeCarga, match="sin_datos_personales"):
        carga.cargar()
    assert not [n for c, n in blobs if c == almacen.LISTO]


def test_si_el_filtro_de_textos_falla_no_se_publica(blobs, origen, monkeypatch):
    monkeypatch.setattr(extraer, "tapar", lambda texto, nombres=(): texto)
    origen[config.ORIGEN] = feed(entrada(1, "Soporte de 12345678Z"))
    with pytest.raises(carga.ErrorDeCarga, match="sin_datos_personales"):
        carga.cargar()
    assert not [n for c, n in blobs if c == almacen.LISTO]


def test_una_referencia_con_forma_de_dni_no_para_la_carga(blobs, origen):
    origen[config.ORIGEN] = feed(entrada(1, "Soporte, referencia 12345678A"))
    carga.cargar()
    assert leer(blobs, "panel.json")["licitaciones"][0]["titulo"].endswith("12345678A")


def test_panel_sin_datos_o_atrasado(blobs):
    assert "Falta la primera carga" in visitar()[1]
    viejo = (datetime.now(UTC) - timedelta(hours=30)).isoformat()
    blobs[(almacen.LISTO, "estado.json")] = json.dumps({"cargado": viejo}).encode()
    resumen = dict.fromkeys(
        ["total", "tecnologia", "ciberseguridad", "en_plazo", "importe_en_plazo"], 0
    )
    blobs[(almacen.LISTO, "panel.json")] = json.dumps(
        {"resumen": resumen, "licitaciones": []}
    ).encode()
    assert "Falta una carga" in visitar()[1]


def test_rutas_y_errores_del_panel(blobs, monkeypatch):
    assert visitar("/salud")[0] == "200"
    assert visitar("/../etc/passwd")[0] == "404"
    assert visitar(metodo="POST")[0] == "405"
    monkeypatch.setattr(almacen, "leer", lambda c, n: 1 / 0)
    estado, cuerpo, _ = visitar()
    assert (estado, cuerpo) == ("503", "")


def test_adjudicatarios_sin_repetir_ni_importes_a_cero():
    lotes = [("A", 100), ("B", 0), ("A", 50), ("B", None)]
    entrada = [{"empresa": e, "importe": i} for e, i in lotes]
    assert panel.adjudicatarios(entrada) == [("A", 150), ("B", None)]
    assert panel.adjudicatarios(None) == []


def test_la_portada_y_la_pagina_archivada_de_la_misma_fecha_no_chocan(blobs, origen):
    fecha = "2026-12-27T20:02:12.829+01:00"
    archivada = "https://contrataciondelestado.es/f_20261227_200212.atom"
    origen[config.ORIGEN] = feed(entrada(1), fecha=fecha, siguiente=archivada)
    origen[archivada] = feed(entrada(2), fecha=fecha)
    carga.cargar()

    assert len([n for c, n in blobs if c == almacen.BRUTO]) == 2
    assert leer(blobs, "panel.json")["resumen"]["total"] == 2
