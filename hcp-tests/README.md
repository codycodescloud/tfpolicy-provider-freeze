# HCP Terraform tests

Local `tfpolicy test` proves the policy logic against mocks. These cases prove it in a **real HCP Terraform run**, and answer the questions mocks cannot (README section 15).

The test cases are the same on every branch. What changes between branches is the **policy**: each test branch gives one cloud's providers their own earlier cutoff in `providers.json`, just before their current latest release, so the latest version is excluded and the freeze rule for that cloud should fire.

## Test branches

| Branch | Providers with their own cutoff | Caps on that branch | Excluded latest (published, UTC) |
|---|---|---|---|
| `main` | none (global cutoff `2026-12-05T00:00:00Z`) | aws 6.75.0, google 8.12.0, azurerm 5.16.0, azuread 3.10.0, vault 5.14.0, tfe 0.84.0 | none |
| `test/aws-exclude-latest` | aws `2026-12-03T00:00:00Z` | aws **6.74.0**; rest as main | aws 6.75.0 (2026-12-03 20:03) |
| `test/azure-exclude-latest` | azurerm `2026-12-03T00:00:00Z`, azuread `2026-09-24T00:00:00Z` | azurerm **5.15.0**, azuread **3.9.0**; rest as main | azurerm 5.16.0 (2026-12-03 17:09), azuread 3.10.0 (2026-09-24 14:34) |
| `test/gcp-exclude-latest` | google `2026-11-17T00:00:00Z` | google **8.11.0**; rest as main | google 8.12.0 (2026-11-17 19:43) |

Each test branch is one commit on top of `main`. Its own cutoff is midnight UTC on the day the latest release came out; the release before it was published on an earlier day, so it becomes the cap. Release dates are from GitHub releases, checked 2026-12-08. Test branches are for HCP runs only: never merge one into `main`.

### Make your own test branch

```sh
git switch -c test/<name>-exclude-latest main
# in providers.json, add "cutoff": "<YYYY-MM-DDT00:00:00Z>" to each provider entry you want to lower
# (it must be earlier than the global cutoff; verify_caps.py refuses a later one)
python3 scripts/verify_caps.py --write     # recomputes cap, cap_released_at, near_cutoff from live data
python3 scripts/generate.py                # regenerates policies/20_*, tests/20_*, the README caps table
python3 scripts/generate.py --check
tfpolicy test --policies=policies/ --tests=tests/
git commit -am "test: exclude the latest <name>"
```

`verify_caps.py --provider <type>` limits the fetch to one provider when you only want to look.

## Cases

