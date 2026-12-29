# Guarda las licitaciones, desde los expedientes hasta lo que publica la web.
resource "azurerm_storage_account" "datos" {
  name                            = "stlicita${random_string.sufijo.result}"
  resource_group_name             = local.grupo
  location                        = local.region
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
  for_each           = toset(["bruto", "limpio", "listo"])
  name               = each.key
  storage_account_id = azurerm_storage_account.datos.id
}

# Borra lo de «bruto» pasado su plazo. Las personas son inventadas, pero el nombre de otra podría
# haber quedado en un título.
resource "azurerm_storage_management_policy" "caducidad" {
  storage_account_id = azurerm_storage_account.datos.id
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

# Cada programa entra solo en los contenedores que necesita.
resource "azurerm_role_assignment" "datos" {
  for_each             = local.permisos
  scope                = azurerm_storage_container.capa[each.value.contenedor].id
  role_definition_name = each.value.rol
  principal_id         = azurerm_user_assigned_identity.app[each.value.identidad].principal_id
  principal_type       = "ServicePrincipal"
}
