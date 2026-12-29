# Comprueba lo que no puede cambiar sin querer. Usa un Azure simulado: no necesita cuenta ni gasta.
mock_provider "azurerm" {
  mock_data "azurerm_resource_group" {
    defaults = { name = "rg-prueba", location = "westeurope" }
  }
}

variables {
  grupo         = "rg-prueba"
  correo_avisos = "avisos@example.org"
  imagen        = "ghcr.io/ejemplo/app@sha256:0000000000000000000000000000000000000000000000000000000000000000"
}

run "almacen_sin_claves_ni_acceso_anonimo" {
  command = plan
  assert {
    condition     = !azurerm_storage_account.datos.shared_access_key_enabled
    error_message = "El almacén no puede aceptar claves compartidas."
  }
  assert {
    condition     = !azurerm_storage_account.datos.allow_nested_items_to_be_public
    error_message = "Ningún contenedor puede ser público."
  }
  assert {
    condition     = azurerm_storage_account.datos.min_tls_version == "TLS1_2"
    error_message = "TLS 1.2 como mínimo."
  }
}

run "el_panel_solo_lee_lo_publicable" {
  command = plan
  assert {
    condition     = [for p in local.permisos : "${p.contenedor}:${p.rol}" if p.identidad == "panel"] == ["listo:Storage Blob Data Reader"]
    error_message = "El panel solo puede leer «listo»."
  }
}

run "los_datos_personales_caducan" {
  command = plan
  assert {
    # Lo borrado se puede recuperar durante unos días: cuentan los dos plazos. Los 2 que faltan
    # hasta 30 son margen, porque Azure no borra en el momento exacto.
    condition = (
      one(azurerm_storage_management_policy.caducidad.rule[0].actions[0].base_blob).delete_after_days_since_creation_greater_than
      + one(azurerm_storage_account.datos.blob_properties[0].delete_retention_policy).days
    ) <= 28
    error_message = "«bruto» no puede ser recuperable más de 30 días."
  }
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
