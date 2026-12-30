locals {
  entorno_comun = {
    ALMACEN_URL_PUBLICADA = var.almacen_url_publicada
    HORAS_MAXIMAS         = tostring(var.horas_maximas)
  }
}

# Donde se ejecutan los dos programas. Envía sus mensajes a Log Analytics.
resource "azurerm_container_app_environment" "este" {
  name                       = "cae-${local.nombre}"
  resource_group_name        = local.grupo
  location                   = local.region
  logs_destination           = "log-analytics"
  log_analytics_workspace_id = azurerm_log_analytics_workspace.este.id
  tags                       = local.etiquetas
}

# Descarga las licitaciones a la hora programada y termina sola.
resource "azurerm_container_app_job" "carga" {
  name                         = "job-carga"
  resource_group_name          = local.grupo
  location                     = local.region
  container_app_environment_id = azurerm_container_app_environment.este.id
  replica_timeout_in_seconds   = 3600
  replica_retry_limit          = 1
  tags                         = local.etiquetas

  schedule_trigger_config {
    cron_expression          = var.horario
    parallelism              = 1
    replica_completion_count = 1
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [var.id_carga]
  }

  template {
    container {
      name   = "carga"
      image  = var.imagen
      args   = ["cargar"]
      cpu    = 0.5
      memory = "1Gi"

      dynamic "env" {
        for_each = merge(local.entorno_comun, {
          ALMACEN_URL_PRIVADA = var.almacen_url_privada
          AZURE_CLIENT_ID     = var.client_id_carga
          MAX_PAGINAS         = tostring(var.max_paginas)
        })
        content {
          name  = env.key
          value = env.value
        }
      }
    }
  }
}

# La web pública, solo por HTTPS.
resource "azurerm_container_app" "panel" {
  name                         = "app-panel"
  resource_group_name          = local.grupo
  container_app_environment_id = azurerm_container_app_environment.este.id
  revision_mode                = "Single"
  tags                         = local.etiquetas

  identity {
    type         = "UserAssigned"
    identity_ids = [var.id_panel]
  }

  ingress {
    external_enabled           = true
    allow_insecure_connections = false
    target_port                = 8080
    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }

  template {
    min_replicas = 0 # sin visitas no hay coste; la primera tarda unos segundos
    max_replicas = 1

    container {
      name   = "panel"
      image  = var.imagen
      args   = ["panel"]
      cpu    = 0.25
      memory = "0.5Gi"

      dynamic "env" {
        for_each = merge(local.entorno_comun, {
          AZURE_CLIENT_ID = var.client_id_panel
        })
        content {
          name  = env.key
          value = env.value
        }
      }

      readiness_probe {
        transport = "HTTP"
        path      = "/salud"
        port      = 8080
      }
      liveness_probe {
        transport = "HTTP"
        path      = "/salud"
        port      = 8080
      }
    }
  }
}
