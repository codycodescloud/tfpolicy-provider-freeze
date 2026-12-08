# Creates the HCP Terraform test harness for this branch:
#   - one Terraform policy (tfpolicy) policy set, sourced from this repo and branch
#   - one VCS-driven workspace per case in hcp-tests/cases/, attached to that policy set
#
# Run it yourself, with a token that can manage policies and workspaces in the org
# (terraform login, or TFE_TOKEN). It creates no cloud infrastructure, only HCP objects.
# Arguments are from the hashicorp/tfe 0.84.0 docs for tfe_policy_set and tfe_workspace.

terraform {
  required_version = "= 1.17.3"
  required_providers {
    tfe = {
      source  = "hashicorp/tfe"
      version = "= 0.84.0" # the frozen cap; see providers.json
    }
  }
}

variable "organization" {
  type    = string
  default = "codycodes-tfpolicy"
}

variable "repo" {
  type    = string
  default = "codycodescloud/tfpolicy-provider-freeze"
}

# The branch the workspaces (and, with policy_source = "vcs", the policy set) follow.
# main, or one of test/aws-exclude-latest, test/azure-exclude-latest, test/gcp-exclude-latest.
# The cases are the same on every branch; only the policies differ.
variable "branch" {
  type    = string
  default = "main"
}

# The org's GitHub connection: give exactly one of these (Settings -> Providers or
# Settings -> Version control in HCP Terraform shows them).
variable "github_app_installation_id" {
  type    = string
  default = null
}

variable "oauth_token_id" {
  type    = string
  default = null

  validation {
    condition     = (var.oauth_token_id == null) != (var.github_app_installation_id == null)
    error_message = "Set exactly one of oauth_token_id or github_app_installation_id."
  }
}

# tfpolicy version HCP Terraform evaluates with. The provider docs say tfpolicy sets default to
# "latest", which would track new releases during the freeze. 0.5.0 is the version this repo
# was tested with (published 2026-10-15).
# HCP accepted "0.5.0" for an individually managed tfpolicy set on 2026-12-08.
variable "policy_tool_version" {
  type    = string
  default = "0.5.0"
}

locals {
  cases = toset([
    "01-all-previous",
    "02-all-latest",
    "03-azurerm-tilde",
    "04-azurerm-unpinned",
    "05-unlisted-random",
  ])
}

resource "tfe_workspace" "case" {
  for_each = local.cases

  name              = "tfpolicy-test-${each.key}"
  organization      = var.organization
  description       = "tfpolicy provider-freeze test case ${each.key}. Plans only; no resources."
  terraform_version = "1.17.3" # exact: published 2026-12-02, before the cutoff
  working_directory = "hcp-tests/cases/${each.key}"
  auto_apply        = false
  queue_all_runs    = false # queue the first plan by hand after the policy set exists
  tags = {
    purpose = "tfpolicy-test"
  }

  vcs_repo {
    identifier                 = var.repo
    branch                     = var.branch
    oauth_token_id             = var.oauth_token_id
    github_app_installation_id = var.github_app_installation_id
  }
}

# How the policy set gets its policies. All three are tfe_policy_set with kind = "tfpolicy";
# they differ only in where the .policy.hcl files come from.
#
#   "vcs"  - HCP pulls policies/ from var.repo at var.branch. Updates on every push.
#   "slug" - Terraform tars ../../policies (tfe_slug) and uploads it on each apply.
#            No VCS connection needed.
#   "ids"  - the set points at policies that already exist (var.policy_ids). Nothing
#            uploads their code: change it with tfctl (see ../README.md, "Free plan").
#
# "vcs" and "slug" make a *versioned* policy set. The HCP Terraform free plan allows 0 of
# those (entitlement versioned-policy-set-limit = 0; the API answers "The organization has
# reached the limit of 0 versioned policy sets"), so the free plan must use "ids".
# The policies for "ids" can't be made here: tfe 0.84.0's tfe_policy rejects
# kind = "tfpolicy" ('expected kind to be one of ["opa" "sentinel"]'), tested 2026-12-08.
variable "policy_source" {
  type    = string
  default = "ids"

  validation {
    condition     = contains(["vcs", "slug", "ids"], var.policy_source)
    error_message = "policy_source must be vcs, slug or ids."
  }
}

# For policy_source = "ids": the pol- ids of 00_source_allowlist,
# 10_require_resolved_version and 20_provider_freeze, made with tfctl.
variable "policy_ids" {
  type    = list(string)
  default = []

  validation {
    condition     = alltrue([for id in var.policy_ids : startswith(id, "pol-")])
    error_message = "policy_ids must be pol- ids."
  }
}

data "tfe_slug" "policies" {
  count       = var.policy_source == "slug" ? 1 : 0
  source_path = "${path.module}/../../policies"
}

resource "tfe_policy_set" "freeze_test" {
  name                = "provider-freeze-test"
  description         = "tfpolicy provider freeze (HCSEC-2026-64), branch ${var.branch}. Test only."
  organization        = var.organization
  kind                = "tfpolicy"
  policy_tool_version = var.policy_tool_version
  workspace_ids       = [for ws in tfe_workspace.case : ws.id]

  policy_ids    = var.policy_source == "ids" ? var.policy_ids : null
  slug          = var.policy_source == "slug" ? data.tfe_slug.policies[0] : null
  policies_path = var.policy_source == "vcs" ? "policies" : null

  dynamic "vcs_repo" {
    for_each = var.policy_source == "vcs" ? [1] : []
    content {
      identifier                 = var.repo
      branch                     = var.branch
      oauth_token_id             = var.oauth_token_id
      github_app_installation_id = var.github_app_installation_id
    }
  }

  lifecycle {
    precondition {
      condition     = var.policy_source != "ids" || length(var.policy_ids) > 0
      error_message = "policy_source = \"ids\" needs policy_ids (see ../README.md, \"Free plan\")."
    }
  }
}

output "workspaces" {
  value = { for k, ws in tfe_workspace.case : k => ws.html_url }
}
