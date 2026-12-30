# La plataforma: programas y avisos. Se crea, se usa y se destruye entera sin tocar lo de bootstrap, que incluye los datos.
terraform {
  required_version = "~> 1.17"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.16"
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
}
