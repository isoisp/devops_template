# =============================================================================
# AoYin ACA agentic stack — Terraform equivalent of ../bicep/main.bicep
# Remote backend is intentionally unconfigured. The caller supplies one
# (partial backend config or a backend block) before shared plan/apply.
# Do not commit storage keys, SAS tokens, or a fabricated dependency lock.
# =============================================================================

terraform {
  required_version = ">= 1.9.0, < 2.0.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "5.15.0"
    }
  }
}

provider "azurerm" {
  features {
    key_vault {
      purge_soft_delete_on_destroy    = false
      recover_soft_deleted_key_vaults = true
    }
  }

  # Deploy identities often cannot register resource providers.
  resource_provider_registrations = "none"
}
