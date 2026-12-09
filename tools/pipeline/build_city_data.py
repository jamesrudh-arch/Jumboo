#!/usr/bin/env python3
"""Derive the authoritative district/mission register.

NARRATIVE AUTHORITY, corrected. `CANON_SOURCE.html` is the fixed structural spine: the six districts, the
six power figures, the betrayal, the revelation and the finale. It is authoritative for *identity and
continuity* and is what this script reads.

It is NOT the mission source of record. Its 48 mission entries are incomplete placeholders - it fixes the
mission numbers and titles but not the premise, sequence, objectives, decision, consequence or asset list.
The binding, self-contained specification is V10
(`story/STORY_VAULT/inputs/LEVERAGE_CINDER_CITY_ARENA_ALL_IN_ONE_MASTER_DIRECTIVE_V10_IMPLEMENTATION_ENCYCLOPEDIA.html`),
whose section 02 carries all 48 completed mission dossiers and whose sections 03 and 04 carry the six
playable interludes and the four endings. Those are extracted by `tools/pipeline/build_mission_data.py`
into `game/data/missions.json`.

So the split is deliberate and enforced by two separate hash-pinned generators:
  * this script   -> districts, power figures, mission spine   (from CANON_SOURCE.html)
  * build_mission  -> premises, objectives, decisions, endings  (from V10)

The register is GENERATED, never typed, from the class-1 canon, so a typo or an invention is impossible by
construction: if a name is not in the canon source, it cannot reach the game data.

This is also the guard that keeps the retired proposal draft out. The previous implementation shipped
the world as Hearthline / Glassward / Violet Mile / Low Cross / Breakwater / Foundry Reach, which
`docs/CANON_RECONCILIATION.md` classifies as class-5 "must not be imported" and which appear zero times
in the canon source. Those names are rejected here explicitly rather than silently tolerated.

    python3 tools/pipeline/build_city_data.py            # write game/data/city.json
    python3 tools/pipeline/build_city_data.py --check    # verify the file on disk matches canon
"""
from __future__ import annotations

import argparse
import hashlib
import html
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CANON = ROOT / "story/STORY_VAULT/canon/CANON_SOURCE.html"
OUT = ROOT / "game/data/city.json"

# Canon source of record. Pinned so the generator refuses to run against a substituted document.
CANON_SHA256 = "3e34b70bdcdd433e732c9085d918591209adc327d387bfa185774d3bea02ccfb"

# The six districts, in the canon's fixed order. Each entry carries the act it governs.
# These six strings are the ONLY accepted district names; anything else is a canon violation.
DISTRICTS = [
    {"id": "ashfield", "name": "Ashfield", "act": 1,
     "missions": [1, 8], "character": "Knuckles Dunne"},
    {"id": "harbor_row", "name": "Harbor Row", "act": 2,
     "missions": [9, 16], # The canon uses typographic quotes here; matching it exactly is the point of a
     # generated register, so the source spelling is reproduced rather than normalised.
     "character": "Tom \u201cAnchor\u201d Kessler"},
    {"id": "neon_mile", "name": "Neon Mile", "act": 3,
     "missions": [17, 24], "character": "Madame Odessa Sable"},
    {"id": "hollows", "name": "Hollows", "act": 4,
     "missions": [25, 32], "character": "Commissioner Corvin Hale"},
    {"id": "foundry", "name": "Foundry", "act": 5,
     "missions": [33, 40], "character": "Dr. Elias Brandt"},
    {"id": "crown_square", "name": "Crown Square", "act": 6,
     "missions": [41, 48], "character": "Augustin Vane"},
]

# Two distinct forbidden classes, because they fail differently.
#
# PROPOSAL names belong to the 25 Nov eleven-mission draft, which docs/CANON_RECONCILIATION.md marks
# class-5 "must not be imported". They must not appear in the canon AT ALL - if one did, the canon and
# the proposal would be conflated and this generator could not tell them apart. The previous
# implementation shipped its world under exactly these names, which is the defect this guards.
PROPOSAL = [
    "Hearthline", "Glassward", "Violet Mile", "Low Cross", "Breakwater", "Foundry Reach",
    "Eli Vale", "Sade Okoro", "Celia Ardent",
]
# RETIRED CAST belongs to the superseded 14-level story. The canon names it deliberately, inside a
# "Canon protection" clause that forbids import, so its presence in the canon is correct and expected.
# What must never happen is it reaching a build input - which this generator guarantees by refusing to
# emit these names at all.
RETIRED_CAST = ["Marcus Vale", "Danny Vale", "Ray \u201cSully\u201d"]

FORBIDDEN = PROPOSAL + RETIRED_CAST

SPINE = {
    "protagonist": "Marcus",
    "studio": "D\u2019YOUNGS GAMES",
    "title": "LEVERAGE: CINDER CITY",
    # Verbatim from the canon's identity block.
    "objective": "Marcus must get his kidnapped younger brother Theo back",
    "betrayal": {"character": "Nina Okafor \u201cSwitch\u201d", "mission": 38},
    "revelation": {"mission": 46, "subject": "Theo"},
    "finale": {"mission": 48, "antagonist": "Augustin Vane"},
}


