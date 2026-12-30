# Los datos y quién entra en ellos. Se crea aquí, a mano, para que el despliegue de GitHub no tenga
# ningún permiso sobre las cuentas donde están los expedientes.
locals {
  # En qué cuenta va cada contenedor. La red, las claves y el acceso anónimo se configuran por cuenta.
  capas = { bruto = "privada", limpio = "privada", listo = "publicada" }

  # Quién puede hacer qué con cada contenedor. El panel no ve ni «bruto» ni «limpio».
  permisos_datos = {
    carga-bruto  = { identidad = "carga", contenedor = "bruto", rol = "Storage Blob Data Contributor" }
    carga-limpio = { identidad = "carga", contenedor = "limpio", rol = "Storage Blob Data Contributor" }
    carga-listo  = { identidad = "carga", contenedor = "listo", rol = "Storage Blob Data Contributor" }
    panel-listo  = { identidad = "panel", contenedor = "listo", rol = "Storage Blob Data Reader" }
  }
}

# Solo para los datos. Destruir la plataforma no los borra.
resource "azurerm_resource_group" "datos" {
  name     = "rg-${var.nombre}-datos"
  location = var.region
  tags     = local.etiquetas
}

# Guarda las licitaciones: la cuenta privada, los expedientes; la publicada, lo que enseña la web.
resource "azurerm_storage_account" "datos" {
  for_each                        = toset(values(local.capas))
  name                            = "stlicita${each.key}${random_string.sufijo.result}"
  resource_group_name             = azurerm_resource_group.datos.name
  location                        = azurerm_resource_group.datos.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  shared_access_key_enabled       = false # sin claves: solo identidades de Entra ID
  allow_nested_items_to_be_public = false
  local_user_enabled              = false
  default_to_oauth_authentication = true
  tags                            = local.etiquetas

  blob_properties {
    # Sin versiones a propósito: conservarían lo de «bruto» más allá de su plazo.
    delete_retention_policy { days = 7 }
    container_delete_retention_policy { days = 7 }
  }
}

# Un contenedor por fase de los datos, para dar permisos por separado.
resource "azurerm_storage_container" "capa" {
  for_each           = local.capas
  name               = each.key
  storage_account_id = azurerm_storage_account.datos[each.value].id
}

# Borra lo de «bruto» pasado su plazo. Las personas son inventadas, pero el nombre de otra podría
# haber quedado en un título.
resource "azurerm_storage_management_policy" "caducidad" {
  storage_account_id = azurerm_storage_account.datos[local.capas["bruto"]].id
  rule {
    name    = "borrar-bruto"
    enabled = true
    filters {
      prefix_match = ["bruto/"]
      blob_types   = ["blockBlob"]
    }
    actions {
      base_blob { delete_after_days_since_creation_greater_than = var.dias_bruto }
    }
  }
}

# Una identidad por programa, para que la web no tenga los permisos de la carga. Van en el grupo base:
# en el de la plataforma, el despliegue podría añadirles una credencial y usarlas desde fuera.
resource "azurerm_user_assigned_identity" "app" {
  for_each            = toset(["carga", "panel"])
  name                = "id-${var.nombre}-${each.key}"
  resource_group_name = azurerm_resource_group.base.name
  location            = azurerm_resource_group.base.location
  tags                = local.etiquetas
}

# Cada programa entra solo en los contenedores que necesita.
resource "azurerm_role_assignment" "datos" {
  for_each             = local.permisos_datos
  scope                = azurerm_storage_container.capa[each.value.contenedor].id
  role_definition_name = each.value.rol
  principal_id         = azurerm_user_assigned_identity.app[each.value.identidad].principal_id
  principal_type       = "ServicePrincipal"
}

# Aplicar puede poner estas identidades en un programa, pero no cambiarlas ni añadirles credenciales.
resource "azurerm_role_assignment" "aplicar_identidades" {
  for_each             = azurerm_user_assigned_identity.app
  scope                = each.value.id
  role_definition_name = "Managed Identity Operator"
  principal_id         = azurerm_user_assigned_identity.github["aplicar"].principal_id
  principal_type       = "ServicePrincipal"
}
