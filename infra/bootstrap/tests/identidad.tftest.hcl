# Comprueba quién puede entrar en Azure desde GitHub. Usa un Azure simulado: no necesita cuenta ni gasta.
mock_provider "azurerm" {
  mock_data "azurerm_client_config" {
    defaults = {
      tenant_id = "00000000-0000-0000-0000-000000000001"
      object_id = "00000000-0000-0000-0000-000000000002"
    }
  }
}

variables {
  suscripcion       = "00000000-0000-0000-0000-000000000000"
  repositorio       = "ejemplo/azure-ens-lab"
  propietario_id    = "1111111"
  repositorio_id    = "222222222"
  correo_avisos     = "avisos@example.org"
  presupuesto_desde = "2027-01-01T00:00:00Z"
}

run "solo_entra_este_repositorio" {
  command = plan
  assert {
    condition     = azurerm_federated_identity_credential.github["plan"].subject == "repo:ejemplo@1111111/azure-ens-lab@222222222:ref:refs/heads/main"
    error_message = "El plan solo puede calcularse desde main, con el formato que usan los repositorios nuevos."
  }
  assert {
    condition     = azurerm_federated_identity_credential.github["aplicar"].subject == "repo:ejemplo@1111111/azure-ens-lab@222222222:environment:azure"
    error_message = "Solo se puede aplicar desde el entorno azure, que exige aprobación."
  }
}

run "rechaza_un_nombre_en_lugar_del_numero" {
  command = plan
  variables { repositorio_id = "azure-ens-lab" }
  expect_failures = [var.repositorio_id]
}

run "los_planes_caducan_con_sus_versiones" {
  command = plan
  assert {
    condition     = one(azurerm_storage_management_policy.planes.rule[0].actions[0].version).delete_after_days_since_creation == 7
    error_message = "La cuenta guarda versiones: sin esta regla, un plan borrado se conservaría para siempre."
  }
}

run "la_identidad_del_plan_solo_lee_los_recursos" {
  command = plan
  assert {
    condition     = azurerm_role_assignment.plan_lector.role_definition_name == "Reader"
    error_message = "Quien calcula el plan no pasa por aprobación: no puede tener un rol que cambie recursos."
  }
}
