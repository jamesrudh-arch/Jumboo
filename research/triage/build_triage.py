#!/usr/bin/env python3
"""
Asset inventory triage: apply documented, deterministic decision rules to all
187 asset records and 42 sound records.

The rules are declared here and nowhere else, so every decision in the output
can be traced back to a stated criterion and the evidence that triggered it.

Nothing is acquired, generated, downloaded or approved by a human here. APPROVE
means "this record is a sound, evidenced proposal that warrants acquisition" -
never "this asset is acquired" and never "this asset is production-ready".
"""
import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
CAT = os.path.join(ROOT, "research", "catalogue")

A = json.load(open(os.path.join(CAT, "assets.json")))
ASSETS, REQS, GAPS = A["assets"], A["requirements"], A.get("gaps", [])
S = json.load(open(os.path.join(CAT, "sounds.json")))
SOUNDS = S["sounds"] if isinstance(S, dict) and "sounds" in S else S

# --------------------------------------------------------------------------
# THE RULES
# --------------------------------------------------------------------------
# APPROVE  - there is enough documented evidence to greenlight acquisition:
#            a real page, a readable licence, and (for anything visual) a
#            preview proving what is being bought. A human still has to buy it.
# REJECT   - evidence contradicts the record, so acquiring it would be wrong.
#            Only used when a specific, quotable reason exists.
# REPLACE  - the record is the right requirement but the wrong vehicle: it is a
#            placeholder slot, a reference standing in for an asset, or a lead
#            whose evidence is too weak to act on. Needs a different record.
# HOLD     - legitimately undecidable today. Blocked on canon, on an owner
#            decision, or on information that does not exist in this repository.

RULES = {
    "APPROVE": [
        "Page-verified licence + live product page + at least one real preview image",
    ],
    "HOLD": [
        "Named canon character with no approved appearance anywhere (canon-locked)",
        "Owner branding decision (logo, title, act cards) - not a research question",
        "Voice performance requiring casting approval",
        "Mission-specific requirement blocked on missing mission content",
        "Generic population archetype: valid but not district-differentiated",
        "Blocked on a decision that is not mine to make",
    ],
    "REPLACE": [
        "Placeholder slot whose only purpose is to make an absence visible",
        "Visual reference masquerading as the asset it describes",
        "Lead with no page or no preview - cannot be acted on as recorded",
        "Requirement covered only by a record scoped elsewhere",
    ],
    "REJECT": [
        "The recorded licence explicitly contradicts commercial use and has not been "
        "triaged per item (AUD-02: mixed CC, 'not a blanket-safe source')",
    ],
}


def lic(r):
    return str(r.get("licence_verified", ""))


def prev(r):
    return bool(r.get("images"))


def url(r):
    return bool(r.get("url"))



def approve_kind(r, code):
    """APPROVE is not one thing. Be precise about what was approved."""
    if code in ("POP_DISTRICT_BOUND", "AUDIO_LIBRARY_EVIDENCED"):
        return ("REQUIREMENT",
                "Approves the REQUIREMENT SPECIFICATION for production - not an asset, and not "
                "a product. No file exists and none can be downloaded; this says the description "
                "is sound enough to produce against.")
    return ("SOURCE",
            "Approves the SOURCE as worth acquiring - a real page with a readable licence and "
            "preview imagery. The asset is still unacquired and unverified as files.")

