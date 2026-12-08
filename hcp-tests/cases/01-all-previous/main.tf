# HCP Terraform policy test case. See hcp-tests/README.md.
# No provider blocks and no resources: a plan installs the providers (after the setup-time
# policy check) and changes nothing. No credentials are needed.

# Every frozen provider at the release before its latest (Terraform Registry, 2026-12-08).
# The control for 02-all-latest.
# EXPECT on every branch (main, test/aws-, test/azure-, test/gcp-exclude-latest): all pass.
#   On main each is below its cap; on a test branch these are exactly the lowered caps.
terraform {
  required_version = "= 1.17.3"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "= 6.74.0"
    }
    google = {
      source  = "hashicorp/google"
      version = "= 8.11.0"
    }
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "= 5.15.0"
    }
    azuread = {
      source  = "hashicorp/azuread"
      version = "= 3.9.0"
    }
    vault = {
      source  = "hashicorp/vault"
      version = "= 5.13.0"
    }
    tfe = {
      source  = "hashicorp/tfe"
      version = "= 0.83.0"
    }
  }
}
