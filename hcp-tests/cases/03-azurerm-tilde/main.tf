# HCP Terraform policy test case. See hcp-tests/README.md ("Why the cases look like this").
# Provider policies only see a provider that the plan actually uses, so each provider below
# has a provider block and one resource with count = 0. count = 0 means no instance is ever
# planned, so nothing can be created. The provider blocks hold obvious placeholders (all-zero
# IDs, .invalid hosts), never credentials: the run is expected to stop with a provider
# authentication error AFTER the policy evaluation, which is what this test reads.

# "~> 5.15.0" allows only 5.15.x; the newest 5.15.x is 5.15.0.
# MEASURED 2026-12-08 (probe run run-VqrqH9rz6WzF9dP1): at the plan stage meta.version is the
# RESOLVED version ("5.15.0"), not the constraint as written, so a ~> constraint works.
# EXPECT on every branch: all policies pass.
terraform {
  required_version = "= 1.17.3"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.15.0"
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
