# Tests for the source layer. Hand-written.
# Every mock sets every meta attribute: an omitted attribute is an evaluation error, not null.

policytest {
  targets = ["../policies/00_source_allowlist.policy.hcl"]
}

# pass: HashiCorp namespace
provider "aws" "hashicorp_namespace" {
  meta = {
    source    = "registry.terraform.io/hashicorp/aws"
    namespace = "hashicorp"
    type      = "aws"
    name      = "aws"
    version   = "6.0.0"
    alias     = null
  }
}

# fail: the "azure" namespace is not on the list (azure/azapi was dropped from the freeze)
provider "azapi" "azure_namespace" {
  expect_failure = true
  meta = {
    source    = "registry.terraform.io/azure/azapi"
    namespace = "azure"
    type      = "azapi"
    name      = "azapi"
    version   = "2.0.0"
    alias     = null
  }
}

# fail: a lookalike "aws" provider from another namespace. The freeze block ignores it
# (see lookalike_namespace in 20_provider_freeze.policytest.hcl); this layer catches it.
provider "aws" "lookalike_namespace" {
  expect_failure = true
  meta = {
    source    = "registry.terraform.io/evil-corp/aws"
    namespace = "evil-corp"
    type      = "aws"
    name      = "aws"
    version   = "6.0.0"
    alias     = null
  }
}

# fail: the legacy terraform-providers namespace is not on the list
provider "aws" "terraform_providers_namespace" {
  expect_failure = true
  meta = {
    source    = "registry.terraform.io/terraform-providers/aws"
    namespace = "terraform-providers"
    type      = "aws"
    name      = "aws"
    version   = "6.0.0"
    alias     = null
  }
}

# fail: empty namespace
provider "aws" "empty_namespace" {
  expect_failure = true
  meta = {
    source    = "aws"
    namespace = ""
    type      = "aws"
    name      = "aws"
    version   = "6.0.0"
    alias     = null
  }
}

# fail: the rule applies to every provider name, including ones not in providers.json
provider "random" "unknown_provider_wrong_namespace" {
  expect_failure = true
  meta = {
    source    = "registry.terraform.io/evil-corp/random"
    namespace = "evil-corp"
    type      = "random"
    name      = "random"
    version   = "3.0.0"
    alias     = null
  }
}