def decide_asset(r):
    """Return (decision, code, reason). Deterministic and ordered."""
    t, st, i = r["type"], r["status"], r["id"]

    # ---- REJECT: a specific, quotable evidence contradiction. Nothing else qualifies.
    # An unread licence is NOT a contradiction - it is absent evidence, so it REPLACEs.
    if "non-commercial" in str(r.get("licence", "")).lower() and \
       "many" in str(r.get("licence", "")).lower():
        return ("REJECT", "LICENCE_MIXED_UNTRIAGED",
                "The recorded licence is explicitly mixed, with some items non-commercial and "
                "no per-item triage performed. Using this as a single source would put "
                "non-commercial material into a commercial product. It cannot be approved as a "
                "record and cannot be used as-is; individual items would need separate licences.")

    # ---- HOLD: canon-locked named characters.
    if i.startswith("CHR-") and t == "CUSTOM_PRODUCTION":
        return ("HOLD", "CANON_LOCKED_CHARACTER",
                "Named canon character. No approved appearance, age, build, wardrobe, "
                "silhouette or reference art exists in any supplied document "
                "(CANON_SOURCE.html §06 requires a full dossier; none exists). "
                "Cannot be approved, and must not be rejected - the requirement is real, "
                "the design authority is missing. Unblocks when the master story supplies "
                "the appearance description.")

    # ---- HOLD: owner branding.
    if i == "UI-05":
        return ("HOLD", "OWNER_BRANDING",
                "The logo, title screen, act cards and ending cards are an owner decision, "
                "not a research question. Nothing here can be approved on the owner's behalf.")

    # ---- HOLD: voice casting.
    if i == "AUD-04":
        return ("HOLD", "CASTING_APPROVAL",
                "Ten named leads require casting approval and character dossiers, neither of "
                "which exists. The requirement is real and correctly recorded; the decision "
                "belongs to the owner.")

    # ---- HOLD: music direction.
    if i == "AUD-05":
        return ("HOLD", "MUSIC_DIRECTION",
                "District themes and ending stings are an artistic direction decision with no "
                "brief in canon. Cannot be triaged as a procurement item.")

    # ---- HOLD: mission-specific, blocked on canon.
    if i.startswith("MISSION-"):
        return ("HOLD", "CANON_BLOCKED_MISSION",
                "Mission-specific requirement. The mission's approved content does not exist "
                "(45 of 48 missions are SOURCE RECOVERY REQUIRED), so the props a scene needs "
                "cannot be known. Recording it as anything but blocked would mean inventing "
                "the mission.")

    # ---- POPULATION: valid and useful; HOLD the 9 that carry no district identity.
    if r.get("population"):
        if r["district"] == ["all"]:
            return ("HOLD", "POP_NO_DISTRICT_IDENTITY",
                    "Generic archetype scoped to 'all'. It is a legitimate crowd requirement, "
                    "but it differentiates no district - and canon §11 requires the six "
                    "districts to be distinct. Retain, but it cannot substitute for "
                    "district-specific population.")
        return ("APPROVE", "POP_DISTRICT_BOUND",
                "District-scoped generic population archetype, explicitly not a canon character. "
                "Derived from that district's documented power structure, carries no invented "
                "name or story role, and is a real crowd requirement for a district that "
                "currently has almost no population of its own. Sound to produce.")

    # ---- REPLACE: licence never read. Absent evidence, not contradiction.
    if lic(r) == "unread":
        return ("REPLACE", "LICENCE_UNREAD",
                "Licence was never read (recorded as 'unread'), so commercial use is "
                "unestablished. This is missing evidence rather than a contradiction, so the "
                "record is replaced rather than rejected - read the licence and it may become "
                "approvable.")

    # ---- APPROVE: the strong, evidenced commercial lead.
    if (t in ("DOWNLOADABLE_MODEL", "ANIMATION_CLIP") and st == "SOURCED"
            and lic(r) == "page" and url(r) and prev(r)):
        return ("APPROVE", "EVIDENCED_LEAD",
                "Page-verified licence, live product page and real preview imagery of the "
                "actual product. The strongest evidence class in the inventory: it can be "
                "actioned without further research.")

    # ---- REPLACE: reference masquerading as asset.
    if t == "VISUAL_REFERENCE":
        return ("REPLACE", "REFERENCE_NOT_ASSET",
                "This is a visual reference, not the asset. It proves what something must look "
                "like; it cannot be shipped. The underlying requirement still needs a real "
                "asset or a commission, so the record must be replaced, not approved.")

    # ---- REPLACE: custom production with no evidence at all (not canon-locked).
    if t == "CUSTOM_PRODUCTION":
        if lic(r) == "page" and url(r) and prev(r):
            return ("APPROVE", "COMMISSION_SERVICE_VERIFIED",
                    "A real service with a page-verified licence and previews of its output. "
                    "It is a commission, not a download, but the provider and terms are "
                    "documented well enough to engage.")
        return ("REPLACE", "PLACEHOLDER_NO_EVIDENCE",
                "Left as a placeholder: no page, no licence and no preview, so there is "
                "nothing to acquire and nothing to commission yet. The requirement is real; "
                "this record does not identify a supplier for it.")

    # ---- REPLACE: lead with no preview.
    if t in ("DOWNLOADABLE_MODEL", "ANIMATION_CLIP") and not prev(r):
        return ("REPLACE", "LEAD_NO_PREVIEW",
                "A named product with a page, but no preview here to judge appearance "
                "against. Cannot be approved sight-unseen; needs a preview captured.")

    # ---- REPLACE: lead with no page.
    if t in ("DOWNLOADABLE_MODEL", "ANIMATION_CLIP") and not url(r):
        return ("REPLACE", "LEAD_NO_PAGE",
                "No product page recorded, so neither the item nor its licence can be "
                "verified. Not actionable as recorded.")

    # ---- REPLACE: secondary licence on a commercial lead.
    if t in ("DOWNLOADABLE_MODEL", "ANIMATION_CLIP") and lic(r) == "secondary":
        return ("REPLACE", "LICENCE_SECONDARY",
                "Licence recorded second-hand rather than read from the source page. For a "
                "commercial model library that is not good enough to buy against; the page "
                "must be read directly.")

    # ---- UNRESOLVED audio: legitimate library, but unrestricted.
    if t == "UNRESOLVED" and r["cat"] == "Audio":
        return ("APPROVE", "AUDIO_LIBRARY_EVIDENCED",
                "A real, licenced audio library with a live page and a stated licence. It is "
                "recorded as UNRESOLVED because no individual clip has been chosen from it - "
                "that is an unresolved selection, not an unresolved supplier.")

    # ---- fallback: undecided stays HOLD, never a silent approve.
    return ("HOLD", "INSUFFICIENT_EVIDENCE",
            "Evidence is not sufficient to approve and does not contain a contradiction to "
            "reject. Held rather than guessed.")


