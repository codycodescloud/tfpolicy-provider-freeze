# Pinning layer: a provider with no resolved version cannot slip past the version rules.
#
# Hand-written.

provider_policy "*" "require_resolved_version" {
  # ENFORCEMENT LEVEL: must equal enforcement.pinning in providers.json (generate.py --check
  # compares them).
  enforcement_level = "mandatory_overridable"

  # Do not interpolate meta.version in the message: a null value in a string template is an
  # evaluation error in tfpolicy 0.5.0, and the policy then errors instead of failing cleanly.
  enforce {
    condition     = meta.version != null
    error_message = "Provider ${meta.source} has no resolved version. Pin an exact version in required_providers and commit .terraform.lock.hcl."
  }
}
