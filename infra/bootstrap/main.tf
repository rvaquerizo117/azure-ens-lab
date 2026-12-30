# Lo que tiene que existir antes que el resto y no se destruye con él: grupos de recursos,
# presupuesto, estado remoto, identidades y, en almacen.tf, los datos. Se aplica una vez, a mano, con `az login`.
terraform {
  required_version = "~> 1.17"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.16"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7"
    }
  }
}

provider "azurerm" {
  features {}
  subscription_id     = var.suscripcion
  storage_use_azuread = true

  # Se registran aquí porque la identidad de despliegue no tiene permiso para hacerlo.
  resource_provider_registrations = "none"
  resource_providers_to_register = [
    "Microsoft.App",
    "Microsoft.Consumption",
    "Microsoft.Insights",
    "Microsoft.ManagedIdentity",
    "Microsoft.OperationalInsights",
    "Microsoft.Storage",
  ]
}

data "azurerm_client_config" "actual" {}

locals {
  etiquetas = { proyecto = var.nombre, gestion = "terraform" }
  emisor    = "https://token.actions.githubusercontent.com"

  # Así se presenta GitHub ante Azure: repo:usuario@número/repositorio@número:…
  origen = format("repo:%s@%s/%s@%s",
    split("/", var.repositorio)[0], var.propietario_id,
    split("/", var.repositorio)[1], var.repositorio_id,
  )

  # Los únicos roles que GitHub puede asignar. Sin este límite, quien controlara el despliegue
  # podría darse a sí mismo el rol de propietario.
  roles_asignables = {
    datos_colaborador = "ba92f5b4-2d11-453d-a403-e96b0029c9fe" # Storage Blob Data Contributor
    datos_lector      = "2a2b9908-6ea1-4ae2-8e65-a410df84e7d1" # Storage Blob Data Reader
  }
  lista_roles = join(", ", values(local.roles_asignables))
}

# Lo que permanece: estado de Terraform, identidades y presupuestos.
resource "azurerm_resource_group" "base" {
  name     = "rg-${var.nombre}-base"
  location = var.region
  tags     = local.etiquetas
}

# Donde se despliega la plataforma. Su contenido se puede destruir; el grupo permanece.
resource "azurerm_resource_group" "plataforma" {
  name     = "rg-${var.nombre}"
  location = var.region
  tags     = local.etiquetas
}

# Un aviso de gasto por correo para el grupo base y otro para el de la plataforma. El de los datos no tiene.
resource "azurerm_consumption_budget_resource_group" "aviso" {
  for_each          = { base = azurerm_resource_group.base.id, plataforma = azurerm_resource_group.plataforma.id }
  name              = "presupuesto-${each.key}"
  resource_group_id = each.value
  amount            = var.presupuesto_mensual
  time_grain        = "Monthly"

  time_period {
    start_date = var.presupuesto_desde
  }

  # Avisa, no corta: Azure no detiene los recursos al llegar al presupuesto.
  dynamic "notification" {
    for_each = { mitad = ["Actual", 50], total = ["Actual", 100], prevision = ["Forecasted", 100] }
    content {
      operator       = "GreaterThanOrEqualTo"
      threshold_type = notification.value[0]
      threshold      = notification.value[1]
      contact_emails = [var.correo_avisos]
    }
  }
}

# Seis caracteres al azar: el nombre de un Storage Account debe ser único en todo Azure.
resource "random_string" "sufijo" {
  length  = 6
  special = false
  upper   = false
}

# Guarda el estado de Terraform y los planes pendientes de aprobar.
resource "azurerm_storage_account" "estado" {
  name                            = "sttfestado${random_string.sufijo.result}"
  resource_group_name             = azurerm_resource_group.base.name
  location                        = azurerm_resource_group.base.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  shared_access_key_enabled       = false # solo identidades de Entra ID
  allow_nested_items_to_be_public = false
  local_user_enabled              = false
  default_to_oauth_authentication = true
  tags                            = local.etiquetas

  blob_properties {
    versioning_enabled = true
    delete_retention_policy { days = 30 }
    container_delete_retention_policy { days = 30 }
  }
}

# Un contenedor para el estado y otro para los planes, porque sus permisos son distintos.
resource "azurerm_storage_container" "estado" {
  for_each           = toset(["estado", "planes"])
  name               = each.key
  storage_account_id = azurerm_storage_account.estado.id

  depends_on = [azurerm_role_assignment.yo]
}

# Borra los planes a los 7 días: ya se han aplicado o han caducado.
resource "azurerm_storage_management_policy" "planes" {
  storage_account_id = azurerm_storage_account.estado.id
  rule {
    name    = "borrar-planes"
    enabled = true
    filters {
      prefix_match = ["planes/"]
      blob_types   = ["blockBlob"]
    }
    actions {
      base_blob { delete_after_days_since_creation_greater_than = 7 }
      version { delete_after_days_since_creation = 7 } # al borrar, Azure guarda una versión
    }
  }
}

# Quien ejecuta bootstrap puede escribir en el almacén del estado.
resource "azurerm_role_assignment" "yo" {
  scope                = azurerm_storage_account.estado.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azurerm_client_config.actual.object_id
}

