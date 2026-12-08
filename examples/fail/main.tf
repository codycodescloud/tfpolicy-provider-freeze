# Documentation only. Never run terraform init, plan or apply on this file.
#
# Every provider below violates at least one layer of the policy set. The comment above each
# says which layer reports it and why. Versions above a cap, the prerelease and the lookalike
# sources are HYPOTHETICAL: they illustrate a violation and may not exist.

terraform {
  required_providers {
    # FREEZE: 6.76.0 is above the cap (6.75.0). Any release published after 2026-12-05 is
    # above the cap or listed in blocked_versions.
    aws = {
      source  = "hashicorp/aws"
      version = "= 6.76.0"
    }

    # FREEZE: prereleases are not allowed, even close to the cap
    google = {
      source  = "hashicorp/google"
      version = "= 8.13.0-beta.1"
    }

    # PINNING: no version constraint at all. The docs say meta.version is "null when no version
    # is specified", so the pinning layer fails it and the freeze (which treats null as not
    # allowed) fails it too. Without a constraint Terraform would pick the newest release,
    # exactly what the freeze must not allow.
    azurerm = {
      source = "hashicorp/azurerm"
    }

    # DEFAULT DENY: hashicorp/random is a HashiCorp provider that is not in providers.json,
    # so no verified cap exists for it. Add it with scripts/verify_caps.py first.
    random = {
      source  = "hashicorp/random"
      version = "= 3.9.1"
    }

    # SOURCE: a lookalike "aws" from an untrusted namespace. The freeze ignores it (wrong
    # namespace) and the source allowlist rejects it.
    aws_lookalike = {
      source  = "evil-corp/aws"
      version = "= 1.0.0"
    }

    # SOURCE: the legacy terraform-providers namespace is not on the allowlist
    legacy = {
      source  = "terraform-providers/null"
      version = "= 2.1.2"
    }
  }
}
