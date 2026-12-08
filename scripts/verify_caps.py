#!/usr/bin/env python3
"""Fetch provider release data and propose or verify the version caps in providers.json.

Read-only: this script only makes GET requests. Python standard library only.

Usage:
  python3 scripts/verify_caps.py            # print a proposal, change nothing
  python3 scripts/verify_caps.py --write    # update providers.json
  python3 scripts/verify_caps.py --check    # exit 1 if providers.json disagrees with fresh data

Set GITHUB_TOKEN to raise the GitHub API rate limit. The token is only sent to api.github.com.

For each provider:
  cap              highest stable release published on GitHub before the cutoff
  blocked_versions stable releases published at or after the cutoff with a version below the cap
                   (backports that a plain "<= cap" constraint would allow)
  near_cutoff      stable releases published in the 48 hours before the cutoff (for human review)

A provider entry may carry its own "cutoff" to freeze it earlier than the global cutoff, for
example to exclude a release published just before the global cutoff. It can only be earlier.
  registry_only    versions at or below the cap that the Terraform Registry serves but GitHub has
                   no release for. Mostly old versions from before the project used GitHub
                   releases. Not blocked automatically; --check reports any new entry as drift,
                   because the registry sync token was reportedly exposed.
"""

import argparse
import json
import os
import re
import sys
import urllib.error
import urllib.request
from datetime import datetime, timedelta, timezone

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MANIFEST = os.path.join(ROOT, "providers.json")
STABLE = re.compile(r"^v?(\d+)\.(\d+)\.(\d+)$")
NEAR_CUTOFF_WINDOW = timedelta(hours=48)
USER_AGENT = "tfpolicy-provider-freeze-verify"


class FetchError(Exception):
    pass


def parse_version(text):
    """Return (major, minor, patch) for a stable version such as 'v5.16.0', else None."""
    m = STABLE.match(text.strip())
    return tuple(int(x) for x in m.groups()) if m else None


def fmt(v):
    return "%d.%d.%d" % v


