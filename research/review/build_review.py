#!/usr/bin/env python3
"""
Build the guided review experience: research/review/

Reads the existing encyclopedia data (nothing is re-researched, nothing acquired):
  research/catalogue/assets.json   - 187 asset records
  research/catalogue/sounds.json   - 42 sound records
  research/catalogue/tech.json     - derived mobile budgets
  research/canon_recovered/reconciliation.json - 48 missions + 6 interludes
Writes:
  research/review/review.json      - every record, every field, gap flags
  research/review/index.html       - self-contained review UI

Design rules enforced here:
  * A field that is absent renders as "NOT RECORDED" - never invented, never blank.
  * Approval status is a human decision and starts empty. Nothing is pre-approved.
  * Reviews are saved in the browser (localStorage) and export to JSON.
  * Missing requirements are passed through as MISSING, not filled.
"""
import hashlib
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
CAT = os.path.join(ROOT, "research", "catalogue")

ASSETS = json.load(open(os.path.join(CAT, "assets.json")))
SOUNDS = json.load(open(os.path.join(CAT, "sounds.json")))
CANON = json.load(open(os.path.join(ROOT, "research", "canon_recovered", "reconciliation.json")))
TRIAGE = json.load(open(os.path.join(ROOT, "research", "triage", "triage.json")))

A = ASSETS["assets"]
REQS = ASSETS["requirements"]
GAPS = ASSETS.get("gaps", [])
SOUNDLIST = SOUNDS["sounds"] if isinstance(SOUNDS, dict) and "sounds" in SOUNDS else SOUNDS

TYPE_LABEL = {
    "DOWNLOADABLE_MODEL": ("Downloadable model", "A real product page exists."),
    "ANIMATION_CLIP": ("Animation asset", "Motion data supplied by a real library."),
    "VISUAL_REFERENCE": ("Visual reference", "Proves what the asset must look like. Not the asset."),
    "CUSTOM_PRODUCTION": ("Custom production", "Does not exist yet. Must be commissioned."),
    "UNRESOLVED": ("Unresolved", "Requirement known, solution not identified."),
}

# ---------------------------------------------------------------- field audit
# The 14 fields the review must expose, mapped to where the data actually lives.
REQUIRED_FIELDS = [
    ("name", "Exact asset name", "name"),
    ("preview", "Visual preview", "preview"),
    ("source", "Original source", "source"),
    ("page", "Download / product page", "url"),
    ("licence", "Licence + commercial use", "licence"),
    ("format", "File format", "formats"),
    ("poly", "Polygon / geometry", "polycount"),
    ("tex", "Textures / materials", "texture_res"),
    ("rig", "Rigging availability", "rigged"),
    ("anim", "Animation availability", "animated"),
    ("mobile", "Mobile compatibility", "mobile"),
    ("opt", "Required optimisation", None),
    ("district", "District relevance", "district"),
    ("mission", "Mission relevance", None),
    ("acq", "Acquisition status", "status"),
    ("approval", "Approval status", None),
]

ABSENT = ("", None, [], {})


def present(v):
    return v not in ABSENT


def build_records():
    out = []
    for a in A:
        imgs = a.get("images") or []
        rec = dict(a)
        rec["_images"] = imgs
        rec["_has_preview"] = bool(imgs)
        rec["_sheet"] = None
        sheet = os.path.join(CAT, "sheets", a["id"] + ".jpg")
        if os.path.exists(sheet):
            rec["_sheet"] = "sheets/" + a["id"] + ".jpg"
        # explicit, never-smoothed field presence
        rec["_field_state"] = {}
        for key, label, src in REQUIRED_FIELDS:
            if src is None:
                if key == "approval":
                    rec["_field_state"][key] = ("MISSING", "not part of the data model")
                elif key == "mission":
                    rec["_field_state"][key] = ("MISSING", "no mission mapping exists")
                else:
                    rec["_field_state"][key] = ("MISSING", "field does not exist in the data model")
                continue
            if key == "preview":
                ok = bool(imgs) or rec["_sheet"]
                rec["_field_state"][key] = ("OK", "") if ok else ("MISSING", "no image recorded")
            elif key == "page":
                ok = present(a.get("url"))
                rec["_field_state"][key] = ("OK", "") if ok else ("MISSING", "no page recorded")
            else:
                v = a.get(src)
                ok = present(v)
                if ok and isinstance(v, str) and v.strip().lower() in ("unknown", "n/a", "-"):
                    ok = False
                rec["_field_state"][key] = ("OK", "") if ok else ("MISSING", "not recorded")
        rec["_missing_count"] = sum(1 for s, _ in rec["_field_state"].values() if s == "MISSING")
        out.append(rec)

    # attach the deterministic triage verdict to every record
    tri = {x["id"]: x for x in TRIAGE["assets"]}
    for rec in out:
        t = tri.get(rec["id"])
        if t:
            rec["_triage"] = {"decision": t["decision"], "code": t["code"],
                              "reason": t["reason"], "approve_kind": t.get("approve_kind"),
                              "approve_meaning": t.get("approve_meaning")}
    return out


