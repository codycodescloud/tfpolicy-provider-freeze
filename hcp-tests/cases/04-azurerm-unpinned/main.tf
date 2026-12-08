# HCP Terraform policy test case. See hcp-tests/README.md.
# No provider blocks and no resources: a plan installs the provider (after the setup-time
# policy check) and changes nothing. No credentials are needed.

# DIAGNOSTIC: no version constraint. Terraform would resolve the newest azurerm (5.16.0).
#   If meta.version is null when no version is SPECIFIED (as the docs say):
#     require_resolved_version fails AND freeze_hashicorp_azurerm fails (null is not allowed),
#     on every branch.
#   If meta.version is the RESOLVED version ("5.16.0"):
#     main and the aws/gcp test branches: nothing fails (5.16.0 is within main's cap);
#     test/azure-exclude-latest: only freeze_hashicorp_azurerm fails, "Resolved version: 5.16.0".
terraform {
  required_version = "= 1.17.3"
  required_providers {
    azurerm = {
      source = "hashicorp/azurerm"
    }
  }
}
