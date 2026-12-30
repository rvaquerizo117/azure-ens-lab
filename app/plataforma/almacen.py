"""Acceso al almacenamiento. En Azure, con identidad gestionada; en local, con Azurite."""

import json
import os
from contextlib import suppress
from functools import cache

from azure.core.exceptions import ResourceExistsError, ResourceNotFoundError
from azure.identity import ManagedIdentityCredential
from azure.storage.blob import BlobServiceClient

BRUTO, LIMPIO, LISTO = "bruto", "limpio", "listo"


@cache
def _servicio(contenedor: str) -> BlobServiceClient:
    """La cuenta donde está ese contenedor. En local, el emulador para todos."""
    if conexion := os.environ.get("ALMACEN_CONEXION"):  # solo el emulador local
        return BlobServiceClient.from_connection_string(conexion)
    credencial = ManagedIdentityCredential(client_id=os.environ["AZURE_CLIENT_ID"])
    cuenta = "ALMACEN_URL_PUBLICADA" if contenedor == LISTO else "ALMACEN_URL_PRIVADA"
    return BlobServiceClient(os.environ[cuenta], credential=credencial)


def preparar_local() -> None:
    """Crea los contenedores en el emulador. En Azure los crea Terraform."""
    if not os.environ.get("ALMACEN_CONEXION"):
        return
    for nombre in (BRUTO, LIMPIO, LISTO):
        with suppress(ResourceExistsError):
            _servicio(nombre).create_container(nombre)


def escribir(contenedor: str, nombre: str, datos: bytes) -> None:
    """Guarda un archivo. Si ya existe, lo sustituye."""
    _servicio(contenedor).get_blob_client(contenedor, nombre).upload_blob(datos, overwrite=True)


def leer(contenedor: str, nombre: str) -> bytes | None:
    """Contenido de un archivo, o None si no existe."""
    try:
        return _servicio(contenedor).get_blob_client(contenedor, nombre).download_blob().readall()
    except ResourceNotFoundError:
        return None


def leer_json(contenedor: str, nombre: str) -> dict | None:
    """Como leer(), con el JSON ya interpretado."""
    datos = leer(contenedor, nombre)
    return None if datos is None else json.loads(datos)


def listar(contenedor: str) -> list[str]:
    """Nombres de todos los archivos de un contenedor."""
    return [b.name for b in _servicio(contenedor).get_container_client(contenedor).list_blobs()]
