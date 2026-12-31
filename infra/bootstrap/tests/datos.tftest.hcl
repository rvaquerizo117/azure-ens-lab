# Comprueba dónde se guardan los datos y quién entra en ellos. Usa un Azure simulado: no necesita cuenta ni gasta.
# El simulador no crea nada, así que los identificadores se le dan hechos y distintos para cada pieza.
mock_provider "azurerm" {
  mock_data "azurerm_client_config" {
    defaults = {
      tenant_id = "00000000-0000-0000-0000-000000000001"
      object_id = "00000000-0000-0000-0000-000000000002"
    }
  }
}

override_resource {
  target = azurerm_resource_group.base
  values = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-licitaciones-base"
  }
}

override_resource {
  target = azurerm_resource_group.plataforma
  values = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-licitaciones"
  }
}

override_resource {
  target = azurerm_resource_group.datos
  values = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-licitaciones-datos"
  }
}

override_resource {
  target = azurerm_storage_account.datos["privada"]
  values = {
    id                    = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-licitaciones-datos/providers/Microsoft.Storage/storageAccounts/privada"
    primary_blob_endpoint = "https://privada.example.org/"
  }
}

override_resource {
  target = azurerm_storage_account.datos["publicada"]
  values = {
    id                    = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-licitaciones-datos/providers/Microsoft.Storage/storageAccounts/publicada"
    primary_blob_endpoint = "https://publicada.example.org/"
  }
}

override_resource {
  target = azurerm_storage_account.estado
  values = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-licitaciones-base/providers/Microsoft.Storage/storageAccounts/cuenta-estado"
  }
}

override_resource {
  target = azurerm_storage_container.capa["bruto"]
  values = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-licitaciones-datos/providers/Microsoft.Storage/storageAccounts/privada/blobServices/default/containers/bruto"
  }
}

override_resource {
  target = azurerm_storage_container.capa["limpio"]
  values = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-licitaciones-datos/providers/Microsoft.Storage/storageAccounts/privada/blobServices/default/containers/limpio"
  }
}

override_resource {
  target = azurerm_storage_container.capa["listo"]
  values = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-licitaciones-datos/providers/Microsoft.Storage/storageAccounts/publicada/blobServices/default/containers/listo"
  }
}

override_resource {
  target = azurerm_storage_container.estado["estado"]
  values = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-licitaciones-base/providers/Microsoft.Storage/storageAccounts/cuenta-estado/blobServices/default/containers/estado"
  }
}

override_resource {
  target = azurerm_storage_container.estado["planes"]
  values = {
    id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-licitaciones-base/providers/Microsoft.Storage/storageAccounts/cuenta-estado/blobServices/default/containers/planes"
  }
}

override_resource {
  target = azurerm_user_assigned_identity.app["carga"]
  values = {
    id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-licitaciones-base/providers/Microsoft.ManagedIdentity/userAssignedIdentities/carga"
    principal_id = "00000000-0000-0000-0000-000000000011"
    client_id    = "00000000-0000-0000-0000-000000000111"
  }
}

override_resource {
  target = azurerm_user_assigned_identity.app["panel"]
  values = {
    id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-licitaciones-base/providers/Microsoft.ManagedIdentity/userAssignedIdentities/panel"
    principal_id = "00000000-0000-0000-0000-000000000012"
    client_id    = "00000000-0000-0000-0000-000000000112"
  }
}

override_resource {
  target = azurerm_user_assigned_identity.github["plan"]
  values = {
    id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-licitaciones-base/providers/Microsoft.ManagedIdentity/userAssignedIdentities/plan"
    principal_id = "00000000-0000-0000-0000-000000000013"
    client_id    = "00000000-0000-0000-0000-000000000113"
  }
}

override_resource {
  target = azurerm_user_assigned_identity.github["aplicar"]
  values = {
    id           = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-licitaciones-base/providers/Microsoft.ManagedIdentity/userAssignedIdentities/aplicar"
    principal_id = "00000000-0000-0000-0000-000000000014"
    client_id    = "00000000-0000-0000-0000-000000000114"
  }
}

