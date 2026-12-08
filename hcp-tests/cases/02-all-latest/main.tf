# HCP Terraform policy test case. See hcp-tests/README.md.
# No provider blocks and no resources: a plan installs the providers (after the setup-time
# policy check) and changes nothing. No credentials are needed.

# THE MAIN TEST. Every frozen provider at its current latest release (Terraform Registry,
# checked 2026-12-08). A test branch gives one cloud's providers their own earlier cutoff,
# just before their latest release, so only that cloud's freeze rules fail here.
# EXPECT (mandatory_overridable failures; a plan-only run reports them):
#   main                         all pass (main's caps are these versions)
#   test/aws-exclude-latest      freeze_hashicorp_aws fails
#   test/azure-exclude-latest    freeze_hashicorp_azurerm and freeze_hashicorp_azuread fail
#   test/gcp-exclude-latest      freeze_hashicorp_google fails
terraform {
  required_version = "= 1.17.3"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "= 6.75.0"
    }
    google = {
      source  = "hashicorp/google"
      version = "= 8.12.0"
    }
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "= 5.16.0"
    }
    azuread = {
      source  = "hashicorp/azuread"
      version = "= 3.10.0"
    }
    vault = {
      source  = "hashicorp/vault"
      version = "= 5.14.0"
    }
    tfe = {
      source  = "hashicorp/tfe"
      version = "= 0.84.0"
    }
  }
}
