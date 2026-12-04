# =============================================================================
# Same ACA agentic resources as infra/bicep/main.bicep.
# Not the VM kb-platform design. Do not apply this and the Bicep file into
# the same resource group: the name suffix is a stable stand-in for Bicep
# uniqueString(), not a byte-identical hash.
# =============================================================================

data "azurerm_resource_group" "target" {
  name = var.resourceGroupName
}

data "azurerm_client_config" "current" {}

locals {
  is_prod = var.environmentName == "prod"

  zone_redundant = var.zoneRedundant != null ? var.zoneRedundant : local.is_prod
  min_replicas   = var.minReplicas != null ? var.minReplicas : (local.is_prod ? 2 : 0)
  max_replicas   = var.maxReplicas != null ? var.maxReplicas : (local.is_prod ? 15 : 3)
  retention_days = local.is_prod ? 60 : 30
  location       = var.location != null ? var.location : data.azurerm_resource_group.target.location

  default_tags = {
    Environment = var.environmentName
    Workload    = var.workloadName
    CostCenter  = "RnD-CloudNative"
    ManagedBy   = "Terraform-GitHubActions"
  }
  tags = var.tags != null ? var.tags : local.default_tags

  # 13-character stand-in for uniqueString(resourceGroup().id, workloadName, environmentName).
  suffix         = substr(sha1("${data.azurerm_resource_group.target.id}-${var.workloadName}-${var.environmentName}"), 0, 13)
  identity_name  = "id-${var.workloadName}-${var.environmentName}-${local.suffix}"
  law_name       = "log-${var.workloadName}-${var.environmentName}-${local.suffix}"
  appi_name      = "appi-${var.workloadName}-${var.environmentName}-${local.suffix}"
  key_vault_name = substr("kv${var.workloadName}${var.environmentName}${local.suffix}", 0, 24)
  cae_name       = "cae-${var.workloadName}-${var.environmentName}"
  ca_name        = "ca-${var.workloadName}-${var.environmentName}"
}

# 1. User-assigned managed identity (no static credentials for ACR or Key Vault)
resource "azurerm_user_assigned_identity" "app" {
  name                = local.identity_name
  location            = local.location
  resource_group_name = data.azurerm_resource_group.target.name
  tags                = local.tags
}

# 2. Log Analytics + workspace-based Application Insights
resource "azurerm_log_analytics_workspace" "app" {
  name                = local.law_name
  location            = local.location
  resource_group_name = data.azurerm_resource_group.target.name
  sku                 = "PerGB2018"
  retention_in_days   = local.retention_days
  tags                = local.tags
}

resource "azurerm_application_insights" "app" {
  name                = local.appi_name
  location            = local.location
  resource_group_name = data.azurerm_resource_group.target.name
  workspace_id        = azurerm_log_analytics_workspace.app.id
  application_type    = "web"
  tags                = local.tags
}

# 3. Key Vault: RBAC, 90-day soft delete, purge protection
resource "azurerm_key_vault" "app" {
  name                       = local.key_vault_name
  location                   = local.location
  resource_group_name        = data.azurerm_resource_group.target.name
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true
  soft_delete_retention_days = 90
  purge_protection_enabled   = true
  tags                       = local.tags
}

# 4. Container Apps environment. Zone redundancy follows zoneRedundant / prod,
# and Azure requires a subnet before that flag can be set.
resource "azurerm_container_app_environment" "app" {
  name                       = local.cae_name
  location                   = local.location
  resource_group_name        = data.azurerm_resource_group.target.name
  logs_destination           = "log-analytics"
  log_analytics_workspace_id = azurerm_log_analytics_workspace.app.id
  infrastructure_subnet_id   = var.infrastructureSubnetId
  // false is the provider default. Leave it unset unless redundancy is on, because
  // azurerm 4.78 requires infrastructure_subnet_id whenever this argument is set.
  zone_redundancy_enabled = local.zone_redundant ? true : null
  tags                    = local.tags
}

# 5. Container App: external 8080, /healthz, /readyz, HTTP scale, user-assigned identity
resource "azurerm_container_app" "app" {
  name                         = local.ca_name
  resource_group_name          = data.azurerm_resource_group.target.name
  container_app_environment_id = azurerm_container_app_environment.app.id
  revision_mode                = "Multiple"
  tags                         = local.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.app.id]
  }

  ingress {
    external_enabled = true
    target_port      = 8080
    transport        = "auto"

    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }

  template {
    min_replicas = local.min_replicas
    max_replicas = local.max_replicas

    container {
      name   = var.workloadName
      image  = var.containerImage
      cpu    = 1.0
      memory = "2Gi"

      env {
        name  = "APPLICATIONINSIGHTS_CONNECTION_STRING"
        value = azurerm_application_insights.app.connection_string
      }

      env {
        name  = "AZURE_CLIENT_ID"
        value = azurerm_user_assigned_identity.app.client_id
      }

      liveness_probe {
        transport        = "HTTP"
        path             = "/healthz"
        port             = 8080
        interval_seconds = 15
      }

      readiness_probe {
        transport        = "HTTP"
        path             = "/readyz"
        port             = 8080
        interval_seconds = 10
      }
    }

    http_scale_rule {
      name                = "http-concurrency-scale"
      concurrent_requests = "50"
    }
  }

  lifecycle {
    precondition {
      condition     = local.min_replicas <= local.max_replicas
      error_message = "minReplicas must be less than or equal to maxReplicas."
    }
  }
}
