#!/usr/bin/env python3
"""Verify the governance copies are byte-identical to their recorded SHA-256.

WHY THIS EXISTS
V1.1 §01 requires a pristine read-only copy of the master in the governance directory with its SHA-256
recorded, and requires the prior version and hash to be retained. A hash written in a README proves nothing
on its own: nothing stops the file being edited later, and nobody re-checks. This gate makes the record
enforceable, and it is run by tools/verify.sh.

It also cross-checks the two embedded sources against the hashes V1.1 §17 *declares* for them. That is the
part that catches a substituted or paraphrased appendix: the declared hash is inside the master, so if the
embedded V10 were quietly replaced the declared and actual values would diverge.

Exit code is 0 only when every listed file exists, is readable, and hashes to its record.

    python3 tools/pipeline/governance_check.py
"""

from __future__ import annotations

import hashlib
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
GOV = os.path.join(ROOT, "production", "governance")

# Recorded in production/governance/README.md. Kept here as data so a mismatch fails the build rather than
# producing a warning in a document nobody re-reads.
EXPECTED = {
    "LEVERAGE_CINDER_CITY_COMPLETE_GAME_PRODUCTION_BIBLE_V1_1.html":
        "b383a978ffd95c9470510eeaa4547b9baa88755033c9367d20d3f4c9ae5efad6",
    "LEVERAGE_CINDER_CITY_LOCKED_MASTER_PRODUCTION_SPEC.html":
        "5d8cd99792f074815d5a8a02494f9f4a9f97ae8e9725d5ca58b9e74080e52691",
    "LEVERAGE_CINDER_CITY_V10_IMPLEMENTATION_ENCYCLOPEDIA_COMPANION.html":
        "86c93cfbfd40d5e613d8410c5e15d7d0cda5d19c97d4bbf6a292645074fd785f",
    "LEVERAGE_CINDER_CITY_R1.6_COMPLETE_ASSET_FIRST_PRODUCTION_DIRECTIVE.html":
        "cc6cb8d5ef79f4e22f57ea0909679fa7063389a4c8c07ba28b2e0c801eda3d22",
}

BIBLE = "LEVERAGE_CINDER_CITY_COMPLETE_GAME_PRODUCTION_BIBLE_V1_1.html"


def sha256(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def main() -> int:
    problems: list[str] = []

    for name, want in EXPECTED.items():
        path = os.path.join(GOV, name)
        if not os.path.isfile(path):
            problems.append(f"missing: {name}")
            continue
        got = sha256(path)
        if got != want:
            problems.append(f"hash mismatch: {name}\n    recorded {want}\n    actual   {got}")
            continue
        # File mode is NOT enforced here, deliberately.
        #
        # git does not preserve write permission bits: core.fileMode only tracks the executable bit, so a
        # `chmod a-w` copy is checked out writable in every fresh clone. Requiring it therefore failed the
        # gate on clean-clone verification while passing in the original working tree - a check that
        # encoded a property of one machine rather than a property of the document.
        #
        # The lock that actually holds is the SHA-256, which IS version-controlled: any edit to a
        # canonical copy changes the hash and fails. Read-only mode is still applied in the working tree
        # as a speed bump against accidental in-place editing; it is reported, never enforced.
        writable = os.access(path, os.W_OK)
        print(f"GOV PASS {name}" + (" (mode writable in this checkout; hash is the lock)" if writable else ""))

    # §17 declares the hashes of the two embedded appendices. The declared value lives INSIDE the master,
    # so this comparison is independent of the EXPECTED table above.
    bible = os.path.join(GOV, BIBLE)
    if os.path.isfile(bible):
        html = open(bible, encoding="utf-8", errors="replace").read()
        declares = dict(re.findall(
            r"(LEVERAGE_CINDER_CITY_(?:V10_IMPLEMENTATION_ENCYCLOPEDIA_COMPANION|R1\.6_COMPLETE_ASSET_FIRST"
            r"_PRODUCTION_DIRECTIVE)\.html)\D{0,200}?SHA-256:\s*([0-9a-f]{64})", html))
        if len(declares) != 2:
            problems.append(f"V1.1 §17 declares {len(declares)} embedded hashes, expected 2")
        for name, declared in declares.items():
            path = os.path.join(GOV, name)
            if not os.path.isfile(path):
                problems.append(f"§17 declares {name} but it is not in the governance directory")
                continue
            actual = sha256(path)
            if actual != declared:
                problems.append(
                    f"§17 declared/actual mismatch for {name}\n"
                    f"    declared (inside V1.1) {declared}\n    actual (file here)      {actual}")
            else:
                print(f"GOV PASS {name} matches its V1.1 §17 declaration")

    if problems:
        print("GOVERNANCE RESULT FAIL")
        for p in problems:
            print("  " + p)
        return 1
    print(f"GOVERNANCE RESULT PASS files={len(EXPECTED)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
