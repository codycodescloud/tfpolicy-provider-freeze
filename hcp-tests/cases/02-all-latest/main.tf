# HCP Terraform policy test case. See hcp-tests/README.md ("Why the cases look like this").
# Provider policies only see a provider that the plan actually uses, so each provider below
# has a provider block and one resource with count = 0. count = 0 means no instance is ever
# planned, so nothing can be created. The provider blocks hold obvious placeholders (all-zero
# IDs, .invalid hosts), never credentials: the run is expected to stop with a provider
# authentication error AFTER the policy evaluation, which is what this test reads.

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

# ---- use each provider (see the header)

provider "aws" {
  region = "us-east-1"
}

resource "aws_s3_bucket" "probe" {
  count  = 0
  bucket = "tfpolicy-probe"
}

provider "google" {
  project = "tfpolicy-probe"
  region  = "us-central1"
}

resource "google_storage_bucket" "probe" {
  count    = 0
  name     = "tfpolicy-probe"
  location = "US"
}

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

provider "azuread" {
  tenant_id = "00000000-0000-0000-0000-000000000000"
}

resource "azuread_group" "probe" {
  count            = 0
  display_name     = "tfpolicy-probe"
  security_enabled = true
}

provider "vault" {
  address = "https://vault.invalid:8200"
}

resource "vault_policy" "probe" {
  count  = 0
  name   = "tfpolicy-probe"
  policy = ""
}

provider "tfe" {
  hostname = "tfe.invalid"
}

resource "tfe_project" "probe" {
  count        = 0
  name         = "tfpolicy-probe"
  organization = "tfpolicy-probe"
}
