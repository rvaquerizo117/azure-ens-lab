"""Feed inventado: ni las empresas ni las personas ni los números existen."""

import pytest

from plataforma import almacen

CABECERA = """<?xml version="1.0" encoding="UTF-8"?>
<feed xmlns="http://www.w3.org/2005/Atom" xmlns:cbc="urn:cbc" xmlns:cac="urn:cac"
 xmlns:ext="urn:ext">
<updated>{fecha}</updated>{siguiente}"""


def ganador(nombre, *nifs):
    ids = "".join(
        f'<cac:PartyIdentification><cbc:ID schemeName="NIF">{n}</cbc:ID></cac:PartyIdentification>'
        for n in nifs
    )
    return (
        f"<cac:WinningParty>{ids}<cac:PartyName><cbc:Name>{nombre}</cbc:Name></cac:PartyName>"
        "</cac:WinningParty>"
    )


def entrada(
    numero=1,
    titulo="Soporte de aplicaciones",
    cpv="72000000",
    estado="PUB",
    actualizado="2026-12-20T10:00:00+01:00",
    enlace="https://contrataciondelestado.es/wps/poc?id=1",
    premio="",
):
    resultado = premio and (
        "<cac:TenderResult><cbc:AwardDate>2026-12-01</cbc:AwardDate><cac:AwardedTenderedProject>"
        "<cac:LegalMonetaryTotal><cbc:TaxExclusiveAmount>900.50</cbc:TaxExclusiveAmount>"
        f"</cac:LegalMonetaryTotal></cac:AwardedTenderedProject>{premio}</cac:TenderResult>"
    )
    return f"""<entry><id>https://contrataciondelestado.es/x/{numero}</id><link href="{enlace}"/>
<updated>{actualizado}</updated><ext:ContractFolderStatus>
<cbc:ContractFolderID>EXP-{numero}</cbc:ContractFolderID>
<ext:ContractFolderStatusCode>{estado}</ext:ContractFolderStatusCode>
<ext:LocatedContractingParty><cac:Party><cac:PartyName><cbc:Name>Ayuntamiento Inventado</cbc:Name>
</cac:PartyName><cac:Contact><cbc:Name>Persona Contacto</cbc:Name>
<cbc:ElectronicMail>persona@example.org</cbc:ElectronicMail></cac:Contact></cac:Party>
</ext:LocatedContractingParty><cac:ProcurementProject><cbc:Name>{titulo}</cbc:Name>
<cac:BudgetAmount><cbc:TaxExclusiveAmount>1000</cbc:TaxExclusiveAmount></cac:BudgetAmount>
<cac:RequiredCommodityClassification><cbc:ItemClassificationCode>{cpv}</cbc:ItemClassificationCode>
</cac:RequiredCommodityClassification></cac:ProcurementProject>{resultado}
<cac:TenderingProcess><cac:TenderSubmissionDeadlinePeriod><cbc:EndDate>2099-01-31</cbc:EndDate>
</cac:TenderSubmissionDeadlinePeriod></cac:TenderingProcess></ext:ContractFolderStatus></entry>"""


def feed(*entradas, fecha="2026-12-20T20:00:00+01:00", siguiente=None):
    enlace = f'<link rel="next" href="{siguiente}"/>' if siguiente else ""
    return (CABECERA.format(fecha=fecha, siguiente=enlace) + "".join(entradas) + "</feed>").encode()


@pytest.fixture
def blobs(monkeypatch):
    """Almacén en memoria. Como en Azure, la carga no puede leer ni listar «bruto»."""
    guardado = {}

    def comprobar_permiso(contenedor):
        assert contenedor != almacen.BRUTO, "la carga no tiene permiso para leer «bruto»"

    def leer(contenedor, nombre):
        comprobar_permiso(contenedor)
        return guardado.get((contenedor, nombre))

    def listar(contenedor):
        comprobar_permiso(contenedor)
        return [n for (c, n) in guardado if c == contenedor]

    monkeypatch.setattr(almacen, "preparar_local", lambda: None)
    monkeypatch.setattr(almacen, "escribir", lambda c, n, d: guardado.__setitem__((c, n), d))
    monkeypatch.setattr(almacen, "leer", leer)
    monkeypatch.setattr(almacen, "listar", listar)
    return guardado
