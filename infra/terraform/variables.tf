variable "environmentName" {
  description = "Deployment environment. Same allowed values as the Bicep param environmentName."
  type        = string
  default     = "prod"

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environmentName)
    error_message = "environmentName must be dev, staging, or prod."
  }
}

variable "workloadName" {
  description = "Workload short identifier. Same as the Bicep param workloadName."
  type        = string
  default     = "agenticapi"

  validation {
    condition     = can(regex("^[a-z0-9]{2,12}$", var.workloadName))
    error_message = "workloadName must be 2-12 lowercase letters or digits so CAF names and the Key Vault name stay valid."
  }
}

variable "location" {
  description = "Azure region. Null uses the resource group location, same as the Bicep default."
  type        = string
  default     = null
}

variable "zoneRedundant" {
  description = "Enable zone redundancy. Null defaults to true for prod and false otherwise, same as Bicep. True requires infrastructureSubnetId."
  type        = bool
  default     = null
}

variable "infrastructureSubnetId" {
  description = "Existing subnet resource ID for the Container Apps environment. Required when zone redundancy is enabled, including the prod default. This stack does not create a virtual network. Not a Bicep parameter; azurerm 4.78 rejects zone redundancy without a subnet."
  type        = string
  default     = null

  validation {
    condition = (
      var.infrastructureSubnetId == null ||
      can(regex("^(?i)/subscriptions/[^/]+/resourceGroups/[^/]+/providers/Microsoft\\.Network/virtualNetworks/[^/]+/subnets/[^/]+$", var.infrastructureSubnetId))
    )
    error_message = "infrastructureSubnetId must be an Azure subnet resource ID."
  }

  validation {
    condition = (
      !((var.zoneRedundant != null ? var.zoneRedundant : var.environmentName == "prod")) ||
      var.infrastructureSubnetId != null
    )
    error_message = "zoneRedundant is true (the prod default) but infrastructureSubnetId is null. Pass an existing subnet ID. This module does not create a virtual network."
  }
}

variable "containerImage" {
  description = "Container image reference. Required. Same as the Bicep param containerImage."
  type        = string

  validation {
    condition     = length(trimspace(var.containerImage)) > 0
    error_message = "containerImage is required."
  }
}

variable "minReplicas" {
  description = "Minimum replicas. Null defaults to 2 for prod and 0 otherwise."
  type        = number
  default     = null

  validation {
    condition     = try(var.minReplicas >= 0 && var.minReplicas <= 30, true)
    error_message = "minReplicas must be between 0 and 30."
  }
}

variable "maxReplicas" {
  description = "Maximum replicas. Null defaults to 15 for prod and 3 otherwise."
  type        = number
  default     = null

  validation {
    condition     = try(var.maxReplicas >= 1 && var.maxReplicas <= 30, true)
    error_message = "maxReplicas must be between 1 and 30."
  }
}

variable "tags" {
  description = "FinOps tags. Null uses Environment, Workload, CostCenter=RnD-CloudNative, and ManagedBy=Terraform-GitHubActions."
  type        = map(string)
  default     = null
}

variable "resourceGroupName" {
  description = "Existing resource group. The Bicep file is resource-group scoped and does not create one."
  type        = string

  validation {
    condition     = length(trimspace(var.resourceGroupName)) > 0
    error_message = "resourceGroupName is required."
  }
}
