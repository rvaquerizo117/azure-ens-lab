# Guarda los mensajes de los programas, que es donde mira la alerta.
resource "azurerm_log_analytics_workspace" "este" {
  name                = "log-${local.nombre}"
  resource_group_name = local.grupo
  location            = local.region
  sku                 = "PerGB2018"
  retention_in_days   = 30
  daily_quota_gb      = 0.15 # tope: unos 4,6 GB al mes, por debajo de los 5 GB sin coste
  tags                = local.etiquetas
}

# A quién se avisa cuando salta una alerta.
resource "azurerm_monitor_action_group" "correo" {
  name                = "ag-${local.nombre}"
  resource_group_name = local.grupo
  short_name          = "licita"
  tags                = local.etiquetas
  email_receiver {
    name                    = "responsable"
    email_address           = var.correo_avisos
    use_common_alert_schema = true
  }
}

# Avisa de lo que NO ha pasado: cubre que la carga falle, que quede incompleta y que ni se inicie.
# La cuenta la hace la consulta, que devuelve una fila solo si falta la carga. Si contara Azure,
# lo haría por tramos de window_duration (24 h) y no por las horas de la consulta.
resource "azurerm_monitor_scheduled_query_rules_alert_v2" "falta_carga" {
  name                      = "alerta-falta-carga"
  resource_group_name       = local.grupo
  location                  = local.region
  description               = "No hay ninguna carga completa en las últimas ${var.horas_maximas} horas."
  severity                  = 2
  scopes                    = [azurerm_log_analytics_workspace.este.id]
  evaluation_frequency      = "PT1H"
  window_duration           = "P1D"
  query_time_range_override = "P2D"
  skip_query_validation     = true # la tabla no existe hasta el primer registro; por eso el union con una vacía
  tags                      = local.etiquetas

  criteria {
    query                   = <<-KQL
      union isfuzzy=true (datatable(TimeGenerated: datetime, Log_s: string)[]), ContainerAppConsoleLogs_CL
      | where TimeGenerated > ago(${var.horas_maximas}h)
      | where Log_s has '"evento": "carga_completa"'
      | summarize cargas = count()
      | where cargas == 0
    KQL
    time_aggregation_method = "Count"
    operator                = "GreaterThan"
    threshold               = 0
  }

  action {
    action_groups = [azurerm_monitor_action_group.correo.id]
  }
}
