# Values for the codycodes-tfpolicy org (HCP Terraform free plan), set up 2026-12-08.
# IDs only: no secrets. Use with: terraform plan -var-file=codycodes-tfpolicy.tfvars
organization               = "codycodes-tfpolicy"
github_app_installation_id = "ghain-vAhb59pbFt5x3du7" # codycodescloud
policy_source              = "ids"
policy_ids = [
  "pol-BbQZN6M5g6mWLG25", # 00_source_allowlist
  "pol-pG731KGnyXh6J476", # 10_require_resolved_version
  "pol-9zJppEgm4eZqsDyv", # 20_provider_freeze
]