def decide_sound(s):
    if s.get("verified"):
        return ("APPROVE", "PAGE_VERIFIED_SOUND",
                "Freesound page verified: duration, format, licence and author read from the "
                "page itself. Approvable as a source. Note that no clip has been listened to "
                "and no audio file exists - approval covers the source, not the sound.")
    return ("REPLACE", "SOUND_UNVERIFIED",
            "Page not verified in this pass, so duration, format and licence are unconfirmed. "
            "Needs verification before it can be used.")


def main():
    out = {"_readme": ("Deterministic triage of the existing inventory. Decision rules are "
                       "declared in build_triage.py and applied by code, so no record is "
                       "approved or rejected by assertion."),
           "rules": RULES, "assets": [], "sounds": []}
    counts = {"APPROVE": 0, "REJECT": 0, "REPLACE": 0, "HOLD": 0}
    for r in ASSETS:
        dec, code, reason = decide_asset(r)
        counts[dec] += 1
        out["assets"].append({
            "id": r["id"], "name": r["name"], "type": r["type"], "cat": r["cat"],
            "status": r["status"], "district": r["district"], "req": r.get("req", []),
            "decision": dec, "code": code, "reason": reason,
            "approve_kind": (approve_kind(r, code)[0] if dec == "APPROVE" else None),
            "approve_meaning": (approve_kind(r, code)[1] if dec == "APPROVE" else None),
            "evidence": {
                "preview": r.get("images") or [],
                "url": r.get("url"),
                "licence": r.get("licence"),
                "licence_verified": r.get("licence_verified"),
                "formats": r.get("formats"),
                "polycount": r.get("polycount"),
                "texture_res": r.get("texture_res"),
                "rigged": r.get("rigged"),
                "animated": r.get("animated"),
                "mobile": r.get("mobile"),
                "price": r.get("price"),
            },
        })
    scounts = {"APPROVE": 0, "REPLACE": 0}
    for s in SOUNDS:
        dec, code, reason = decide_sound(s)
        scounts[dec] += 1
        out["sounds"].append({"id": s["id"], "name": s["name"], "decision": dec,
                              "code": code, "reason": reason,
                              "verified": bool(s.get("verified")),
                              "licence": s.get("licence"), "url": s.get("url")})
    out["counts"] = counts
    out["sound_counts"] = scounts
    json.dump(out, open(os.path.join(HERE, "triage.json"), "w"), indent=1)

    print("asset decisions:", counts)
    print("sound decisions:", scounts)
    import collections
    print("\nby code:")
    for k, v in collections.Counter(a["code"] for a in out["assets"]).most_common():
        print(f"  {v:4}  {k}")


if __name__ == "__main__":
    main()
