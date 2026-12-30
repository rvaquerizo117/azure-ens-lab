# Comprueba lo que no puede cambiar sin querer. Usa un Azure simulado: no necesita cuenta ni gasta.
mock_provider "azurerm" {
  mock_data "azurerm_resource_group" {
    defaults = { name = "rg-prueba", location = "westeurope" }
  }
}

variables {
  grupo                 = "rg-prueba"
  almacen_url_privada   = "https://privada.example.org/"
  almacen_url_publicada = "https://publicada.example.org/"
  id_carga              = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-licitaciones-base/providers/Microsoft.ManagedIdentity/userAssignedIdentities/carga"
  client_id_carga       = "00000000-0000-0000-0000-000000000011"
  id_panel              = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-licitaciones-base/providers/Microsoft.ManagedIdentity/userAssignedIdentities/panel"
  client_id_panel       = "00000000-0000-0000-0000-000000000012"
  correo_avisos         = "avisos@example.org"
  imagen                = "ghcr.io/ejemplo/app@sha256:0000000000000000000000000000000000000000000000000000000000000000"
}

run "el_panel_no_conoce_la_cuenta_privada" {
  command = plan
  assert {
    condition = { for e in azurerm_container_app.panel.template[0].container[0].env : e.name => e.value } == {
      ALMACEN_URL_PUBLICADA = var.almacen_url_publicada
      AZURE_CLIENT_ID       = var.client_id_panel
      HORAS_MAXIMAS         = "26"
    }
    error_message = "El panel solo recibe la dirección de la cuenta publicada."
  }
  assert {
    condition     = azurerm_container_app.panel.identity[0].identity_ids == toset([var.id_panel])
    error_message = "El panel usa su identidad, y ninguna más."
  }
}

run "la_carga_recibe_las_dos_cuentas_y_su_identidad" {
  command = plan
  assert {
    condition = { for e in azurerm_container_app_job.carga.template[0].container[0].env : e.name => e.value } == {
      ALMACEN_URL_PRIVADA   = var.almacen_url_privada
      ALMACEN_URL_PUBLICADA = var.almacen_url_publicada
      AZURE_CLIENT_ID       = var.client_id_carga
      HORAS_MAXIMAS         = "26"
      MAX_PAGINAS           = "30"
    }
    error_message = "La carga necesita las dos direcciones y su propia identidad."
  }
  assert {
    condition     = azurerm_container_app_job.carga.identity[0].identity_ids == toset([var.id_carga])
    error_message = "La carga usa su identidad, y ninguna más."
  }
}

run "rechaza_un_secreto_que_falta" {
  command = plan
  variables {
    almacen_url_privada   = ""
    almacen_url_publicada = ""
    id_carga              = ""
    client_id_carga       = ""
    id_panel              = ""
    client_id_panel       = ""
  }
  expect_failures = [
    var.almacen_url_privada, var.almacen_url_publicada, var.id_carga, var.client_id_carga, var.id_panel, var.client_id_panel,
  ]
}

run "el_panel_exige_https_y_escala_a_cero" {
  command = plan
  assert {
    condition     = !azurerm_container_app.panel.ingress[0].allow_insecure_connections
    error_message = "El panel no puede servir HTTP sin cifrar."
  }
  assert {
    condition     = azurerm_container_app.panel.template[0].min_replicas == 0
    error_message = "El panel debe escalar a cero para no gastar sin visitas."
  }
}

run "la_alerta_cuenta_las_horas_en_la_consulta" {
  command = plan
  assert {
    condition = alltrue([
      for parte in ["ago(${var.horas_maximas}h)", "summarize cargas = count()", "where cargas == 0"] :
      strcontains(azurerm_monitor_scheduled_query_rules_alert_v2.falta_carga.criteria[0].query, parte)
    ])
    error_message = "La consulta debe contar las cargas ella misma; si no, Azure cuenta por tramos de 24 horas."
  }
  assert {
    condition     = strcontains(azurerm_monitor_scheduled_query_rules_alert_v2.falta_carga.criteria[0].query, "union isfuzzy=true (datatable(")
    error_message = "La consulta debe funcionar antes de que exista la tabla de registros."
  }
  assert {
    condition = (
      azurerm_monitor_scheduled_query_rules_alert_v2.falta_carga.criteria[0].operator == "GreaterThan"
      && azurerm_monitor_scheduled_query_rules_alert_v2.falta_carga.criteria[0].threshold == 0
    )
    error_message = "La alerta debe saltar cuando la consulta devuelve una fila."
  }
}

run "rechaza_imagenes_sin_huella" {
  command = plan
  variables { imagen = "ghcr.io/ejemplo/app:latest" }
  expect_failures = [var.imagen]
}
