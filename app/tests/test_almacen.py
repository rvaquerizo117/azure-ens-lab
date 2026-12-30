import pytest

from plataforma import almacen


@pytest.fixture
def azure(monkeypatch):
    """Los ajustes que recibe el panel en Azure: no incluyen la cuenta privada."""
    monkeypatch.delenv("ALMACEN_CONEXION", raising=False)
    monkeypatch.delenv("ALMACEN_URL_PRIVADA", raising=False)
    monkeypatch.setenv("AZURE_CLIENT_ID", "00000000-0000-0000-0000-000000000000")
    monkeypatch.setenv("ALMACEN_URL_PUBLICADA", "https://publicada.example.org")
    almacen._servicio.cache_clear()
    yield monkeypatch
    almacen._servicio.cache_clear()


def test_cada_contenedor_se_busca_en_su_cuenta(azure):
    azure.setenv("ALMACEN_URL_PRIVADA", "https://privada.example.org")
    cuentas = {
        c: almacen._servicio(c).primary_hostname
        for c in (almacen.BRUTO, almacen.LIMPIO, almacen.LISTO)
    }
    assert cuentas == {
        "bruto": "privada.example.org",
        "limpio": "privada.example.org",
        "listo": "publicada.example.org",
    }


def test_el_panel_funciona_sin_conocer_la_cuenta_privada(azure):
    assert almacen._servicio(almacen.LISTO).primary_hostname == "publicada.example.org"
    with pytest.raises(KeyError):
        almacen._servicio(almacen.BRUTO)
