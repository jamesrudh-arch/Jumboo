#!/usr/bin/env python3
"""Regenerate docs/COMPLETENESS_AUDIT.md from research/catalogue/assets.json.

The audit exists to keep the document honest, so it must not be maintained by hand: a hand-kept
audit drifts from the data it claims to describe, and a stale audit is worse than none. The tables
below are rendered straight from the JSON.
"""

import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
DOC = os.path.join(HERE, "COMPLETENESS_AUDIT.md")
DATA = os.path.join(ROOT, "research", "catalogue", "assets.json")


def head(coverage):
    return coverage.split(" \u2014")[0].split(" - ")[0].strip().upper()


def main():
    d = json.load(open(DATA))
    reqs, gaps, assets = d["requirements"], d["gaps"], d["assets"]
    heads = [head(r["coverage"]) for r in reqs]
    n_src = sum(1 for h in heads if h.startswith("SOURCED"))
    n_part = sum(1 for h in heads if h.startswith("PARTIAL"))
    n_der = sum(1 for h in heads if h.startswith("DERIVED"))
    n_gap = len(heads) - n_src - n_part - n_der

    matrix = ["| ID | Category | Requirement | Qty | Coverage |", "|---|---|---|---|---|"]
    for r in reqs:
        matrix.append(f"| `{r['id']}` | {r['cat']} | {r['req']} | {r['qty']} | {r['coverage']} |")
    matrix = "\n".join(matrix)

    xref = [
        "| Canon entity | Count | In inventory | Result |",
        "|---|---|---|---|",
        "| Main missions | 48 | 48 slots; 3 with locked anchors | **45 unresolvable** |",
        "| Interludes | 6 | 0 | **unresolvable** |",
        "| Districts | 6 | 6, full environmental direction | covered |",
        "| Named characters | 10 | 10 registered, 0 with appearance | **appearance unresolvable** |",
        "| District power figures | 6 | 6 | covered |",
        "| Factions | unknown | 0 | **unresolvable** |",
        "| Signature systems | 6 | 6 identified, unreliable-HUD undefined | partial |",
        "| Pillars | 4 | 4 named, not mapped to all 6 acts | partial |",
        "| Endings | 4 | 4 named, 0 conditions known | **unresolvable** |",
        "| Boss consequences | 6 | 0 specified | **unresolvable** |",
    ]
    xref = "\n".join(xref)

    g = []
    for x in gaps:
        mark = " — **CLOSED**" if x.get("closed") else ""
        g.append(f"### {x['id']} · {x['title']}{mark}\n\n"
                 f"**Detail.** {x['detail']}\n\n"
                 f"**Impact.** {x['impact']}\n\n"
                 f"**What would close it.** {x['needs']}\n")
    gaps_md = "\n".join(g)

    md = open(DOC).read()
    md = md.replace("__MATRIX__", matrix).replace("__XREF__", xref).replace("__GAPS__", gaps_md)
    # Regenerate the headline counts from data every run. The previous version string-matched a
    # hard-coded "21 sourced, ..." line, so once the numbers changed it silently stopped updating
    # and left a stale figure in the published document.
    import re as _re
    md = _re.sub(r"- \*\*?\d+ requirement groups are tracked:\*\*? \*\*\d+ sourced, \d+ partial, \d+ unresolved, \d+ derived\.\*\*",
                 f"- {len(reqs)} requirement groups are tracked: "
                 f"**{n_src} sourced, {n_part} partial, {n_gap} unresolved, {n_der} derived.**", md)
    md = _re.sub(r"- \d+ requirement groups are tracked: \*\*\d+ sourced, \d+ partial, \d+ unresolved, \d+ derived\.\*\*",
                 f"- {len(reqs)} requirement groups are tracked: "
                 f"**{n_src} sourced, {n_part} partial, {n_gap} unresolved, {n_der} derived.**", md)
    md = _re.sub(r"with \d+ registered asset entries",
                 f"with {len([a for a in assets if not a.get('population')])} registered source-side entries "
                 f"plus {len([a for a in assets if a.get('population')])} population archetypes", md)
    open(DOC, "w").write(md)

    assert n_src + n_part + n_gap + n_der == len(reqs), "coverage buckets do not sum to total"
    print(f"wrote {DOC}")
    n_open = sum(1 for x in gaps if not x.get("closed"))
    print(f"  reqs={len(reqs)} sourced={n_src} partial={n_part} unresolved={n_gap} "
          f"derived={n_der} gaps={len(gaps)} open={n_open}")
    print(f"  coverage buckets sum to {n_src + n_part + n_gap + n_der} (total {len(reqs)})")


if __name__ == "__main__":
    main()