def build_coverage():
    by_req = {}
    for a in A:
        for r in (a.get("req") or []):
            by_req.setdefault(r, []).append(a["id"])
    reqs = []
    for r in REQS:
        ids = by_req.get(r["id"], [])
        reqs.append({
            "id": r["id"], "cat": r["cat"], "text": r["req"],
            "qty": r.get("qty", ""), "why": r.get("why", ""),
            "coverage": r.get("coverage", ""),
            "records": ids, "n_records": len(ids),
            "state": "NO RECORDS" if not ids else "HAS RECORDS",
        })
    return reqs


def build_missions():
    rows = []
    for m in CANON["missions"]:
        anchor = m["badge"] == "ANCHOR"
        rows.append({
            "n": m["n"], "district": m["district"], "figure": m["power_figure"],
            "badge": "CONFIRMED CANON ANCHOR" if anchor else "SOURCE RECOVERY REQUIRED",
            "title": m["title"],
            "state": "ANCHOR — event confirmed, dossier missing" if anchor
                     else "UNRESOLVED — no approved content exists",
            "assets": [],  # deliberately empty: no mission-specific requirement can be attached
        })
    inter = [{"i": i["i"], "title": None,
              "state": "UNRESOLVED — no approved content exists"} for i in CANON["interludes"]]
    return rows, inter


def districts(records):
    names = ["ashfield", "harbor-row", "neon-mile", "hollows", "foundry", "crown-square"]
    out = []
    for d in names:
        spec = [r["id"] for r in records if d in (r.get("district") or [])]
        anyd = [r["id"] for r in records if "all" in (r.get("district") or []) or d in (r.get("district") or [])]
        out.append({"key": d, "specific": spec, "n_specific": len(spec),
                    "n_total": len(anyd)})
    return out


def main():
    records = build_records()
    reqs = build_coverage()
    missions, interludes = build_missions()
    dist = districts(records)

    cats = {}
    for r in records:
        cats.setdefault(r["cat"], []).append(r["id"])

    payload = {
        "_readme": ("Guided review data. Generated from the existing encyclopedia. "
                    "No asset was acquired, downloaded or created to build this page."),
        "generated_from": {
            "assets.json": "187 records",
            "sounds.json": f"{len(SOUNDLIST)} records",
            "reconciliation.json": "48 missions, 6 interludes",
        },
        "types": {k: {"label": v[0], "meaning": v[1],
                      "count": sum(1 for r in records if r["type"] == k)}
                  for k, v in TYPE_LABEL.items()},
        "records": records,
        "sounds": SOUNDLIST,
        "requirements": reqs,
        "gaps": GAPS,
        "missions": missions,
        "interludes": interludes,
        "districts": dist,
        "categories": {k: sorted(v) for k, v in sorted(cats.items())},
        "field_audit": [
            {"key": k, "label": lbl,
             "ok": sum(1 for r in records if r["_field_state"][k][0] == "OK"),
             "missing": sum(1 for r in records if r["_field_state"][k][0] == "MISSING"),
             "total": len(records)}
            for k, lbl, _ in REQUIRED_FIELDS
        ],
        "triage": {"counts": TRIAGE["counts"], "sound_counts": TRIAGE["sound_counts"],
                   "rules": TRIAGE["rules"],
                   "sounds": TRIAGE["sounds"]},
        "counts": {
            "records": len(records),
            "with_preview": sum(1 for r in records if r["_has_preview"] or r["_sheet"]),
            "without_preview": sum(1 for r in records if not (r["_has_preview"] or r["_sheet"])),
            "sheets": sum(1 for r in records if r["_sheet"]),
            "sounds": len(SOUNDLIST),
            "sounds_verified": sum(1 for s in SOUNDLIST if s.get("verified")),
            "requirements": len(reqs),
            "reqs_no_records": sum(1 for r in reqs if r["n_records"] == 0),
            "missions": len(missions),
            "mission_anchors": sum(1 for m in missions if "ANCHOR" in m["state"]),
            "interludes": len(interludes),
            "by_type": {k: sum(1 for r in records if r["type"] == k) for k in TYPE_LABEL},
            "by_status": {s: sum(1 for r in records if r["status"] == s)
                          for s in ("SOURCED", "IDENTIFIED", "GAP")},
        },
    }

    out = os.path.join(HERE, "review.json")
    json.dump(payload, open(out, "w"), indent=1)
    print(f"wrote {out}")
    c = payload["counts"]
    print(f"  records={c['records']} with_preview={c['with_preview']} without={c['without_preview']} sheets={c['sheets']}")
    print(f"  sounds={c['sounds']} verified={c['sounds_verified']}")
    print(f"  reqs={c['requirements']} no_records={c['reqs_no_records']}")
    print(f"  missions={c['missions']} anchors={c['mission_anchors']} interludes={c['interludes']}")


if __name__ == "__main__":
    main()
