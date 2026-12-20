#!/usr/bin/env python3
"""Animation inventory traceability against V10 §14.7's required categories.

WHY THIS EXISTS
Two numbers were circulating for the animation requirement: 46 (the clips actually shipped in
marcus_hero.glb) and 77 (a figure asserted in a previous report). Neither was checked against the
authoritative text, so this file establishes what the specification actually requires and what actually
exists.

WHAT THE AUTHORITY ACTUALLY SAYS
V10 §14.7 ("Characters, rigs, animation and facial performance") does not state a clip COUNT. It states a
list of required CATEGORIES:

    "Separate animation source clips from gameplay state. Required categories include locomotion in 8
     directions, start/stop/turn, crouch, climb, traversal, interaction, phone, conversation gestures,
     five combat disciplines, hit reactions, knockdown/get-up, weapon handling, stealth takedown,
     surrender, panic, civilian reactions, driving, boating, swimming, death and boss-specific
     performance."

Searched for the literal string "77" across V1.1, the Locked Master, V10 and R1.6: it appears zero times in
all four documents. The 120+/130+/170/115/40 clip figures in V10 §14.7 and §12 are SOURCE LIBRARY catalogue
sizes (Quaternius UAL, Mixamo, CMU, KinemIQ), explicitly described as "a source of clips to retarget and
test, not as a complete combat system" - they are not project requirements.

So the requirement is 21 categories, and the honest question is which are covered. That is what this script
answers, by name-matching the categories against the clips that are really in the GLB - not against a
number someone typed into a report.

Coverage is deliberately conservative: a category only counts as COVERED when at least one shipped,
non-static clip clearly implements it. Everything else is PARTIAL (some motion exists but not the
direction/variant the category asks for) or MISSING.

Usage:
    python3 tools/pipeline/anim_traceability.py                 # report
    python3 tools/pipeline/anim_traceability.py --write         # write production/ANIMATION_TRACEABILITY.md
    python3 tools/pipeline/anim_traceability.py --check         # fail if the committed report is stale
"""

from __future__ import annotations

import argparse
import json
import os
import struct
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "production", "ANIMATION_TRACEABILITY.md")
GLB = os.path.join(ROOT, "game", "assets", "models", "marcus_hero.glb")