Each case declares its providers in `required_providers`, and gives each one a `provider` block and one resource with `count = 0` (see [Why the cases look like this](#why-the-cases-look-like-this)). No instance is ever planned, so nothing can be created, and no credentials are used.

**Expect most runs to end as "Errored"** with a provider authentication error (for example azurerm's "unable to build authorizer", or aws's "no valid credential sources"). That comes *after* the policy evaluation, which is what these tests read; it is not a failed test. `05-unlisted-random` finishes cleanly because random needs no configuration. All policies are `mandatory_overridable` (the default in `providers.json`). In a plan-only run a failure is reported in the policy evaluation; in a normal run it would stop the run until someone overrides it.

| Case | `required_providers` | `main` | `test/aws-exclude-latest` | `test/azure-exclude-latest` | `test/gcp-exclude-latest` |
|---|---|---|---|---|---|
| `01-all-previous` | aws `= 6.74.0`, google `= 8.11.0`, azurerm `= 5.15.0`, azuread `= 3.9.0`, vault `= 5.13.0`, tfe `= 0.83.0` | all pass | all pass | all pass | all pass |
| `02-all-latest` | aws `= 6.75.0`, google `= 8.12.0`, azurerm `= 5.16.0`, azuread `= 3.10.0`, vault `= 5.14.0`, tfe `= 0.84.0` | all pass | **`freeze_hashicorp_aws` fails** | **`freeze_hashicorp_azurerm` and `freeze_hashicorp_azuread` fail** | **`freeze_hashicorp_google` fails** |
| `03-azurerm-tilde` | azurerm `~> 5.15.0` | diagnostic | diagnostic | diagnostic | diagnostic |
| `04-azurerm-unpinned` | azurerm, no version | diagnostic | diagnostic | diagnostic | diagnostic |
| `05-unlisted-random` | random `= 3.9.1` | `hashicorp_unlisted` fails | same | same | same |

`02-all-latest` is the main test. A failure reads, for example, "aws is frozen at <= 6.74.0 ... Resolved version: 6.75.0".

Cases 03 and 04 answered what `meta.version` holds in a real run (README section 15, item 1): **the resolved version**. `~> 5.15.0` is judged as 5.15.0 and passes everywhere; no version is judged as 5.16.0, so it passes on `main`, aws and gcp, and only `freeze_hashicorp_azurerm` fails on the azure branch.

### Results: 2026-12-08 (`codycodes-tfpolicy`, free plan, tfpolicy 0.5.0, Terraform 1.17.3)

Fifteen plan-only runs, five per test branch, then a control run of five on `main`. **Every result matched the table above.**

| Case | `test/azure-exclude-latest` | `test/aws-exclude-latest` | `test/gcp-exclude-latest` | `main` (control) |
|---|---|---|---|---|
| `01-all-previous` | 9 passed | 9 passed | 9 passed | 9 passed |
| `02-all-latest` | **2 failed**: `freeze_hashicorp_azurerm` ("Resolved version: 5.16.0"), `freeze_hashicorp_azuread` ("Resolved version: 3.10.0"); 7 passed | **1 failed**: `freeze_hashicorp_aws` ("Resolved version: 6.75.0"); 8 passed | **1 failed**: `freeze_hashicorp_google` ("Resolved version: 8.12.0"); 8 passed | 9 passed |
| `03-azurerm-tilde` | 9 passed | 9 passed | 9 passed | 9 passed |
| `04-azurerm-unpinned` | **1 failed**: `freeze_hashicorp_azurerm` ("Resolved version: 5.16.0") | 9 passed | 9 passed | 9 passed |
| `05-unlisted-random` | **1 failed**: `hashicorp_unlisted` | same | same | same |

Every run's status was **Errored**, for two different reasons:

- **01 to 04: provider authentication, after the policies ran.** For example azurerm "unable to build authorizer", google "neither `credentials` nor `access_token` was set". HCP marks those policy evaluations "canceled", but the results above were already recorded. Expected: these workspaces have no cloud credentials on purpose.
- **05: the policy itself.** Its plan succeeded ("Plan: 0 to add, 0 to change, 0 to destroy"), then `hashicorp_unlisted` failed at `mandatory_overridable`. A plan-only run cannot be overridden (`is-overridable: false`), so the run errored. This is the freeze stopping a run, as intended.

To get clean statuses for 01 to 04, give the workspaces read-only cloud access through HCP Terraform **dynamic provider credentials** (OIDC: short-lived, nothing stored). Not set up here.

### Why the cases look like this

Measured on `codycodes-tfpolicy` (free plan) on 2026-12-08, with a throwaway probe workspace and an always-failing plan-stage `resource_policy`:

| Probe configuration | Policies evaluated |
|---|---|
| `required_providers` only (the first version of these cases) | 0: every run "passed" with nothing checked |
| plus `provider "random" {}`, no resources | 0 |
| azurerm provider function in an output | 0 |
| azurerm resource with `count = 0`, no `provider` block | none: the run stopped at validation (`features` is required) |
| **`provider` block + `count = 0` resource** | **all 9**, and the freeze failed azurerm 5.16.0 |

Why: provider policies are meant to run at the **setup** stage (initialization), which needs the organization entitlement `tf-policy-init-enforcement`. The free plan does not have it, so the policies only run at the **plan** stage, and there they only see providers that the plan uses. A resource makes the provider part of the plan; `count = 0` does that without planning anything. The `provider` block is there because some providers fail validation without one; the placeholder values let validation pass and then fail authentication harmlessly. HCP records the policy results before that error.

What this means for the freeze on the free plan: a blocked version is still **downloaded** by `terraform init` before the plan-stage policy fails the run. See README section 12, Limits.

The same expectations are proven locally with mocks on each branch: `tfpolicy test --policies=policies/ --tests=tests/` generates an `above_cap_*` mock one version above every cap.

## Set it up

Everything here is managed as code in [`bootstrap/`](bootstrap/main.tf) with the `hashicorp/tfe` provider (`= 0.84.0`: the newest release, and the frozen cap). The one exception is on the free plan, where the three policy *files* have to be uploaded with tfctl (see the table below).

You need a token that can manage policies and workspaces in the org (an owner, or a team with "Manage policies" and "Manage workspaces"). The org also needs a GitHub connection that can see `codycodescloud/tfpolicy-provider-freeze`. Install the HCP Terraform GitHub App on the `codycodescloud` org, or use an OAuth VCS connection.

### What can be code, and where

The policy set is always `tfe_policy_set` with `kind = "tfpolicy"`. The variable `policy_source` picks where its policy files come from:

| `policy_source` | Where the policies come from | Versioned set? | HCP Terraform free plan | HCP Terraform paid plans | Terraform Enterprise v2.1.0+ |
|---|---|---|---|---|---|
| `vcs` | HCP pulls `policies/` from the repo branch on every push | yes | **refused** (limit 0) | expected to work (unverified: which tiers) | expected to work (unverified) |
| `slug` | `terraform apply` tars `../../policies` (`tfe_slug`) and uploads it | yes | **refused** (limit 0) | expected to work (unverified) | expected to work (unverified) |
| `ids` | existing policies, by `pol-` id; their code is uploaded with tfctl | no | **works**: this org uses it | works | works |

Separately from where the files come from: the free plan has no **setup-stage** enforcement (`tf-policy-init-enforcement: false`), so provider policies run at the plan stage only. See [Why the cases look like this](#why-the-cases-look-like-this).

Why:

- **Versioned policy sets.** A set fed by VCS or an upload is "versioned". The free plan's `versioned-policy-set-limit` entitlement is 0, and the API answers "The organization has reached the limit of 0 versioned policy sets" (seen 2026-12-08). The free plan does allow 1 policy set and 5 policies, and Terraform policy (`tf-policy-enforcement`) is enabled. Check an org with `tfctl api /organizations/<org>/entitlement-set --jq .data.attributes`.
- **No `tfe_policy` for tfpolicy.** tfe 0.84.0 supports tfpolicy on `tfe_policy_set` but not on `tfe_policy`: `kind = "tfpolicy"` fails validation with `expected kind to be one of ["opa" "sentinel"]` (tested 2026-12-08; none of the last 40 commits on the provider's main branch change that). So for `ids`, the policies themselves can't be Terraform resources.
- **Terraform Enterprise.** The tfe provider documents `kind = "tfpolicy"` as needing TFE v2.1.0 or later. TFE features come from the license, not from HCP's plan entitlements, so `vcs` is the setup to aim for there. Not tested: this repo has no TFE instance. On TFE, an admin also controls which tfpolicy versions exist, with `tfe_tfpolicy_version` (admin token; "Only for Terraform Enterprise" in the provider docs), so `policy_tool_version = "0.5.0"` only works once that version is available on the instance.
- **Tool version.** `policy_tool_version` defaults to `0.5.0` here, and HCP accepted that exact version for this set. The provider docs also allow `managed` for versioned sets (`vcs`, `slug`), meaning the version comes from the policy set's own configuration. Not tried.

### Free plan (`ids`): how `codycodes-tfpolicy` is set up

1. Upload the policies with [tfctl](https://developer.hashicorp.com/terraform/tfctl-cli) (`tfctl auth login` first). Run from the repo root:

   ```sh
   ORG=codycodes-tfpolicy
   for f in 00_source_allowlist 10_require_resolved_version 20_provider_freeze; do
     id=$(tfctl api /organizations/$ORG/policies -X POST --jq .data.id -i \
       "{\"data\":{\"type\":\"policies\",\"attributes\":{\"name\":\"$f\",\"kind\":\"tfpolicy\",\"enforcement-level\":\"mandatory_overridable\"}}}")
     tfctl api /policies/$id/upload -X PUT -H 'Content-Type: application/octet-stream' -i - < policies/$f.policy.hcl
     echo "$f $id"
   done
   ```

   Keep the API's `enforcement-level` the same as the `enforcement_level` in the file. Which one HCP uses for an individually managed tfpolicy policy is not documented in what this repo checked. Change it with `tfctl api /policies/<pol-id> -X PATCH -i '{"data":{"type":"policies","attributes":{"enforcement-level":"mandatory_overridable"}}}'`.

2. Put the three `pol-` ids in a tfvars file: `cp example.tfvars my-org.tfvars` in `bootstrap/` and fill it in ([`example.tfvars`](bootstrap/example.tfvars); ids only, no secrets). `*.tfvars` other than the example is ignored by git.

3. Apply the bootstrap. It creates the five workspaces and the policy set, attached to them:

   ```sh
   cd hcp-tests/bootstrap
   terraform login                          # or export TFE_TOKEN
   terraform init
   terraform plan  -var-file=my-org.tfvars -var branch=test/aws-exclude-latest
   terraform apply -var-file=my-org.tfvars -var branch=test/aws-exclude-latest
   ```

   For this org the policy set was first made with tfctl, then brought under Terraform with `terraform import -var-file=my-org.tfvars tfe_policy_set.freeze_test polset-Yt8YiLN6kRGzCBnW`. After that, `terraform plan` shows no changes.

4. When a file in `policies/` changes, upload it again: `tfctl api /policies/<pol-id>/upload -X PUT -H 'Content-Type: application/octet-stream' -i - < policies/<file>`. Nothing syncs these copies. Check one with `tfctl api /policies/<pol-id>/download | diff - policies/<file>`.

### Paid plan or Terraform Enterprise (`vcs`): all in code

No tfctl step. The policies follow the branch on every push:

```hcl
# my-org.tfvars
organization               = "my-org"
github_app_installation_id = "ghain-XXXX" # or oauth_token_id = "ot-XXXX"
policy_source              = "vcs"
branch                     = "main"
```

```sh
cd hcp-tests/bootstrap
terraform init && terraform apply -var-file=my-org.tfvars
```

That makes the same resource as below, with `vcs_repo` filled in and `policies_path = "policies"`:

```hcl
resource "tfe_policy_set" "freeze_test" {
  name                = "provider-freeze-test"
  organization        = var.organization
  kind                = "tfpolicy"
  policy_tool_version = "0.5.0"
  policies_path       = "policies"
  workspace_ids       = [for ws in tfe_workspace.case : ws.id]

  vcs_repo {
    identifier                 = "codycodescloud/tfpolicy-provider-freeze"
    branch                     = "main"
    github_app_installation_id = var.github_app_installation_id
  }
}
```

Use `policy_source = "slug"` instead to upload the local `policies/` directory on each apply, with no VCS connection. To move an existing org from `ids` to `vcs` or `slug`, the set is replaced (the provider marks `policies_path` "Forces a new resource"), and on the free plan the new set is refused.

### Option B: UI

1. **Settings → Policy sets → Create a new policy set → Version control system → Terraform policy.** Pick the repo, set **VCS branch** to the branch under test (for example `test/aws-exclude-latest`) and **Policies path** to `policies/`, and scope it to the workspaces below (or to tag `purpose:tfpolicy-test`).
2. For each case, create a **Version control workflow** workspace on the same repo and branch. Set **Working directory** to `hcp-tests/cases/<case>` and **Terraform version** to exactly `1.17.3`.

## Run it

### 1. Point HCP at the branch under test

The workspaces follow `var.branch` (default `main`). The policies come from the branch too, but how depends on `policy_source`.

**Free plan (`ids`), as in `codycodes-tfpolicy`.** Only `20_provider_freeze.policy.hcl` differs between branches; `00` and `10` are the same. From the repo root:

```sh
B=test/aws-exclude-latest            # or test/azure-exclude-latest, test/gcp-exclude-latest, main
git fetch origin
git show origin/$B:policies/20_provider_freeze.policy.hcl \
  | tfctl api /policies/pol-9zJppEgm4eZqsDyv/upload -X PUT -H 'Content-Type: application/octet-stream' -i -
git show origin/$B:policies/20_provider_freeze.policy.hcl \
  | diff - <(tfctl api /policies/pol-9zJppEgm4eZqsDyv/download) && echo "HCP has $B's freeze policy"
(cd hcp-tests/bootstrap && terraform apply -var-file=my-org.tfvars -var branch=$B)
```

The policy set has one freeze policy at a time, so test one branch at a time.

**Paid plan or Terraform Enterprise (`vcs`).** One command moves both the workspaces and the policy set:

```sh
cd hcp-tests/bootstrap && terraform apply -var-file=my-org.tfvars -var branch=test/aws-exclude-latest
```

To test all three clouds at once instead, apply the bootstrap three times into separate Terraform workspaces (`terraform workspace new aws`, and so on), with a different `-var branch=...` each, and change the `name` of the policy set and workspaces so they don't collide. That needs three policy sets, so it is not possible on the free plan (limit 1).

### 2. Queue plan-only runs

Plan-only runs can never apply. With [tfctl](https://developer.hashicorp.com/terraform/tfctl-cli):

```sh
for c in 01-all-previous 02-all-latest 03-azurerm-tilde 04-azurerm-unpinned 05-unlisted-random; do
  tfctl run start tfpolicy-test-$c --organization codycodes-tfpolicy --plan-only --message "$B: $c"
done
```

Or in the UI: workspace → **Actions → Start new run → Plan only**. Provider policies run at setup time, before providers are installed.

### 3. Read the results

Open each run's **policy evaluation** section (or `tfctl run status <run-id>`): each failure shows its `error_message`. Compare with the [Cases](#cases) table for that branch. Then point HCP at the next branch and repeat. Finish with `main`, where `02-all-latest` should pass.

Record the results of cases 03 and 04 in README section 15, item 1. They decide whether the freeze works as written for configurations that use `~>` constraints.

## Clean up

```sh
cd hcp-tests/bootstrap && terraform destroy -var-file=my-org.tfvars
```

This deletes the workspaces and the policy set. With `ids`, the three policies were made outside Terraform, so delete them afterwards: `tfctl api /policies/<pol-id> -X DELETE` for each.
