# HCP Terraform policy test case. See hcp-tests/README.md.
# No provider blocks and no resources: a plan installs the provider (after the setup-time
# policy check) and changes nothing. No credentials are needed.

# DIAGNOSTIC: what does meta.version hold in a real run?
# "~> 5.15.0" allows only 5.15.x, and the newest 5.15.x is 5.15.0.
#   If meta.version is the RESOLVED version ("5.15.0"): all policies pass.
#   If meta.version is the CONSTRAINT as written ("~> 5.15.0"): core::semverconstraint gets a
#   constraint where it expects a version, and the freeze policy most likely reports an
#   evaluation error. Record which one you see in README section 15, item 1.
terraform {
  required_version = "= 1.17.3"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.15.0"
    }
  }
}
