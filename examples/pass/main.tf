# Documentation only. Never run terraform init, plan or apply on this file.
#
# A configuration that satisfies every layer of the policy set. Versions are the caps in
# providers.json at the time of writing (8.11.0 is a real release below the google cap);
# check README section 4 for the current values.
#
# Use exact "= x.y.z" pins. It is unconfirmed whether meta.version carries the resolved version
# or the constraint string as written (README section 15). An exact pin keeps the two the same
# apart from the "= " prefix, and makes a real run easy to interpret.

terraform {
  required_version = ">= 1.17.0"

  required_providers {
    # source layer: namespace "hashicorp" is on the allowlist
    # pinning layer: an exact version, so meta.version is resolved
    # freeze layer:  6.75.0 is the cap (published before 2026-12-05)
    aws = {
      source  = "hashicorp/aws"
      version = "= 6.75.0"
    }

    # freeze layer: any version at or below the cap passes, not only the cap itself
    google = {
      source  = "hashicorp/google"
      version = "= 8.11.0"
    }

    # freeze layer: the cap. The user's reported baseline (5.16.0) matches the verified cap.
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "= 5.16.0"
    }

    # freeze layer: a renamed local name is still matched, because the freeze filters on
    # meta.type, not on the name chosen here
    entra = {
      source  = "hashicorp/azuread"
      version = "= 3.10.0"
    }

    # freeze layer: the cap
    vault = {
      source  = "hashicorp/vault"
      version = "= 5.14.0"
    }

    # source layer: namespace "azure" is on the allowlist
    # freeze layer (watch tier): at or below the precautionary cap, advisory only
    azapi = {
      source  = "azure/azapi"
      version = "= 2.14.0"
    }
  }
}

# freeze layer: aliased configurations of a frozen provider are covered too
provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "secondary"
  region = "us-west-2"
}
