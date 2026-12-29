output "secretos_de_github" {
  description = "Se copian en Settings > Secrets and variables > Actions > Secrets. Ninguno es una clave: van ahí para que no salgan en los registros, que son públicos."
  value = {
    AZURE_TENANT_ID         = data.azurerm_client_config.actual.tenant_id
    AZURE_SUBSCRIPTION_ID   = var.suscripcion
    AZURE_CLIENT_ID_PLAN    = azurerm_user_assigned_identity.github["plan"].client_id
    AZURE_CLIENT_ID_APLICAR = azurerm_user_assigned_identity.github["aplicar"].client_id
    TF_CUENTA_ESTADO        = azurerm_storage_account.estado.name
    TF_GRUPO                = azurerm_resource_group.plataforma.name
  }
}
