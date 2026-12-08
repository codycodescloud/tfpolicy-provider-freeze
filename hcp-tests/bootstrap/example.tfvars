# Example values. Copy to my-org.tfvars (ignored by git) and fill in your own.
# IDs only: no secrets. Use with: terraform plan -var-file=my-org.tfvars
organization               = "my-org"
github_app_installation_id = "ghain-XXXX" # or oauth_token_id = "ot-XXXX"; only used with policy_source = "vcs"
policy_source              = "ids"        # free plan; "vcs" or "slug" on paid plans and TFE
policy_ids = [
  "pol-XXXX", # 00_source_allowlist
  "pol-XXXX", # 10_require_resolved_version
  "pol-XXXX", # 20_provider_freeze
]
