# La plataforma entera: datos, programas y avisos. Se crea, se usa y se destruye entera sin tocar lo de bootstrap.
terraform {
  required_version = "~> 1.17"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.16"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7"
    }
  }
  backend "azurerm" {
    container_name   = "estado"
    key              = "plataforma.tfstate"
    use_azuread_auth = true
    use_oidc         = true
  }
}

provider "azurerm" {
  features {}
  storage_use_azuread = true
  # La identidad de despliegue no tiene permisos sobre la suscripción: no puede registrar proveedores.
  resource_provider_registrations = "none"
}

data "azurerm_resource_group" "este" {
  name = var.grupo
}

locals {
  etiquetas = { proyecto = "azure-ens-lab", gestion = "terraform" }
  nombre    = "licitaciones"
  grupo     = data.azurerm_resource_group.este.name
  region    = data.azurerm_resource_group.este.location

  # Quién puede hacer qué con cada contenedor. El panel no ve ni «bruto» ni «limpio».
  permisos = {
    carga-bruto  = { identidad = "carga", contenedor = "bruto", rol = "Storage Blob Data Contributor" }
    carga-limpio = { identidad = "carga", contenedor = "limpio", rol = "Storage Blob Data Contributor" }
    carga-listo  = { identidad = "carga", contenedor = "listo", rol = "Storage Blob Data Contributor" }
    panel-listo  = { identidad = "panel", contenedor = "listo", rol = "Storage Blob Data Reader" }
  }
}

# Seis caracteres al azar: el nombre de un Storage Account debe ser único en todo Azure.
resource "random_string" "sufijo" {
  length  = 6
  special = false
  upper   = false
}

# Una identidad por programa, para que la web no tenga los permisos de la carga.
resource "azurerm_user_assigned_identity" "app" {
  for_each            = toset(["carga", "panel"])
  name                = "id-${local.nombre}-${each.key}"
  resource_group_name = local.grupo
  location            = local.region
  tags                = local.etiquetas
}
