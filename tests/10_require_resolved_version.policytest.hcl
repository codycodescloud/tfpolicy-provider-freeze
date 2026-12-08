# Tests for the pinning layer. Hand-written.

policytest {
  targets = ["../policies/10_require_resolved_version.policy.hcl"]
}

# pass: a resolved version
provider "aws" "has_version" {
  meta = {
    source    = "registry.terraform.io/hashicorp/aws"
    namespace = "hashicorp"
    type      = "aws"
    name      = "aws"
    version   = "6.0.0"
    alias     = null
  }
}

# fail: no resolved version (null, as the docs describe for an unpinned provider)
provider "aws" "no_version" {
  expect_failure = true
  meta = {
    source    = "registry.terraform.io/hashicorp/aws"
    namespace = "hashicorp"
    type      = "aws"
    name      = "aws"
    version   = null
    alias     = null
  }
}

# fail: applies to every provider, not only HashiCorp ones
provider "azapi" "no_version_other_namespace" {
  expect_failure = true
  meta = {
    source    = "registry.terraform.io/azure/azapi"
    namespace = "azure"
    type      = "azapi"
    name      = "azapi"
    version   = null
    alias     = null
  }
}
