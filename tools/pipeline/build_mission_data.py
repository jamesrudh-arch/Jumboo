#!/usr/bin/env python3
"""Extract the full narrative and mission register from V10, the binding specification.

NARRATIVE AUTHORITY (corrected). V10's section 02 contains all 48 mission dossiers in full: premise,
playable sequence, objectives, player decision, persistent consequence, cast and location, gameplay
requirements, production asset needs, a voice line and a duration baseline. `CANON_SOURCE.html` fixes the
structural spine (six districts, six power figures, the betrayal, the revelation, the finale) but does not
carry the completed detail for all 48 missions, so it is used for identity and continuity, not as the
mission source of record.

Nothing here is typed by hand. Every field is parsed verbatim out of the V10 document, so the register
cannot drift from the specification and no mission is invented, summarised or left as a placeholder.

    python3 tools/pipeline/build_mission_data.py            # write game/data/missions.json
    python3 tools/pipeline/build_mission_data.py --check    # verify the file matches V10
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
V10 = (ROOT / "story/STORY_VAULT/inputs/"
       "LEVERAGE_CINDER_CITY_ARENA_ALL_IN_ONE_MASTER_DIRECTIVE_V10_IMPLEMENTATION_ENCYCLOPEDIA.html")
OUT = ROOT / "game/data/missions.json"

# Pinned so the extractor refuses to run against a substituted document.
V10_SHA256 = "86c93cfbfd40d5e613d8410c5e15d7d0cda5d19c97d4bbf6a292645074fd785f"

# Field labels used inside every dossier, in the order they appear.
FIELDS = [
    ("sequence", "Playable sequence and objectives"),
    ("decision", "Player decision / leverage"),
    ("consequence", "Persistent consequence and continuity"),
    ("cast_location", "Characters and location"),
    ("gameplay", "Gameplay and set-piece requirements"),
    ("assets", "Production asset requirements"),
]


def plain_lines() -> list[str]:
    raw = V10.read_bytes()
    got = hashlib.sha256(raw).hexdigest()
    if got != V10_SHA256:
        raise SystemExit(f"REFUSING: V10 hash is {got}, expected {V10_SHA256}")
    s = raw.decode("utf-8", errors="replace")
    s = re.sub(r"<(script|style)[^>]*>.*?</\1>", " ", s, flags=re.S | re.I)
    s = re.sub(r"<[^>]+>", "\n", s)
    s = html.unescape(s)
    return [re.sub(r"\s+", " ", ln).strip() for ln in s.split("\n") if ln.strip()]


def section(lines: list[str], start_marker: str, end_marker: str) -> list[str]:
    a = next(i for i, l in enumerate(lines) if l.startswith(start_marker))
    b = next(i for i, l in enumerate(lines) if i > a and l.startswith(end_marker))
    return lines[a:b]


def parse_missions(lines: list[str]) -> list[dict]:
    seg = section(lines, "02 · Complete 48-mission canon", "03 · Six playable interludes")
    starts = [(i, l) for i, l in enumerate(seg) if re.fullmatch(r"MISSION \d{2}", l)]
    out = []
    for k, (i, marker) in enumerate(starts):
        end = starts[k + 1][0] if k + 1 < len(starts) else len(seg)
        block = seg[i:end]
        num = int(marker.split()[1])
        if len(block) < 4:
            raise SystemExit(f"REFUSING: MISSION {num:02d} block is truncated")
        location = block[1]
        title = block[2]
        # premise = everything between the title and the first field label
        first_field = next((j for j, l in enumerate(block) if l == FIELDS[0][1]), None)
        if first_field is None:
            raise SystemExit(f"REFUSING: MISSION {num:02d} has no 'Playable sequence' field")
        premise = " ".join(block[3:first_field]).strip()
        rec = {"number": num, "title": title, "location": location, "premise": premise}
        # each labelled field runs to the next label (or the quote/duration)
        for f, label in FIELDS:
            j = next((x for x, l in enumerate(block) if l == label), None)
            if j is None:
                raise SystemExit(f"REFUSING: MISSION {num:02d} missing field '{label}'")
            nxt = None
            for x in range(j + 1, len(block)):
                if block[x] in [lab for _, lab in FIELDS]:
                    nxt = x
                    break
            if nxt is None:
                # tail: stop before the voice line / design duration
                nxt2 = next((x for x in range(j + 1, len(block))
                             if x > j and (block[x].startswith("Design duration") or
                                           re.match(r"^[A-Z][A-Za-z .'’\-]+:\s*[“\"]", block[x]))), None)
                if nxt2 is None:
                    for x in range(j + 1, len(block)):
                        if block[x].startswith("Design duration"):
                            nxt2 = x
                            break
                nxt = nxt2 if nxt2 is not None else len(block)
            rec[f] = " ".join(block[j + 1:nxt]).strip()
        # voice line (a NAME: “line” form) and duration baseline
        quote = next((l for l in block if re.match(r"^[A-Z][A-Za-z .'’\-]+:\s*[“\"]", l)), None)
        rec["voice_line"] = quote
        # The duration note is split across two lines by the document's own line breaks:
        #   "Design duration:"  then  "8-10 minutes minimum baseline ... No mission duration cap."
        dur = None
        for x, ln in enumerate(block):
            if ln.startswith("Design duration:"):
                inline = ln[len("Design duration:"):].strip()
                nxt = block[x + 1].strip() if x + 1 < len(block) else ""
                dur = (inline + " " + nxt).strip() if nxt and not SUB_FIELD.match(nxt) else inline
                break
        rec["duration_baseline"] = dur or None
        # a dossier is only accepted if every required field carries real text
        for f, label in FIELDS:
            if not rec.get(f):
                raise SystemExit(f"REFUSING: MISSION {num:02d} field '{label}' is empty")
        out.append(rec)
    if len(out) != 48:
        raise SystemExit(f"REFUSING: parsed {len(out)} missions, V10 specifies 48")
    if [r["number"] for r in out] != list(range(1, 49)):
        raise SystemExit("REFUSING: mission numbering is not 1..48 in order")
    return out


# Interlude entries are headed `I1 · After Mission 8 · Ashfield`, then a title line, then labelled
# sub-fields. Endings have no numbering at all - their names are the headings.
INTERLUDE_HEAD = re.compile(r"^I(\d+)\s*·\s*After Mission (\d+)\s*·\s*(.+)$")
ENDING_NAMES = ["Clean Hands", "Iron Hand", "Burn It Down", "Debt Paid · Hidden"]
SUB_FIELD = re.compile(r"^(Purpose|Playable cast|Mechanics|Choice and consequence):$")


def _subfields(block: list[str]) -> dict:
    """Split a labelled sub-block (Purpose: / Playable cast: / ...) into a dict."""
    out, cur = {}, None
    for ln in block:
        m = SUB_FIELD.match(ln)
        if m:
            cur = m.group(1)
            out[cur] = []
        elif cur is not None:
            out[cur].append(ln)
    return {k: " ".join(v).strip() for k, v in out.items()}


def parse_interludes(lines: list[str]) -> list[dict]:
    seg = section(lines, "03 · Six playable interludes", "04 · Four endings")
    heads = [(i, INTERLUDE_HEAD.match(l)) for i, l in enumerate(seg) if INTERLUDE_HEAD.match(l)]
    if len(heads) != 6:
        raise SystemExit(f"REFUSING: found {len(heads)} interludes, V10 specifies 6")
    out = []
    for k, (i, m) in enumerate(heads):
        end = heads[k + 1][0] if k + 1 < len(heads) else len(seg)
        block = [x for x in seg[i + 1:end] if x]
        if len(block) < 3:
            raise SystemExit(f"REFUSING: interlude I{m.group(1)} is truncated")
        rec = {"id": f"I{m.group(1)}", "index": int(m.group(1)),
               "after_mission": int(m.group(2)), "district": m.group(3).strip(),
               "title": block[0], "premise": block[1]}
        rec.update({k2.lower().replace(" ", "_"): v for k2, v in _subfields(block[2:]).items()})
        for req in ("purpose", "playable_cast", "mechanics", "choice_and_consequence"):
            if not rec.get(req):
                raise SystemExit(f"REFUSING: interlude {rec['id']} missing '{req}'")
        out.append(rec)
    return out


def parse_endings(lines: list[str]) -> list[dict]:
    seg = section(lines, "04 · Four endings", "05 · Signature systems")
    idx = {}
    for name in ENDING_NAMES:
        if name not in seg:
            raise SystemExit(f"REFUSING: ending '{name}' is absent from V10")
        idx[name] = seg.index(name)
    order = sorted(idx, key=lambda n: idx[n])
    out = []
    for k, name in enumerate(order):
        i = idx[name]
        end = idx[order[k + 1]] if k + 1 < len(order) else len(seg)
        block = [x for x in seg[i + 1:end] if x]
        body = []
        for ln in block:
            if ln.startswith("Ending conditions must be implemented"):
                break
            body.append(ln)
        out.append({"index": k + 1, "name": name, "body": " ".join(body).strip()})
    if len(out) != 4:
        raise SystemExit(f"REFUSING: found {len(out)} endings, V10 specifies 4")
    return out


def derive() -> dict:
    lines = plain_lines()
    missions = parse_missions(lines)
    return {
        "_generated_by": "tools/pipeline/build_mission_data.py",
        "_narrative_source": V10.name,
        "_narrative_sha256": V10_SHA256,
        "_note": ("Parsed verbatim from V10, the binding narrative specification. Do not hand-edit; "
                  "regenerate instead."),
        "missions": missions,
        "interludes": parse_interludes(lines),
        "endings": parse_endings(lines),
        "counts": {"missions": len(missions),
                   "interludes": len(parse_interludes(lines)),
                   "endings": len(parse_endings(lines))},
    }


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args(argv[1:])
    data = derive()
    body = json.dumps(data, indent=2, ensure_ascii=False) + "\n"
    if args.check:
        if not OUT.exists():
            print(f"MISSIONDATA FAIL {OUT} missing")
            return 1
        if OUT.read_text() != body:
            print("MISSIONDATA FAIL game/data/missions.json drifted from V10; regenerate")
            return 1
        c = data["counts"]
        print(f"MISSIONDATA PASS missions={c['missions']} interludes={c['interludes']} "
              f"endings={c['endings']}")
        return 0
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(body)
    c = data["counts"]
    print(f"MISSIONDATA wrote {OUT.relative_to(ROOT)}  missions={c['missions']} "
          f"interludes={c['interludes']} endings={c['endings']} "
          f"sha256={hashlib.sha256(body.encode()).hexdigest()[:16]}")
    for m in data["missions"][:3]:
        print(f"   M{m['number']:02d} {m['title']:34s} | {m['location'][:44]}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
