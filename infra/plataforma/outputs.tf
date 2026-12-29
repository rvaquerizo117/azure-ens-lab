output "panel" {
  value = "https://${azurerm_container_app.panel.ingress[0].fqdn}"
}

output "tarea_de_carga" {
  value = azurerm_container_app_job.carga.name
}
