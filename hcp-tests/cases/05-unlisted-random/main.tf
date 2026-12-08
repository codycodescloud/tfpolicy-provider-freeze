# HCP Terraform policy test case. See hcp-tests/README.md ("Why the cases look like this").
# Provider policies only see a provider that the plan actually uses, so each provider below
# has a provider block and one resource with count = 0. count = 0 means no instance is ever
# planned, so nothing can be created. The provider blocks hold obvious placeholders (all-zero
# IDs, .invalid hosts), never credentials: the run is expected to stop with a provider
# authentication error AFTER the policy evaluation, which is what this test reads.

# random needs no configuration, so this plan finishes without an authentication error.
# EXPECT: hashicorp_unlisted fails (mandatory_overridable): random is not in providers.json.
# Source and pinning pass. 3.9.1 was published 2026-09-11, before the cutoff.
terraform {
  required_version = "= 1.17.3"
  required_providers {
    random = {
      source  = "hashicorp/random"
      version = "= 3.9.1"
    }
  }
}

# ---- use each provider (see the header)

resource "random_pet" "probe" {
  count = 0
}
