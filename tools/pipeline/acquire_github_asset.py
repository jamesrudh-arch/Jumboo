#!/usr/bin/env python3
"""Acquires a file from a GitHub repository through the API and records full provenance.

raw.githubusercontent.com is not reachable from this environment; api.github.com is. The Contents API can
serve file bytes with `Accept: application/vnd.github.raw`, which makes lawful CC0 acquisition possible
without any other host. Every acquisition records: repository, exact path, blob SHA, size, computed
SHA-256, the repository's declared licence and a licence-file hash, so a rights record always exists beside
the bytes.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import sys
import urllib.request
from rejection_registry import assert_allowed

API = "https://api.github.com"


def get(url, accept="application/vnd.github.raw", timeout=180):
    req = urllib.request.Request(url, headers={
        "Accept": accept, "User-Agent": "LEVERAGE-production-acquisition"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read()


def meta(url):
    return json.loads(get(url, accept="application/vnd.github+json"))


def sha256_bytes(b):
    return hashlib.sha256(b).hexdigest()


def acquire(repo, path, out_dir, manifest):
    contents_url = f"{API}/repos/{repo}/contents/{path}"
    try:
        info = meta(contents_url)
    except Exception as e:
        print(f"ACQUIRE FAIL meta {repo}/{path}: {e}")
        return False
    if isinstance(info, list):
        print(f"ACQUIRE SKIP {path} is a directory")
        return False
    blob_sha = info.get("sha")
    declared = int(info.get("size", 0))
    data = get(contents_url)
    if len(data) != declared:
        print(f"ACQUIRE FAIL size mismatch {path}: got {len(data)} want {declared}")
        return False
    # Verify the bytes against the git blob SHA, which is SHA-1 over "blob <len>\0<data>".
    h = hashlib.sha1()
    h.update(b"blob %d\0" % len(data))
    h.update(data)
    git_ok = h.hexdigest() == blob_sha
    if not git_ok:
        print(f"ACQUIRE FAIL blob sha mismatch {path}")
        return False

    assert_allowed(data, f"{repo}/{path}")
    os.makedirs(out_dir, exist_ok=True)
    dest = os.path.join(out_dir, path.replace("/", "__"))
    with open(dest, "wb") as fh:
        fh.write(data)
    rec = {
        "repository": repo,
        "source_url": f"https://github.com/{repo}/blob/main/{path}",
        "raw_path": path,
        "blob_sha1": blob_sha,
        "sha256": sha256_bytes(data),
        "bytes": len(data),
        "local": os.path.relpath(dest, os.path.dirname(manifest)),
        "verified_against_git_blob": True,
    }
    print(f"ACQUIRE OK {path} {len(data)}b sha256={rec['sha256'][:16]}...")
    return rec


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--repo", required=True)
    ap.add_argument("--files", required=True, nargs="+")
    ap.add_argument("--out", required=True)
    ap.add_argument("--manifest", required=True)
    ap.add_argument("--note", default="")
    args = ap.parse_args(argv[1:])

    repo_meta = meta(f"{API}/repos/{args.repo}")
    licence = repo_meta.get("license") or {}
    lic_sha = ""
    try:
        lic = meta(f"{API}/repos/{args.repo}/contents/LICENSE")
        lic_sha = lic.get("sha") if isinstance(lic, dict) else ""
    except Exception:
        pass

    entry = {
        "repository": args.repo,
        "description": repo_meta.get("description"),
        "licence_spdx": licence.get("spdx_id"),
        "licence_name": licence.get("name"),
        "licence_file_blob_sha1": lic_sha,
        "default_branch": repo_meta.get("default_branch"),
        "repo_pushed_at": repo_meta.get("pushed_at"),
        "note": args.note,
        "acquired_at": __import__("datetime").datetime.utcnow().strftime("%Y-%m-%dT%H:%M:%SZ"),
        "files": [],
    }
    for f in args.files:
        rec = acquire(args.repo, f, args.out, args.manifest)
        if rec:
            entry["files"].append(rec)

    hist = []
    if os.path.exists(args.manifest):
        hist = json.load(open(args.manifest))
    hist.append(entry)
    with open(args.manifest, "w") as fh:
        json.dump(hist, fh, indent=2)
    print(f"ACQUIRE recorded {len(entry['files'])} files -> {args.manifest}")
    return 0 if entry["files"] else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