override_resource {
  target = azurerm_role_definition.comparador
  values = {
    role_definition_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/providers/Microsoft.Authorization/roleDefinitions/comparador"
  }
}

override_resource {
  target = azurerm_role_definition.datos["leer"]
  values = {
    role_definition_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/providers/Microsoft.Authorization/roleDefinitions/leer"
  }
}

override_resource {
  target = azurerm_role_definition.datos["escribir"]
  values = {
    role_definition_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/providers/Microsoft.Authorization/roleDefinitions/escribir"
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

run "cada_contenedor_en_su_cuenta" {
  assert {
    condition = { for c in azurerm_storage_container.capa : c.name => basename(c.storage_account_id) } == {
      bruto = "privada", limpio = "privada", listo = "publicada"
    }
    error_message = "«bruto» y «limpio» van en la cuenta privada, y «listo», en la publicada."
  }
  assert {
    condition     = alltrue([for c in azurerm_storage_account.datos : c.resource_group_name == "rg-licitaciones-datos"])
    error_message = "Las cuentas van en su propio grupo."
  }
}

run "cuentas_sin_claves_ni_acceso_anonimo" {
  assert {
    condition = alltrue([
      for c in azurerm_storage_account.datos :
      !c.shared_access_key_enabled && !c.local_user_enabled && !c.allow_nested_items_to_be_public && c.min_tls_version == "TLS1_2"
    ])
    error_message = "Ninguna cuenta admite claves, usuarios locales, contenedores públicos ni TLS anterior a 1.2."
  }
}

run "los_expedientes_caducan" {
  assert {
    condition = (
      basename(azurerm_storage_management_policy.caducidad.storage_account_id) == "privada"
      && one(azurerm_storage_management_policy.caducidad.rule[0].filters).prefix_match == toset(["bruto/"])
      && azurerm_storage_management_policy.caducidad.rule[0].enabled
    )
    error_message = "El borrado tiene que estar encendido, en la cuenta privada, y mirar «bruto»."
  }
  assert {
    condition     = one(azurerm_storage_management_policy.caducidad.rule[0].filters).blob_types == toset(["blockBlob", "appendBlob"])
    error_message = "El borrado tiene que incluir los blobs de anexión: si no, un archivo de ese tipo no caduca."
  }
  assert {
    # Lo borrado se puede recuperar durante unos días: cuentan los dos plazos. Los 2 que faltan
    # hasta 30 son margen, porque Azure no borra en el momento exacto.
    condition = (
      one(azurerm_storage_management_policy.caducidad.rule[0].actions[0].base_blob).delete_after_days_since_creation_greater_than
      + one(azurerm_storage_account.datos["privada"].blob_properties[0].delete_retention_policy).days
    ) <= 28
    error_message = "«bruto» no puede ser recuperable más de 30 días."
  }
  assert {
    # Azure no borra un archivo mientras tenga copias instantáneas. Sin ellas en la regla, o sin plazo, falla.
    condition = try(
      one(azurerm_storage_management_policy.caducidad.rule[0].actions[0].snapshot).delete_after_days_since_creation_greater_than
      + one(azurerm_storage_account.datos["privada"].blob_properties[0].delete_retention_policy).days <= 28,
      false
    )
    error_message = "Las copias instantáneas de «bruto» tienen que borrarse, y no ser recuperables más de 30 días."
  }
}

# Todos los permisos que da bootstrap, uno por línea: quién, dónde y con qué rol. Mira lo que recibe cada
# asignación y no la lista del código, para que una errata allí se vea aquí. comprobar.sh falla si falta alguna.
run "lista_completa_de_permisos" {
  assert {
    condition = toset([
      for p in concat(
        [
          azurerm_role_assignment.yo,
          azurerm_role_assignment.plan_lector,
          azurerm_role_assignment.plan_comparador,
          azurerm_role_assignment.aplicar_recursos,
        ],
        values(azurerm_role_assignment.plan_estado),
        values(azurerm_role_assignment.aplicar_estado),
        values(azurerm_role_assignment.aplicar_identidades),
        values(azurerm_role_assignment.datos),
        ) : join(" ", [
          lookup(merge(
            { (data.azurerm_client_config.actual.object_id) = "propietario" },
            { for n, i in azurerm_user_assigned_identity.github : i.principal_id => n },
            { for n, i in azurerm_user_assigned_identity.app : i.principal_id => n },
          ), p.principal_id, "desconocido"),
          "${element(split("/", p.scope), 4)}/${basename(p.scope)}",
          lookup(merge(
            { (azurerm_role_definition.comparador.role_definition_resource_id) = "comparador" },
            { for n, r in azurerm_role_definition.datos : r.role_definition_resource_id => n },
          ), p.role_definition_id, p.role_definition_name),
      ])
      ]) == toset([
      "propietario rg-licitaciones-base/cuenta-estado Storage Blob Data Contributor",
      "plan rg-licitaciones/rg-licitaciones Reader",
      "plan rg-licitaciones/rg-licitaciones comparador",
      "plan rg-licitaciones-base/estado Storage Blob Data Reader",
      "plan rg-licitaciones-base/planes Storage Blob Data Contributor",
      "aplicar rg-licitaciones/rg-licitaciones Contributor",
      "aplicar rg-licitaciones-base/estado Storage Blob Data Contributor",
      "aplicar rg-licitaciones-base/planes Storage Blob Data Contributor",
      "aplicar rg-licitaciones-base/carga Managed Identity Operator",
      "aplicar rg-licitaciones-base/panel Managed Identity Operator",
      "carga rg-licitaciones-datos/bruto escribir",
      "carga rg-licitaciones-datos/limpio leer",
      "carga rg-licitaciones-datos/limpio escribir",
      "carga rg-licitaciones-datos/listo leer",
      "carga rg-licitaciones-datos/listo escribir",
      "panel rg-licitaciones-datos/listo leer",
    ])
    error_message = "Los permisos no son los de esta lista: sobra uno, falta uno o apunta a otro sitio."
  }
}

# Lo que permite cada rol propio, entero: una acción de más no se vería en la lista de permisos.
run "acciones_de_los_roles_propios" {
  assert {
    condition = toset(flatten([
      for n, r in merge(azurerm_role_definition.datos, { comparador = azurerm_role_definition.comparador }) : [
        for p in r.permissions : [for a in flatten([for l in [p.actions, p.data_actions] : l if l != null]) : "${n} ${a}"]
      ]
      ])) == toset([
      "leer Microsoft.Storage/storageAccounts/blobServices/containers/blobs/read",
      "escribir Microsoft.Storage/storageAccounts/blobServices/containers/blobs/write",
      "comparador Microsoft.App/containerApps/listSecrets/action",
      "comparador Microsoft.App/jobs/listSecrets/action",
      "comparador Microsoft.OperationalInsights/workspaces/sharedKeys/action",
    ])
    error_message = "Un rol propio permite algo que no está en esta lista, o le falta una acción."
  }
}

run "identidades_fuera_de_la_plataforma" {
  assert {
    condition = alltrue([
      for i in concat(values(azurerm_user_assigned_identity.github), values(azurerm_user_assigned_identity.app)) :
      i.resource_group_name == "rg-licitaciones-base"
    ])
    error_message = "En el grupo de la plataforma, aplicar podría añadir una credencial a estas identidades y usarlas desde fuera."
  }
}

run "github_recibe_cada_dato_en_su_sitio" {
  assert {
    condition = (
      output.secretos_de_github.ALMACEN_URL_PRIVADA == "https://privada.example.org/"
      && output.secretos_de_github.ALMACEN_URL_PUBLICADA == "https://publicada.example.org/"
      && basename(output.secretos_de_github.ID_CARGA) == "carga"
      && basename(output.secretos_de_github.ID_PANEL) == "panel"
      && output.secretos_de_github.CLIENT_ID_CARGA == azurerm_user_assigned_identity.app["carga"].client_id
      && output.secretos_de_github.CLIENT_ID_PANEL == azurerm_user_assigned_identity.app["panel"].client_id
    )
    error_message = "Una dirección o una identidad está cambiada por otra."
  }
}