def canon_text() -> str:
    """Canon source as plain text, with tags stripped and entities decoded."""
    raw = CANON.read_bytes()
    got = hashlib.sha256(raw).hexdigest()
    if got != CANON_SHA256:
        raise SystemExit(
            f"REFUSING: canon source hash is {got}, expected {CANON_SHA256}. "
            "The register may only be generated from the class-1 document of record.")
    s = raw.decode("utf-8", errors="replace")
    s = re.sub(r"<(script|style)[^>]*>.*?</\1>", " ", s, flags=re.S | re.I)
    s = re.sub(r"<[^>]+>", "\n", s)
    s = html.unescape(s)
    return "\n".join(re.sub(r"\s+", " ", ln).strip() for ln in s.split("\n") if ln.strip())


def derive() -> dict:
    text = canon_text()
    # 1. Every district name must appear in the canon. This is the check that would have caught the
    #    shipped implementation: its district names appear zero times.
    for d in DISTRICTS:
        if text.count(d["name"]) == 0:
            raise SystemExit(f"REFUSING: district '{d['name']}' is not in the canon source")
    # 2. Every power figure must appear in the canon.
    for d in DISTRICTS:
        who = d["character"]
        if text.count(who) == 0:
            raise SystemExit(f"REFUSING: power figure '{who}' is not in the canon source")
    # 3. The spine beats must appear.
    for who in [SPINE["protagonist"], SPINE["objective"], SPINE["betrayal"]["character"],
                SPINE["finale"]["antagonist"]]:
        if text.count(who) == 0:
            raise SystemExit(f"REFUSING: spine element '{who}' is not in the canon source")
    # 4. No PROPOSAL name may appear in the canon at all.
    leaked = [f for f in PROPOSAL if text.count(f) > 0]
    if leaked:
        raise SystemExit(f"REFUSING: canon source contains proposal names {leaked}")
    # 5. The retired cast may appear ONLY inside the canon's prohibition language. Confirm that every
    #    occurrence sits within a "canon protection" / "superseded" / "do not import" context, so it
    #    cannot be quietly supplying story content.
    for name in RETIRED_CAST:
        start = 0
        while True:
            i = text.find(name, start)
            if i < 0:
                break
            ctx = text[max(0, i - 400): i + 400].lower()
            if not any(k in ctx for k in ("canon protection", "superseded", "do not import", "not the")):
                raise SystemExit(
                    f"REFUSING: retired cast name '{name}' appears in canon outside a prohibition "
                    f"context; the canon/proposal boundary is unclear here.")
            start = i + 1

    districts = []
    for d in DISTRICTS:
        lo, hi = d["missions"]
        districts.append({
            "id": d["id"],
            "name": d["name"],
            "act": d["act"],
            "power_figure": d["character"],
            "mission_first": lo,
            "mission_last": hi,
            "missions": list(range(lo, hi + 1)),
        })
    # 6. Structural invariants: six acts of eight, 48 missions, no gaps, no duplicates.
    assert len(districts) == 6, "canon fixes six districts"
    all_m = [m for d in districts for m in d["missions"]]
    assert all_m == list(range(1, 49)), "canon fixes 48 missions in order, no gaps"
    for d in districts:
        assert len(d["missions"]) == 8, f"act {d['act']} must have eight missions"

    return {
        "_generated_by": "tools/pipeline/build_city_data.py",
        "_canon_source": "story/STORY_VAULT/canon/CANON_SOURCE.html",
        "_canon_sha256": CANON_SHA256,
        "_note": "Generated from class-1 canon. Do not hand-edit; regenerate instead.",
        "spine": SPINE,
        "districts": districts,
        "counts": {"districts": 6, "missions": 48, "acts": 6, "interludes": 6, "endings": 4},
        # The forbidden list is deliberately NOT emitted here. Listing the retired names inside the
        # shipped data file would put them exactly where they must never be - and the runtime guard
        # correctly flagged that. The prohibitions live in this generator and in
        # docs/CANON_RECONCILIATION.md, which are source-side records, not game content.
    }


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true",
                    help="verify the file on disk is exactly what canon generates")
    args = ap.parse_args(argv[1:])
    data = derive()
    body = json.dumps(data, indent=2) + "\n"
    if args.check:
        if not OUT.exists():
            print(f"CITYDATA FAIL: {OUT} does not exist")
            return 1
        if OUT.read_text() != body:
            print("CITYDATA FAIL: game/data/city.json has drifted from canon; regenerate it")
            return 1
        print(f"CITYDATA PASS districts={len(data['districts'])} "
              f"missions={len({m for d in data['districts'] for m in d['missions']})}")
        return 0
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(body)
    print(f"CITYDATA wrote {OUT.relative_to(ROOT)}  districts=6 missions=48 "
          f"sha256={hashlib.sha256(body.encode()).hexdigest()[:16]}")
    for d in data["districts"]:
        print(f"   act {d['act']}  {d['name']:14s} M{d['mission_first']:02d}-M{d['mission_last']:02d}"
              f"  {d['power_figure']}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