# V10 §14.7 required categories, in the order the specification lists them.
# Each entry: (category id, category name, matcher description, [(clip_glob_or_name, note)])
# A category is COVERED only if every clip listed for it actually exists in the GLB.
CATEGORIES = [
    # Only forward locomotion exists. The category asks for eight DIRECTIONS (fwd/back/left/right and
    # diagonals at walk and run). Marking a single forward loop as covering this would be exactly the
    # "apparently complete" reporting the owner called out, so it stays PARTIAL.
    ("C01", "locomotion, 8 directions",
     "8 directional walk/jog/sprint variants",
     [("ual_Walk_Loop", "forward only"),
      ("__MISSING_7_DIRECTIONS__", "no strafe, no backpedal, no diagonals, no run variants")]),
    ("C02", "start / stop / turn",
     "idle->move and move->idle transitions, turns in place",
     []),
    ("C03", "crouch",
     "crouch idle + crouch movement",
     [("ual_Crouch_Idle_Loop", ""), ("ual_Crouch_Fwd_Loop", "forward only"),
      ("__MISSING_CROUCH_DIRECTIONS__", "no strafe or turn")]),
    ("C04", "climb",
     "climb up/down ledges and ladders",
     []),
    ("C05", "traversal",
     "jump start/loop/land, roll, vault, mantle",
     [("ual_Jump_Start", ""), ("ual_Jump_Loop", ""), ("ual_Jump_Land", ""), ("ual_Roll", ""),
      ("__MISSING_VAULT_MANTLE__", "no vault or mantle")]),
    ("C06", "interaction",
     "generic interact, pick up, sit, use",
     [("ual_Interact", ""), ("ual_PickUp_Table", ""), ("ual_Sitting_Idle_Loop", "")]),
    ("C07", "phone",
     "answer, hold to ear, dial, hang up",
     []),
    ("C08", "conversation gestures",
     "talking idles with gesture variety",
     [("ual_Idle_Talking_Loop", ""), ("ual_Sitting_Talking_Loop", "")]),
    # Three of the five authored disciplines have motion. Two do not exist as clips, so this is not
    # covered however complete the three that do exist may be.
    ("C09", "five combat disciplines",
     "the five authored disciplines (see §14.7 / gameplay spec)",
     [("ual_Punch_Jab", "1 discipline: unarmed"),
      ("ual_Sword_Attack", "1 discipline: bladed"),
      ("ual_Pistol_Shoot", "1 discipline: firearm"),
      ("__MISSING_DISCIPLINE_4__", "no clip"),
      ("__MISSING_DISCIPLINE_5__", "no clip")]),
    ("C10", "hit reactions",
     "distinct reactions by body region",
     [("ual_Hit_Chest", ""), ("ual_Hit_Head", "")]),
    ("C11", "knockdown / get-up",
     "knockdown, lying, get-up",
     []),
    ("C12", "weapon handling",
     "aim, reload, equip/unequip, holster",
     [("ual_Pistol_Aim_Neutral", ""), ("ual_Pistol_Reload", ""), ("ual_Pistol_Idle_Loop", "")]),
    ("C13", "stealth takedown",
     "approach, takedown, drag body",
     []),
    ("C14", "surrender",
     "hands up, kneel, compliance",
     []),
    ("C15", "panic",
     "crowd panic and flee",
     []),
    ("C16", "civilian reactions",
     "work loops, idle variety, notice/alert",
     [("ual_Idle_Loop", "generic idle only"),
      ("__MISSING_CIVILIAN_ROUTINES__", "no work loops or alert reactions")]),
    ("C17", "driving",
     "drive loop, enter/exit vehicle",
     [("ual_Driving_Loop", "loop only"),
      ("__MISSING_VEHICLE_ENTER_EXIT__", "no clip")]),
    ("C18", "boating",
     "boat helm, enter/exit",
     []),
    ("C19", "swimming",
     "swim forward and idle",
     [("ual_Swim_Fwd_Loop", ""), ("ual_Swim_Idle_Loop", ""),
      ("__MISSING_WATER_ENTER_EXIT__", "no enter/exit water")]),
    # The category asks for variants by direction and cause. One forward death does not satisfy that, and
    # counting it as covered would make a single clip stand in for a set.
    ("C20", "death",
     "multiple death variants by direction/cause",
     [("ual_Death01", "1 variant"),
      ("__MISSING_DEATH_VARIANTS__", "no other variants")]),
    ("C21", "boss-specific performance",
     "per-boss intro, phase transitions, defeat",
     []),
]


def glb_clips(path: str) -> list[str]:
    with open(path, "rb") as fh:
        head = fh.read(20)
        if head[:4] != b"glTF":
            raise SystemExit(f"not a GLB: {path}")
        ln = struct.unpack("<I", head[12:16])[0]
        j = json.loads(fh.read(ln))
    return [a.get("name", "?") for a in j.get("animations", [])]


def static_clips() -> set:
    """Clips that are single poses rather than animation.

    Read from the clip sweep's own report (`CLIP_OUT`), which already flags each row `is_pose`. The clip
    sweep is the authority on whether a clip animates: it samples the tracks and measures displacement.
    A category covered only by a static pose is not covered, so these are excluded from coverage.
    """
    for cand in ("/tmp/clip_report.json",
                 os.path.join(ROOT, "production", "runs", "run13", "evidence", "clip_report.json")):
        if not os.path.isfile(cand):
            continue
        try:
            data = json.load(open(cand))
        except Exception:
            continue
        return {c["name"] for c in data.get("clips", []) if c.get("is_pose")}
    return set()


def evaluate(clips: list[str], static: set) -> list[dict]:
    have = set(clips)
    rows = []
    for cid, name, need, mapping in CATEGORIES:
        found = [c for c, _note in mapping
                 if not c.startswith("__MISSING") and c in have and c not in static]
        missing = [c.replace("__MISSING_", "").replace("__", "") for c, _n in mapping
                   if c.startswith("__MISSING") or c not in have or c in static]
        # If the mapping carries explicit placeholders for motion that does not exist, the category cannot
        # be COVERED even when every real clip in it is present.
        has_placeholder = any(c.startswith("__MISSING") for c, _n in mapping)
        if mapping and not missing and not has_placeholder:
            status = "COVERED"
        elif found:
            status = "PARTIAL"
        else:
            status = "MISSING"
        rows.append({
            "id": cid, "category": name, "requires": need,
            "clips": found, "missing": missing, "status": status,
        })
    return rows


