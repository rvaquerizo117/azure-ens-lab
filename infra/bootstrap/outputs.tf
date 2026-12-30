output "secretos_de_github" {
  description = "Se copian en Settings > Secrets and variables > Actions > Secrets. Ninguno es una clave: van ahí para que no salgan en los registros, que son públicos."
  value = {
    AZURE_TENANT_ID         = data.azurerm_client_config.actual.tenant_id
    AZURE_SUBSCRIPTION_ID   = var.suscripcion
    AZURE_CLIENT_ID_PLAN    = azurerm_user_assigned_identity.github["plan"].client_id
    AZURE_CLIENT_ID_APLICAR = azurerm_user_assigned_identity.github["aplicar"].client_id
    TF_CUENTA_ESTADO        = azurerm_storage_account.estado.name
    TF_GRUPO                = azurerm_resource_group.plataforma.name
    ALMACEN_URL_PRIVADA     = azurerm_storage_account.datos["privada"].primary_blob_endpoint
    ALMACEN_URL_PUBLICADA   = azurerm_storage_account.datos["publicada"].primary_blob_endpoint
    ID_CARGA                = azurerm_user_assigned_identity.app["carga"].id
    CLIENT_ID_CARGA         = azurerm_user_assigned_identity.app["carga"].client_id
    ID_PANEL                = azurerm_user_assigned_identity.app["panel"].id
    CLIENT_ID_PANEL         = azurerm_user_assigned_identity.app["panel"].client_id
  }
}