# Las dos identidades con las que GitHub entra en Azure. No hay ninguna para los pull requests: un cambio propuesto nunca llega a Azure.
# La que calcula el plan no puede cambiar la plataforma. La que aplica exige que una persona apruebe en GitHub.
resource "azurerm_user_assigned_identity" "github" {
  for_each            = toset(["plan", "aplicar"])
  name                = "id-github-${each.key}"
  resource_group_name = azurerm_resource_group.base.name
  location            = azurerm_resource_group.base.location
  tags                = local.etiquetas
}

# Azure solo acepta a GitHub desde main, para el plan, y desde el entorno aprobado, para aplicar.
resource "azurerm_federated_identity_credential" "github" {
  for_each = {
    plan    = { identidad = "plan", sujeto = "ref:refs/heads/main" }
    aplicar = { identidad = "aplicar", sujeto = "environment:azure" }
  }
  name                      = each.key
  user_assigned_identity_id = azurerm_user_assigned_identity.github[each.value.identidad].id
  issuer                    = local.emisor
  audience                  = ["api://AzureADTokenExchange"]
  subject                   = "${local.origen}:${each.value.sujeto}"
}

# El plan puede leer la plataforma.
resource "azurerm_role_assignment" "plan_lector" {
  scope                = azurerm_resource_group.plataforma.id
  role_definition_name = "Reader"
  principal_id         = azurerm_user_assigned_identity.github["plan"].principal_id
  principal_type       = "ServicePrincipal"
}

# El plan puede hacer además las consultas del rol comparador.
resource "azurerm_role_assignment" "plan_comparador" {
  scope              = azurerm_resource_group.plataforma.id
  role_definition_id = azurerm_role_definition.comparador.role_definition_resource_id
  principal_id       = azurerm_user_assigned_identity.github["plan"].principal_id
  principal_type     = "ServicePrincipal"
}

# Permite consultar las claves de los servicios.
# Para comparar lo que hay con el código, Terraform las necesita y Reader no lo permite.
# La consulta de claves de Storage sobra desde que los datos no están en este grupo. Las aplicaciones no guardan secretos. La de Log Analytics sí
# sirve, y además queda en el estado: quien controle main podría enviar registros falsos y callar la alerta.
resource "azurerm_role_definition" "comparador" {
  name        = "Comparador de Terraform (${var.nombre})"
  scope       = azurerm_resource_group.plataforma.id
  description = "Consultas que necesita terraform plan además de Reader."
  permissions {
    actions = [
      "Microsoft.App/containerApps/listSecrets/action",
      "Microsoft.App/jobs/listSecrets/action",
      "Microsoft.OperationalInsights/workspaces/sharedKeys/action",
      "Microsoft.Storage/storageAccounts/listKeys/action",
    ]
  }
  assignable_scopes = [azurerm_resource_group.plataforma.id]
}

# El plan puede leer el estado y guardar el plan, pero no cambiar el estado.
resource "azurerm_role_assignment" "plan_estado" {
  for_each             = { estado = "Storage Blob Data Reader", planes = "Storage Blob Data Contributor" }
  scope                = azurerm_storage_container.estado[each.key].id
  role_definition_name = each.value
  principal_id         = azurerm_user_assigned_identity.github["plan"].principal_id
  principal_type       = "ServicePrincipal"
}

# Aplicar puede crear, cambiar y borrar los recursos de la plataforma.
resource "azurerm_role_assignment" "aplicar_recursos" {
  scope                = azurerm_resource_group.plataforma.id
  role_definition_name = "Contributor"
  principal_id         = azurerm_user_assigned_identity.github["aplicar"].principal_id
  principal_type       = "ServicePrincipal"
}

# Aplicar puede leer el plan y actualizar el estado.
resource "azurerm_role_assignment" "aplicar_estado" {
  for_each             = azurerm_storage_container.estado
  scope                = each.value.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_user_assigned_identity.github["aplicar"].principal_id
  principal_type       = "ServicePrincipal"
}

# Aplicar puede asignar dos roles de blobs dentro de la plataforma, donde no hay datos, y ningún otro.
resource "azurerm_role_assignment" "aplicar_permisos" {
  scope                = azurerm_resource_group.plataforma.id
  role_definition_name = "Role Based Access Control Administrator"
  principal_id         = azurerm_user_assigned_identity.github["aplicar"].principal_id
  principal_type       = "ServicePrincipal"
  description          = "Solo puede asignar o quitar lectura y escritura de blobs a identidades de servicio."
  condition_version    = "2.0"
  condition            = <<-EOT
    (
      (!(ActionMatches{'Microsoft.Authorization/roleAssignments/write'}))
      OR
      (
        @Request[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAnyValues:GuidEquals {${local.lista_roles}}
        AND
        @Request[Microsoft.Authorization/roleAssignments:PrincipalType] ForAnyOfAnyValues:StringEqualsIgnoreCase {'ServicePrincipal'}
      )
    )
    AND
    (
      (!(ActionMatches{'Microsoft.Authorization/roleAssignments/delete'}))
      OR
      (
        @Resource[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAnyValues:GuidEquals {${local.lista_roles}}
        AND
        @Resource[Microsoft.Authorization/roleAssignments:PrincipalType] ForAnyOfAnyValues:StringEqualsIgnoreCase {'ServicePrincipal'}
      )
    )
  EOT
}
