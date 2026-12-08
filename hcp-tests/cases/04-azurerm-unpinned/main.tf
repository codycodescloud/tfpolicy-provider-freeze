# HCP Terraform policy test case. See hcp-tests/README.md ("Why the cases look like this").
# Provider policies only see a provider that the plan actually uses, so each provider below
# has a provider block and one resource with count = 0. count = 0 means no instance is ever
# planned, so nothing can be created. The provider blocks hold obvious placeholders (all-zero
# IDs, .invalid hosts), never credentials: the run is expected to stop with a provider
# authentication error AFTER the policy evaluation, which is what this test reads.

# No version constraint: Terraform resolves the newest azurerm, 5.16.0.
# MEASURED 2026-12-08 (probe run run-buMsceAZKHZbY5hW): at the plan stage meta.version is the
# resolved version, so require_resolved_version passes and the freeze judges 5.16.0.
# EXPECT:
#   main, test/aws-, test/gcp-exclude-latest: all pass (5.16.0 is within main's azurerm cap)
#   test/azure-exclude-latest: freeze_hashicorp_azurerm fails, "Resolved version: 5.16.0"
terraform {
  required_version = "= 1.17.3"
  required_providers {
    azurerm = {
      source = "hashicorp/azurerm"
    }
  }
}

# ---- use each provider (see the header)

provider "azurerm" {
  features {}
  subscription_id                 = "00000000-0000-0000-0000-000000000000"
  tenant_id                       = "00000000-0000-0000-0000-000000000000"
  resource_provider_registrations = "none"
}

resource "azurerm_resource_group" "probe" {
  count    = 0
  name     = "tfpolicy-probe"
  location = "westus2"
}
