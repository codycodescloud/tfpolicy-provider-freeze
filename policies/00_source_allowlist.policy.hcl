# Source layer: every provider, whatever its name, must come from an approved registry namespace.
# Provider policies run at setup time, before Terraform downloads the provider.
#
# Hand-written. Keep allowed_namespaces in step with providers.json:
# scripts/generate.py --check fails if they differ.

locals {
  allowed_namespaces = ["hashicorp"]
}

provider_policy "*" "allowed_sources" {
  # ENFORCEMENT LEVEL: must equal enforcement.source in providers.json (generate.py --check
  # compares them). Promote advisory -> mandatory_overridable -> mandatory by reviewed PR.
  enforcement_level = "mandatory_overridable"

  # Match on meta.namespace rather than parsing meta.source. The docs show meta.source as
  # "registry.terraform.io/hashicorp/aws", but a test cannot confirm that (mocks are not
  # normalised), and the namespace is unambiguous either way.
  enforce {
    condition     = core::contains(local.allowed_namespaces, meta.namespace)
    error_message = "Provider ${meta.source} is from namespace '${meta.namespace}', which is not on the approved list. Request an exception through the process in the README."
  }
}