def render(rows: list[dict], clips: list[str], static: set) -> str:
    counts = {}
    for r in rows:
        counts[r["status"]] = counts.get(r["status"], 0) + 1
    total = len(rows)
    lines = [
        "# Animation inventory traceability — V10 §14.7",
        "",
        "Generated by `tools/pipeline/anim_traceability.py`. **Do not hand-edit.**",
        "",
        "## What the specification requires",
        "",
        "V10 §14.7 defines the animation requirement as **21 named categories**, not a clip count. The",
        "literal string `77` appears **zero times** across V1.1, the Locked Master, V10 and R1.6, so the",
        "figure of 77 clips asserted in an earlier report has no basis in the governing documents and is",
        "not used here. The 120+/130+/170/115/40 figures in V10 §12 and §14.7 are source-library catalogue",
        "sizes, described in the text as \"a source of clips to retarget and test, not as a complete combat",
        "system\".",
        "",
        "## Summary",
        "",
        "| Status | Categories |",
        "|---|---|",
    ]
    for k in ("COVERED", "PARTIAL", "MISSING"):
        lines.append(f"| {k} | {counts.get(k, 0)} |")
    lines += [
        f"| **Total required** | **{total}** |",
        "",
        f"Shipped clips in `marcus_hero.glb`: **{len(clips)}** "
        f"({len(clips) - len(static)} animated, {len(static)} static poses).",
        "",
        "## Category detail",
        "",
        "| ID | Required category | Needs | Clips present | Status |",
        "|---|---|---|---|---|",
    ]
    for r in rows:
        present = ", ".join(f"`{c}`" for c in r["clips"]) or "—"
        lines.append(f"| {r['id']} | {r['category']} | {r['requires']} | {present} | **{r['status']}** |")

    lines += ["", "## Clip inventory", "",
              "Every clip in the shipped GLB, with its category mapping. A clip that is listed in",
              "`Animated` as NO is a static pose, not an animation, and never counts toward coverage.",
              "", "| Clip | Animated | Categories |", "|---|---|---|"]
    by_clip: dict = {}
    for r in rows:
        for c in r["clips"]:
            by_clip.setdefault(c, []).append(r["id"])
    for c in sorted(clips):
        cats = ", ".join(by_clip.get(c, [])) or "— (not mapped to a §14.7 category)"
        anim = "NO (static pose)" if c in static else "YES"
        lines.append(f"| `{c}` | {anim} | {cats} |")
    lines += [
        "",
        "## Honest reading of this table",
        "",
        f"{counts.get('MISSING', 0)} of {total} required categories have no clip at all, and "
        f"{counts.get('PARTIAL', 0)} have only a subset of the motion the category asks for. The animation",
        "set is therefore **not complete**, and P05.1 cannot be called PASS on this evidence. What the 46",
        "clips do prove is that a retarget pipeline works end to end: source clips from the CC0 Quaternius",
        "Universal Animation Library are retargeted onto the 52-bone rig, imported into Godot, and play.",
        "",
        "The gap is content, not machinery. Filling it means sourcing or authoring the missing categories",
        "and retargeting them, which is the next work item rather than something this report can assert.",
        "",
    ]
    return "\n".join(lines)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--write", action="store_true")
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args()

    clips = glb_clips(GLB)
    static = static_clips()
    rows = evaluate(clips, static)
    body = render(rows, clips, static)

    if args.check:
        if not os.path.isfile(OUT):
            print("ANIMTRACE FAIL: report missing; run with --write")
            return 1
        if open(OUT, encoding="utf-8").read() != body:
            print("ANIMTRACE FAIL: production/ANIMATION_TRACEABILITY.md is stale; regenerate")
            return 1
        print("ANIMTRACE PASS")
        return 0

    counts = {}
    for r in rows:
        counts[r["status"]] = counts.get(r["status"], 0) + 1
    for r in rows:
        mark = {"COVERED": "ok  ", "PARTIAL": "part", "MISSING": "MISS"}[r["status"]]
        print(f"ANIMTRACE {mark} {r['id']} {r['category']}"
              + (f"  missing={','.join(r['missing'])}" if r["missing"] else ""))

    if args.write:
        os.makedirs(os.path.dirname(OUT), exist_ok=True)
        open(OUT, "w", encoding="utf-8").write(body)
        print(f"ANIMTRACE wrote {OUT}")
    print(f"ANIMTRACE RESULT clips={len(clips)} static={len(static)} categories={len(rows)} "
          f"covered={counts.get('COVERED',0)} partial={counts.get('PARTIAL',0)} "
          f"missing={counts.get('MISSING',0)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