def parse_time(text):
    return datetime.strptime(text, "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=timezone.utc)


def get(url):
    """GET a URL and return (parsed JSON, Link header). Raises FetchError on any failure."""
    headers = {"User-Agent": USER_AGENT, "Accept": "*/*"}  # releases.hashicorp.com answers 406 to application/json for some products
    token = os.environ.get("GITHUB_TOKEN")
    if token and url.startswith("https://api.github.com/"):
        headers["Authorization"] = "Bearer " + token
    req = urllib.request.Request(url, headers=headers)
    try:
        with urllib.request.urlopen(req, timeout=60) as resp:
            return json.load(resp), resp.headers.get("Link", "")
    except urllib.error.HTTPError as e:
        hint = ""
        if e.code in (403, 429) and "github" in url:
            hint = " (GitHub rate limit? set GITHUB_TOKEN)"
        raise FetchError("%s: HTTP %d%s" % (url, e.code, hint))
    except (urllib.error.URLError, TimeoutError, ValueError) as e:
        raise FetchError("%s: %s" % (url, e))


def next_link(link_header):
    for part in link_header.split(","):
        if 'rel="next"' in part:
            return part[part.index("<") + 1 : part.index(">")]
    return None


def github_releases(repo):
    """All non-draft, non-prerelease releases with a stable version tag: list of (version, published_at, url)."""
    url = "https://api.github.com/repos/%s/releases?per_page=100" % repo
    out, pages = [], 0
    while url:
        data, link = get(url)
        if not isinstance(data, list):
            raise FetchError("%s: unexpected response shape" % url)
        for r in data:
            if r.get("draft") or r.get("prerelease") or not r.get("published_at"):
                continue
            v = parse_version(r.get("tag_name", ""))
            if v:
                out.append((v, parse_time(r["published_at"]), r.get("html_url", "")))
        url = next_link(link)
        pages += 1
        if pages > 50:
            raise FetchError("%s: more than 50 pages of releases; refusing to continue" % repo)
    return out


def registry_versions(namespace, ptype):
    url = "https://registry.terraform.io/v1/providers/%s/%s/versions" % (namespace, ptype)
    data, _ = get(url)
    versions = set()
    for item in data.get("versions", []):
        v = parse_version(item.get("version", ""))
        if v:
            versions.add(v)
    return url, versions


def releases_site_has(ptype, cap):
    """Check releases.hashicorp.com lists the cap. Returns (url, found, timestamp-or-None)."""
    url = "https://releases.hashicorp.com/terraform-provider-%s/index.json" % ptype
    data, _ = get(url)
    entry = data.get("versions", {}).get(fmt(cap))
    if not entry:
        return url, False, None
    stamp = entry.get("timestamp_created") or entry.get("timestamp")  # index.json usually has neither
    return url, True, stamp


def analyse(provider, cutoff):
    """Fetch fresh data for one provider. Returns a dict of proposed fields. Raises FetchError."""
    repo = provider["github"]
    releases = github_releases(repo)
    gh_url = "https://api.github.com/repos/%s/releases" % repo
    before = [r for r in releases if r[1] < cutoff]
    after = [r for r in releases if r[1] >= cutoff]
    if not before:
        raise FetchError("%s: no stable release before the cutoff" % repo)

    cap, cap_time, cap_url = max(before, key=lambda r: r[0])
    blocked = sorted({r[0] for r in after if r[0] < cap})
    near = sorted(
        [{"version": fmt(r[0]), "published_at": r[1].strftime("%Y-%m-%dT%H:%M:%SZ")}
         for r in before if cutoff - r[1] <= NEAR_CUTOFF_WINDOW],
        key=lambda d: parse_version(d["version"]),
    )

    reg_url, reg = registry_versions(provider["namespace"], provider["type"])
    if cap not in reg:
        raise FetchError("%s: cap %s not found in the Terraform Registry" % (repo, fmt(cap)))
    on_github = {r[0] for r in releases}
    registry_only = sorted(v for v in reg if v <= cap and v not in on_github)

    evidence = [cap_url, gh_url, reg_url]
    releases_note = None
    if provider["namespace"] == "hashicorp":
        try:
            rel_url, found, stamp = releases_site_has(provider["type"], cap)
            evidence.append(rel_url)
            if not found:
                raise FetchError("%s: cap %s missing from releases.hashicorp.com" % (repo, fmt(cap)))
            releases_note = stamp
        except FetchError as e:
            if "missing from" in str(e):
                raise
            print("  note: releases.hashicorp.com not reachable for %s: %s" % (provider["type"], e), file=sys.stderr)

    return {
        "cap": fmt(cap),
        "cap_released_at": cap_time.strftime("%Y-%m-%dT%H:%M:%SZ"),
        "blocked_versions": [fmt(v) for v in blocked],
        "registry_only": [fmt(v) for v in registry_only],
        "near_cutoff": near,
        "evidence": evidence,
        "releases_site_timestamp": releases_note,
        "released_after_cutoff": sorted(fmt(r[0]) for r in after),
    }


COMPARED = ("cap", "cap_released_at", "blocked_versions", "registry_only", "near_cutoff")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    mode = ap.add_mutually_exclusive_group()
    mode.add_argument("--write", action="store_true", help="update providers.json")
    mode.add_argument("--check", action="store_true", help="exit 1 if providers.json disagrees with fresh data")
    ap.add_argument("--provider", metavar="TYPE", help="only this provider type; others are left unchanged")
    args = ap.parse_args()

    with open(MANIFEST) as f:
        manifest = json.load(f)
    cutoff = parse_time(manifest["cutoff"])
    now = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

    drift, failures, updated = [], [], []
    for p in sorted(manifest["providers"], key=lambda p: (p["namespace"], p["type"])):
        name = "%s/%s" % (p["namespace"], p["type"])
        if args.provider and p["type"] != args.provider:
            updated.append(p)
            continue
        own_cutoff = cutoff
        if p.get("cutoff"):
            own_cutoff = parse_time(p["cutoff"])
            if own_cutoff > cutoff:
                print("== %s\n  ERROR: provider cutoff %s is later than the global cutoff" % (name, p["cutoff"]))
                failures.append(name)
                updated.append(p)
                continue
        print("== %s (%s)%s" % (name, p["github"], "  [own cutoff %s]" % p["cutoff"] if p.get("cutoff") else ""))
        try:
            fresh = analyse(p, own_cutoff)
        except FetchError as e:
            print("  ERROR: %s" % e)
            failures.append(name)
            updated.append(p)
            continue

        print("  cap %s published %s" % (fresh["cap"], fresh["cap_released_at"]))
        print("  stable releases after cutoff: %s" % (", ".join(fresh["released_after_cutoff"]) or "none"))
        print("  blocked (backports after cutoff): %s" % (", ".join(fresh["blocked_versions"]) or "none"))
        if fresh["registry_only"]:
            print("  registry-only at or below cap (%d): %s" % (len(fresh["registry_only"]), ", ".join(fresh["registry_only"])))
        print("  near cutoff (48h): %s" % (", ".join(n["version"] for n in fresh["near_cutoff"]) or "none"))
        if fresh["releases_site_timestamp"]:
            print("  releases.hashicorp.com timestamp: %s" % fresh["releases_site_timestamp"])

        for key in COMPARED:
            if p.get(key) != fresh[key]:
                drift.append("%s: %s\n    file:  %s\n    fresh: %s" % (name, key, json.dumps(p.get(key)), json.dumps(fresh[key])))

        q = dict(p)
        for key in COMPARED + ("evidence",):
            q[key] = fresh[key]
        q["status"] = "verified"
        q["verified_at"] = now
        updated.append(q)

    print()
    if failures:
        print("Could not verify: %s" % ", ".join(failures))
    if drift:
        print("Differences between providers.json and fresh data:")
        for d in drift:
            print("  - " + d)
    else:
        print("providers.json matches fresh data for every provider that was reached.")

    if args.check:
        sys.exit(1 if (drift or failures) else 0)
    if args.write:
        if failures:
            print("Not writing: fix the errors above first. providers.json is unchanged.")
            sys.exit(1)
        order = {(p["namespace"], p["type"]): i for i, p in enumerate(manifest["providers"])}
        manifest["providers"] = sorted(updated, key=lambda p: order[(p["namespace"], p["type"])])
        tmp = MANIFEST + ".tmp"
        with open(tmp, "w") as f:
            json.dump(manifest, f, indent=2)
            f.write("\n")
        os.replace(tmp, MANIFEST)
        print("Wrote %s" % os.path.relpath(MANIFEST, os.getcwd()))
    else:
        print("Proposal only. Re-run with --write to update providers.json.")


if __name__ == "__main__":
    main()
