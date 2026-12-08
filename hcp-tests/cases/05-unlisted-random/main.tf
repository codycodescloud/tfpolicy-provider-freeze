# HCP Terraform policy test case. See hcp-tests/README.md.
# No provider blocks and no resources: a plan installs the provider (after the setup-time
# policy check) and changes nothing. No credentials are needed.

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
