# tfpolicy-provider-freeze

- [1. What this is](#1-what-this-is)
- [2. Why](#2-why)
- [3. What it enforces](#3-what-it-enforces)
- [4. Current caps](#4-current-caps)
- [5. Prerequisites](#5-prerequisites)
- [6. Try it locally](#6-try-it-locally)
- [7. Configure it in HCP Terraform / Terraform Enterprise](#7-configure-it-in-hcp-terraform--terraform-enterprise)
- [8. Rollout plan](#8-rollout-plan)
- [9. Exceptions](#9-exceptions)
- [10. Maintaining caps](#10-maintaining-caps)
- [11. Defense in depth](#11-defense-in-depth)
- [12. Limits](#12-limits)
- [13. Removing the freeze](#13-removing-the-freeze)
- [14. Troubleshooting](#14-troubleshooting)
- [15. Unverified items](#15-unverified-items)
- [Repository layout](#repository-layout)

## 1. What this is

A Terraform policy (`tfpolicy`) policy set that freezes HashiCorp-signed Terraform providers at the last versions published before 2026-12-05. It also works as a worked example of guardrails at the **source**, **provider** and **version** level.

**Exit condition:** the freeze stays until HashiCorp publishes a follow-up to HCSEC-2026-64 that confirms the signing credentials were rotated and the review found no compromised release. Then see [Removing the freeze](#13-removing-the-freeze).

## 2. Why

- **Reported (Aikido; The Register):** on 2026-12-05 two HashiCorp bot accounts pushed secret-stealing workflows to 12 repositories. Credentials allegedly left the CI/CD of at least six, including Vault, Packer and the AWS, Google and Azure providers. Production release keys, signing-service credentials and a Terraform Registry sync token were allegedly exposed. As of 2026-12-07 Aikido had found no malicious release.
- **Confirmed (HashiCorp, HCSEC-2026-64, 2026-12-07):** there was potentially malicious activity in HashiCorp CI systems on 2026-12-05. The investigation is under way, and there is no evidence yet that published releases were compromised. New releases are restricted while HashiCorp validates, and affected and potentially affected signing credentials will be rotated. The bulletin names no keys or products, gives no dates and lists no safe versions.
- **Risk this mitigates:** a future release signed with a stolen key would pass Terraform's signature check. The freeze removes your exposure to new releases until rotation is confirmed. It does **not** claim that any existing release is bad.

Sources: [Aikido](https://www.aikido.dev/blog/stolen-hashicorp-release-keys-users-at-risk) · [The Register](https://www.theregister.com/security/2026/12/07/hashicorps-keys-to-the-kingdom-allegedly-nicked-in-github-raid/5314969) · [HCSEC-2026-64](https://discuss.hashicorp.com/t/hcsec-2026-64-security-update-regarding-hashicorp-ci-systems/78844)

## 3. What it enforces

Four layers. Each is a separate policy (or block), and each has its own enforcement level in `providers.json`.

| Layer | Question it answers | File | Level of control |
|---|---|---|---|
| Source | Is this provider from a namespace we trust? | `policies/00_source_allowlist.policy.hcl` | publisher / registry namespace, for every provider |
| Pinning | Is a version actually resolved? | `policies/10_require_resolved_version.policy.hcl` | every provider |
| Freeze | Is this exact version one we allow? | `policies/20_provider_freeze.policy.hcl` (generated) | provider and version, per provider |
| Default deny | Is this a HashiCorp provider we have no cap for? | `policies/20_provider_freeze.policy.hcl` (catch-all) | namespace, for providers not listed |

According to the [overview docs](https://developer.hashicorp.com/terraform/policy), provider and module policies run at **setup time**, "during workspace initialization and before Terraform installs the providers or modules". So a frozen-out version is caught before it is downloaded.

One generated block, with its real cap:

```hcl
provider_policy "*" "freeze_hashicorp_azurerm" {
  enforcement_level = "mandatory_overridable"
  filter = meta.namespace == "hashicorp" && meta.type == "azurerm"

  locals {
    allowed = meta.version != null ? core::semverconstraint(meta.version, "<= 5.16.0") : false
    shown   = meta.version != null ? meta.version : "(no version)"
  }

  enforce {
    condition     = local.allowed
    error_message = "azurerm is frozen at <= 5.16.0 (released 2026-12-03) after HCSEC-2026-64. Resolved version: ${local.shown}. ..."
  }
}
```

Three design choices, each backed by a test:

- **`"*"` plus a filter on `meta.namespace` and `meta.type`, not `provider_policy "azurerm"`.** The docs do not say whether the first label matches the local name in `required_providers` (which anyone can choose) or the provider type. Filtering on type sidesteps the question. A lookalike such as `evil-corp/azurerm` is not treated as the real provider: the freeze ignores it, and the source layer rejects it.
- **Backports are blocked explicitly.** Any release published after the cutoff with a version *below* the cap gets a `!= x.y.z` term. A plain `<= cap` would let it through.
- **Prereleases are blocked.** `core::semverconstraint("6.0.1-beta.1", "<= 6.0.0")` is false, and so is `"5.0.1-beta.1"` against `"<= 6.0.0"`: a constraint without a prerelease part does not match prereleases (tested).

## 4. Current caps

The cap is the highest stable release published on GitHub before `2026-12-05T00:00:00Z`, confirmed to exist in the Terraform Registry. Generated from `providers.json` by `scripts/generate.py`.

<!-- BEGIN CAPS (generated by scripts/generate.py) -->
| Provider | Tier | Cap | Cap published (UTC) | Status | Blocked backports | Near cutoff (48h) | Evidence |
|---|---|---|---|---|---|---|---|
| `hashicorp/aws` | frozen | 6.75.0 | 2026-12-03 20:03:06 | verified | none | **6.75.0** | [GitHub release](https://github.com/hashicorp/terraform-provider-aws/releases/tag/v6.75.0) |
| `hashicorp/azuread` | frozen | 3.10.0 | 2026-09-24 14:34:26 | verified | none | none | [GitHub release](https://github.com/hashicorp/terraform-provider-azuread/releases/tag/v3.10.0) |
| `hashicorp/azurerm` | frozen | 5.16.0 | 2026-12-03 17:09:09 | verified | none | **5.16.0** | [GitHub release](https://github.com/hashicorp/terraform-provider-azurerm/releases/tag/v5.16.0) |
| `hashicorp/google` | frozen | 8.12.0 | 2026-11-17 19:43:15 | verified | none | none | [GitHub release](https://github.com/hashicorp/terraform-provider-google/releases/tag/v8.12.0) |
| `hashicorp/tfe` | frozen | 0.84.0 | 2026-11-12 20:00:02 | verified | none | none | [GitHub release](https://github.com/hashicorp/terraform-provider-tfe/releases/tag/v0.84.0) |
| `hashicorp/vault` | frozen | 5.14.0 | 2026-11-24 14:19:35 | verified | none | none | [GitHub release](https://github.com/hashicorp/terraform-provider-vault/releases/tag/v5.14.0) |
<!-- END CAPS -->

Verified on 2026-12-07 against GitHub releases, the Terraform Registry and (for `hashicorp/*`) `releases.hashicorp.com`. No stable release of any listed provider was published after the cutoff, so there are no backports to block yet. The generator and its tests handle them: a `blocked_backport_*` mock is generated for each entry, and that path was tested with a synthetic entry. **Bold** near-cutoff versions were published in the 48 hours before the cutoff and need a human decision (see [Unverified items](#15-unverified-items)).

`azure/azapi` was removed from the freeze on 2026-12-08 (not needed). The `azure` namespace was removed from the allowlist with it. The generator still supports **watch**-tier entries (a precautionary cap that is always `advisory`) for providers signed by another publisher.

## 5. Prerequisites

- **Terraform v1.16 or later** for the workspaces, per the [install page](https://developer.hashicorp.com/terraform/policy/install). The [VCS policy set page](https://developer.hashicorp.com/terraform/cloud-docs/policy-enforcement/manage-policy-sets/vcs/terraform-policy-vcs) says **v1.17 or later**. The docs disagree, so use 1.17+ to be safe.
- **`tfpolicy` CLI**. This repo was built and tested with **0.5.0**, published 2026-10-15, before the cutoff.
- **Python 3** (standard library only) for `scripts/`.
- **HCP Terraform or Terraform Enterprise** with Terraform policy support. **Terraform Enterprise needs v2.1.0 or later** for Terraform policy (per the `hashicorp/tfe` 0.84.0 docs for `tfe_policy_set`). Agent-mode workspaces need HCP Terraform agents **v1.28.10 or newer** to evaluate Terraform policy ([configure page](https://developer.hashicorp.com/terraform/cloud-docs/policy-enforcement/manage-policy-sets/configure)).
- **Network access for `tfpolicy` to the Terraform Registry.** `tfpolicy validate` and `tfpolicy test` need each provider's schema, and they **download and run the provider** to get it (`tfpolicy test --help`: "Providers declared in required_providers are acquired and executed locally"). That is why `policies/20_provider_freeze.policy.hcl` pins every provider in `required_providers` with `=` to its cap, so tfpolicy never fetches anything newer. It honours Terraform CLI settings, mirrors and `TF_PLUGIN_CACHE_DIR`.

## 6. Try it locally

Install `tfpolicy` 0.5.0 and check it against the pinned SHA-256 before running it. The download comes from `releases.hashicorp.com`, which is run by the party under investigation, so the hashes are pinned here and in `.github/workflows/policy.yml`. 0.5.0 predates the incident.

| Build | SHA-256 (from `tfpolicy_0.5.0_SHA256SUMS`) |
|---|---|
| `tfpolicy_0.5.0_linux_amd64.zip` | `bee5d7e83e196c853bbb7eb46b39a0646d6b044eb1b6dc1fdfaf3a9c9eb6f6df` |
| `tfpolicy_0.5.0_darwin_arm64.zip` | `055f5a83cb3ad82a966062f442acb74d4588143678b9fcc3aa2da24f17d989c8` |
| `tfpolicy_0.5.0_darwin_amd64.zip` | `07f520a7e9229d067f832f74ac63d4f439d4c1effe9dd8fe3deade18c3c434f9` |
| `tfpolicy_0.5.0_linux_arm64.zip` | `dff844259f41a9d72c55fbad1a55fe45569d405c71aaa694d6e428595a52a902` |

```sh
v=0.5.0; os_arch=darwin_arm64   # or linux_amd64, ...
curl -sSfLO https://releases.hashicorp.com/tfpolicy/$v/tfpolicy_${v}_${os_arch}.zip
shasum -a 256 tfpolicy_${v}_${os_arch}.zip       # must match the table above
unzip tfpolicy_${v}_${os_arch}.zip tfpolicy && ./tfpolicy version

python3 scripts/generate.py --check               # generated files match providers.json
./tfpolicy validate --policies=policies/          # downloads the pinned providers on first run
./tfpolicy test --policies=policies/ --tests=tests/
```

Expected output (run on 2026-12-07 with tfpolicy 0.5.0, Terraform 1.17.3 installed, darwin_arm64):

```
$ python3 scripts/generate.py --check
Generated files are up to date.
$ tfpolicy validate --policies=policies/
Acquiring schemas for 8 provider(s) declared in required_providers...
Success! Terraform policies validated successfully.
$ tfpolicy test --policies=policies/ --tests=tests/
 # tests/00_source_allowlist.policytest.hcl... pass
 # tests/10_require_resolved_version.policytest.hcl... pass
 # tests/20_provider_freeze.policytest.hcl... pass
```

(One `# provider.<name>... pass` line per mock is omitted. There are 81 mocks: 6 + 3 + 72.) The same tests also pass with `--evaluation-stage=setup`, the stage at which provider policies run in HCP Terraform.

In a `.policytest.hcl` file, a mock with `expect_failure = true` passes only if the policy fails it. Advisory failures count as failures in tests. To check that each expected failure fails **for the right reason**, every rule was broken in turn on a scratch copy, and the intended test turned red each time:

| Mutation | Tests that turned red |
|---|---|
| raise the vault cap to 99.0.0 | vault `above_cap_patch/minor/major`, `aliased_above_cap`, `renamed_above_cap` |
| drop the `!=` term for a (synthetic) backport | `blocked_backport_*` |
| freeze filter ignores the namespace | `lookalike_namespace` (now wrongly governed) |
| freeze filter uses `meta.name` instead of `meta.type` | `renamed_above_cap` |
| null version treated as allowed | `no_version` |
| catch-all disabled | `unlisted_hashicorp` |
| catch-all for every namespace | `unlisted_other_namespace` |
| allowlist opened up | `lookalike_namespace`, `terraform_providers_namespace`, `empty_namespace`, `unknown_provider_wrong_namespace` |
| pinning condition always true | both `no_version` cases |

What the tests settled about Terraform policy (tfpolicy 0.5.0):

- `filter` can read `local.*`, from both a block-level `locals` and a root-level `locals` block.
- `meta.version != null ? core::semverconstraint(...) : false` is safe for a null version, and so is `meta.version != null && core::semverconstraint(...)`.
- A null value interpolated into `error_message` is an evaluation **error**, not a failure.
- `core::semverconstraint` does not match prereleases against a constraint without one.
- `required_providers` declared in one policy file covers every policy file in the directory.
- A `policytest` target that matches no file is reported as an error.
- `meta.source` in a mock is passed through unchanged, so tests cannot show the real format.

## 7. Configure it in HCP Terraform / Terraform Enterprise

These are UI steps, from the [VCS policy set page](https://developer.hashicorp.com/terraform/cloud-docs/policy-enforcement/manage-policy-sets/vcs/terraform-policy-vcs) and the [configure page](https://developer.hashicorp.com/terraform/cloud-docs/policy-enforcement/manage-policy-sets/configure).

1. **Push this repo to your VCS provider** as a private repository, and protect `main` (see [Exceptions](#9-exceptions)).
2. In HCP Terraform or TFE, open your organization, then **Settings → Policy sets → Create a new policy set**.
3. Choose **Version control system (VCS) provider** as the source.
4. Select **Terraform policy** as the policy framework. Note that the generic configure page says VCS sets use Sentinel or OPA, while the Terraform-policy VCS page says to choose Terraform policy. Follow the latter.
5. Connect the repository.
6. Name it, for example `provider-freeze`, and add a description that links HCSEC-2026-64.
7. **Scope.** Policies can be enforced globally (with optional exclusions), on selected projects, workspaces and Stacks, or on workspaces matching **tags** (And/Or). Start with **one workspace**; see [Rollout plan](#8-rollout-plan).
8. **VCS branch:** `main`. **Policies path:** `policies/`.
9. Click **Create policy set**.
10. **Enforcement level** is not set in the UI for Terraform policy. Each policy carries its own `enforcement_level` in code (`advisory`, `mandatory_overridable`, `mandatory`), which here is driven by `providers.json`. Everything ships as **`mandatory_overridable`**: a failure stops the run until someone with override permission lets it continue (see [Exceptions](#9-exceptions)).
11. **Run a plan** in a workspace in scope. Provider policies run during initialization, before providers are installed, where the organization has setup-stage enforcement. Without it (the HCP Terraform free plan) they run at the plan stage instead: see [Limits](#12-limits).
12. **Read the result** in the run's policy evaluation section. A `mandatory_overridable` failure stops the run at the policy check, where an authorized user can override it; an `advisory` failure would only warn. A failure includes the `error_message`, for example `azurerm is frozen at <= 5.16.0 ... Resolved version: 5.17.0`.

**Managing the policy set as code (`tfe_policy_set`).** The `hashicorp/tfe` 0.84.0 docs (the frozen cap) document `kind = "tfpolicy"`. With that kind, `agent_enabled` and `overridable` must be omitted, and `policy_tool_version` defaults to `latest`. Pin it, or HCP will evaluate with whatever tfpolicy is newest during the freeze. `hcp-tests/bootstrap/main.tf` is a working example (policy set plus test workspaces), applied to a real org on 2026-12-08. Two limits: tfe 0.84.0's `tfe_policy` does not accept `kind = "tfpolicy"`, so single tfpolicy policies can't be Terraform resources; and the HCP Terraform free plan allows 0 *versioned* policy sets (VCS or uploaded), so on the free plan the policy files are uploaded with tfctl and the set points at them by id. [`hcp-tests/README.md`](hcp-tests/README.md#what-can-be-code-and-where) has the table for free, paid and Terraform Enterprise.

## 8. Rollout plan

Each layer is staged **independently** through `enforcement` in `providers.json`:

```json
"enforcement": { "freeze": "mandatory_overridable", "source": "mandatory_overridable", "pinning": "mandatory_overridable", "unlisted": "mandatory_overridable" }
```

`freeze` and `unlisted` are applied by the generator. `source` and `pinning` are set by hand in `00_` and `10_`, and `generate.py --check` fails if they don't match `providers.json`.

The default is **`mandatory_overridable`** for all four layers (changed from `advisory` on 2026-12-08): a violation stops the run, and an approver can override it. For a gentler start, set a layer to `advisory` in `providers.json`, re-run `scripts/generate.py`, and for `source`/`pinning` edit the line in `00_`/`10_`.

1. **One workspace.** Attach the policy set to a single workspace you own. Run a plan and read the results.
2. **One project**, then **organization-wide** (`global = true` on `tfe_policy_set`). Expect overrides at first: every run that trips a layer waits for an approver. If that is too disruptive, drop that layer to `advisory` while you clean up.
3. **Fix stragglers.** Unpinned providers (pinning layer), unknown namespaces (source layer), versions above a cap (freeze layer), HashiCorp providers not in `providers.json` (unlisted layer: add them, see [Maintaining caps](#10-maintaining-caps)).
4. **Promote one layer at a time** to `mandatory` once its overrides are rare and understood, with a reviewed pull request that changes `providers.json`, re-runs `scripts/generate.py` and, for `source`/`pinning`, edits the `enforcement_level` line in `00_`/`10_`. A sensible order: `freeze`, then `unlisted`, then `pinning`, then `source`. The HCP Terraform free plan allows 1 mandatory policy (`policy-mandatory-enforcement-limit`); it accepted all three policies as `mandatory_overridable` (2026-12-08).

## 9. Exceptions

- **Use `mandatory_overridable`** for time-boxed exceptions. A user with override permission can let a single run continue. Keep that permission in a small, named approver group, and record each override in your ticketing system with an expiry date.
- **Don't build a bypass on workspace tags.** `meta.tfe_workspace.tags` is available to policies, but workspace admins can edit tags, so a filter like "skip if tag `freeze-exempt`" is not a control.
- **Protect this repo.** Require reviewed pull requests on `main` (branch protection, CODEOWNERS for `policies/`, `providers.json` and `scripts/`). Restrict who can edit the policy set in HCP Terraform/TFE: anyone who can repoint it at another branch or path can turn the freeze off.

## 10. Maintaining caps

```sh
python3 scripts/verify_caps.py           # print a proposal, change nothing
python3 scripts/verify_caps.py --write   # update providers.json (sets status=verified only on full success)
python3 scripts/verify_caps.py --check   # exit 1 if providers.json disagrees with fresh data
python3 scripts/generate.py              # regenerate policy, tests and the caps table
```

Set `GITHUB_TOKEN` to avoid GitHub's 60-requests-per-hour anonymous limit (one full run needs about 30 requests). The script is read-only and uses only `urllib`. On any network, pagination or rate-limit error it names the failure and leaves `providers.json` untouched.

How a cap is chosen, per provider:

1. List every GitHub release (paginated), skipping drafts, prereleases and non-`MAJOR.MINOR.PATCH` tags.
2. **cap**: highest version (compared numerically) published before `cutoff`.
3. **`blocked_versions`**: releases published at or after the cutoff with a version *below* the cap (backports). The generator adds `!= x.y.z` for each.
4. **`near_cutoff`**: releases in the 48 hours before the cutoff. They are listed for a human to decide whether to lower the cap. The script never lowers it automatically.
5. **Second source:** the cap must exist in the Terraform Registry (`/v1/providers/<ns>/<type>/versions`). For `hashicorp/*` it must also appear in `releases.hashicorp.com/terraform-provider-<type>/index.json`, which carries no timestamps. Every URL used is stored in `evidence`.
6. **`registry_only`**: versions at or below the cap that the Registry serves but GitHub has no release for. Today these are old versions from before each project published GitHub releases. They are **not** blocked automatically, because that would add dozens of `!=` terms. But the reported exposure included a Registry sync token, so `--check` treats any **new** entry as drift and the weekly workflow goes red.

**Weekly drift check:** `.github/workflows/verify-caps.yml` runs `verify_caps.py --check` every Monday and on demand. A red run means the release data changed (a new backport, a new registry-only version, or a missing version). It never commits: a human reads the output, runs `--write` and `generate.py`, and opens a PR.

**Freezing one provider earlier:** give its entry its own `"cutoff"` (it may only be earlier than the global one) and run `verify_caps.py --provider <type> --write`. The test branches `test/aws-exclude-latest`, `test/azure-exclude-latest` and `test/gcp-exclude-latest` use this to exclude each cloud's current latest release in a real HCP run: see [`hcp-tests/README.md`](hcp-tests/README.md#test-branches).

**Adding a provider:** add an entry to `providers.json` (copy an existing one, set `status: "unverified"` and `cap: null`), run `verify_caps.py --write`, then `generate.py`, then `tfpolicy test`. The generator refuses unverified entries unless you pass `--allow-unverified`. With that flag it writes advisory placeholder blocks under a loud banner and exits 3. If you have lock files, the `provider "registry.terraform.io/<ns>/<type>"` blocks list exactly what is in use.

## 11. Defense in depth

The policy is one layer. Also:

- **Commit `.terraform.lock.hcl`** in every configuration.
- **Generate lock files with `terraform providers lock -platform=...`** for every platform you use (for example `linux_amd64`, `darwin_arm64`). Don't generate them from a warm plugin cache: a cache hit records only the local `h1:` hash, not the full set of `zh:` hashes.
- **Run CI with `terraform init -lockfile=readonly`** so a run cannot silently change the lock file.
- **Pause Renovate and Dependabot** for Terraform providers and the Terraform CLI until the exit condition is met.
- **If you run a provider mirror**, mirror only pre-2026-12-05 packages and stop syncing.

## 12. Limits

- The policy only sees runs that go through the HCP Terraform / TFE organization the policy set is attached to, and only workspaces in scope. Local `terraform` runs, other CI systems and other organizations are not covered.
- It sees the resolved provider **version**, not the package hash. It does not detect a lock-file hash mismatch, or a re-published package under an existing version number.
- It does not cover the Terraform CLI itself, Vault, Packer or Consul binaries, or HCP Terraform agents.
- Module sources and versions are out of scope (`module_policy` could add them).
- **Setup stage vs plan stage (measured on HCP Terraform, 2026-12-08).** The docs say provider policies run at *setup*, during workspace initialization, so a blocked version is never downloaded. That needs the organization entitlement `tf-policy-init-enforcement`, which the HCP Terraform free plan does not have (`false` on `codycodes-tfpolicy`). There, every run recorded only a **Plan**-stage evaluation, and two things follow:
  - **A provider policy only sees providers the plan actually uses.** A configuration with only `required_providers`, or with only a `provider` block, or that only calls a provider function, evaluated **0 policies**. The same configuration plus one resource of that provider (even `count = 0`) evaluated all of them. *Why:* at the plan stage the policy reads the plan, and a provider that no resource uses is not part of the plan. This is why every `hcp-tests/` case has a `count = 0` resource per provider.
  - **The freeze stops the run, but only after the download.** The blocked version has already been installed by `terraform init` when the plan-stage policy fails it. The run still cannot apply, but the package was fetched. *Why it matters:* the point of the setup stage is that a possibly tampered package never reaches the runner. With plan-stage only, pair the freeze with a [provider mirror or lock-file review](#11-defense-in-depth).
  - Check an organization with `tfctl api /organizations/<org>/entitlement-set --jq '.data.attributes["tf-policy-init-enforcement"]'`. Which paid editions include it was not checked.
- `tfpolicy test` proves policy logic against mocks. A mock's `meta` is passed through as written, so tests cannot prove how a real run fills `meta.source` (see [Troubleshooting](#14-troubleshooting)).

## 13. Removing the freeze

When HashiCorp publishes the follow-up bulletin confirming rotation and a clean review:

1. Read it for any named versions or a new cutoff.
2. Either **move the cutoff**: set `cutoff` in `providers.json` to the new date, run `verify_caps.py --write` and `generate.py`, review and merge. Or **delete the freeze layer**: remove the `20_` policy and test files (and `generate.py --check` from CI). Keep the source and pinning layers; they are useful on their own.
3. Re-enable Renovate/Dependabot.
4. While keys rotate, expect `terraform init` to show `openpgp` signature verification errors for releases signed with the new key, or for cached metadata that still refers to the old one. Check the error against HashiCorp's official key announcement before trusting or overriding anything.

## 14. Troubleshooting

- **`meta.source` format.** The docs show the full `registry.terraform.io/hashicorp/aws` (provider-policy reference), but one test example uses `hashicorp/aws`. In tfpolicy 0.5.0 a mock's `meta.source` is passed through exactly as written, so tests can't settle it. These policies never compare `meta.source`. They use `meta.namespace` and `meta.type`, and use `meta.source` only in messages.
- **Null `meta.version`.** Guarding with `meta.version != null ? core::semverconstraint(...) : false` works (tested). But interpolating a null `${meta.version}` into `error_message` is an **evaluation error** in tfpolicy 0.5.0 ("Cannot include a null value in a string template"). The policy then errors instead of failing cleanly, and a test with `expect_failure = true` still fails. The generated blocks print `local.shown` instead.
- **A mock that leaves out a `meta` attribute** doesn't get null. It gets "This object does not have an attribute named ...". Set every attribute the policies read, using `version = null` for unpinned.
- **`No provider schema is available for provider "x"` / `Wildcard provider policy matches no providers`.** The provider isn't in `required_providers` in the `policy {}` block of `20_provider_freeze.policy.hcl`. Add it to `providers.json` and regenerate. Mock labels in tests must be one of those local names.
- **A run says the policy set passed, but 0 policies were evaluated.** The workspace has no resource that uses the provider, and the organization has no setup-stage enforcement, so there was nothing to evaluate (see [Limits](#12-limits)). Add a resource of that provider; `count = 0` is enough.
- **A policy that doesn't run.** Check that the workspace is in the policy set's scope, that it uses Terraform 1.17+ (see Prerequisites), that agent-mode workspaces use agents v1.28.10+, and that your TFE version supports Terraform policy.
- **`tfpolicy test` says a target "does not match any policy file".** The `targets` paths in `policytest` are relative to the test file (`../policies/...`). Run from the repo root with `--policies=policies/ --tests=tests/`.

## 15. Unverified items

Each item below could not be confirmed from the docs or a test during this build:

1. ~~What `meta.version` holds in a real run~~ **Resolved for the plan stage (HCP Terraform, 2026-12-08): the resolved version.** Three runs against the same policy set, azurerm cap 5.15.0:
   - `= 5.16.0`: the freeze failed with "Resolved version: 5.16.0" (not `"= 5.16.0"`).
   - `~> 5.15.0` (installed 5.15.0): every policy passed, with no evaluation error. If `meta.version` were the constraint string, `core::semverconstraint` would have errored.
   - no version (installed 5.16.0): the freeze failed with "Resolved version: 5.16.0", and `require_resolved_version` **passed**.

   *Why it matters:* configurations that use `~>` or no constraint are judged by what Terraform actually installs, so the freeze works without forcing exact pins. The flip side: at the plan stage `meta.version` is never null, so the pinning layer (`10_require_resolved_version`) cannot fire there. The docs' "null when no version is specified" presumably describes the setup stage, before anything is resolved. Not tested: the free plan has no setup stage.
2. **The real format of `meta.source`.** The docs say the full `registry.terraform.io/<ns>/<type>`. Tests can't confirm it, so no policy depends on it, and no registry-host check was added.
3. **Whether `provider_policy "<name>"` matches the local name or the type.** This repo avoids the question by using `"*"` plus a type filter.
4. ~~Minimum Terraform Enterprise version~~ **Resolved:** v2.1.0 or later (`hashicorp/tfe` 0.84.0 docs).
5. **Terraform CLI requirement:** 1.16 (install page) vs 1.17 (VCS policy set page).
6. **Whether HCP Terraform/TFE uses the `required_providers` block in a policy file**, and whether it downloads those providers. This repo needs the block for `tfpolicy` validation and testing. HCP Terraform accepted policy files with the block and evaluated them (2026-12-08); whether it downloads those providers is still unknown.
7. ~~`tfe_policy_set` support~~ **Resolved:** `kind = "tfpolicy"` is documented in tfe 0.84.0. See `hcp-tests/bootstrap/`. HCP accepted the exact `policy_tool_version` `"0.5.0"` for a tfpolicy set (non-versioned, 2026-12-08). Not tried: a versioned set, or Terraform Enterprise.
8. **How an *evaluation error* (as opposed to a failed condition) is enforced** in a real run at each enforcement level. tfpolicy reports both as failures in tests.
9. **`SHA256SUMS.sig` for tfpolicy 0.5.0 was downloaded but not verified with GPG.** HashiCorp's signing key is the one reportedly at risk, and fetching the key was out of scope. The SHA-256 values above match `SHA256SUMS` as served on 2026-12-07. The binary predates the incident.
10. **`near_cutoff` caps (human decision pending):** the `aws` (6.75.0) and `azurerm` (5.16.0) caps were published on 2026-12-03, inside the 48-hour window before the cutoff. Nothing suggests either is bad, and HashiCorp says it has no evidence of compromised releases. Lowering them is a judgement call, and the script will not do it.
11. **The `registry_only` versions** (old releases with no GitHub release) were not individually reviewed. See [Maintaining caps](#10-maintaining-caps).

## Repository layout

```
providers.json                       single source of truth: caps, evidence, blocked versions, enforcement
scripts/verify_caps.py               fetch release data; propose / --write / --check (read-only network)
scripts/generate.py                  providers.json -> 20_ policy + tests + README caps table; --check
policies/00_source_allowlist.policy.hcl           hand-written: namespace allowlist, every provider
policies/10_require_resolved_version.policy.hcl   hand-written: no unresolved versions
policies/20_provider_freeze.policy.hcl            GENERATED: one block per provider + unlisted catch-all
tests/*.policytest.hcl               one file per policy; 20_ is GENERATED
examples/pass, examples/fail         documentation only: never run terraform init on them
.github/workflows/policy.yml         PR checks: generate --check, tfpolicy validate, tfpolicy test
.github/workflows/verify-caps.yml    weekly drift check
```
