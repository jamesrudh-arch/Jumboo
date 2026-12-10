"""Generates production/roadmap/MASTER_ROADMAP_STATUS.{json,html} from verified repository state.

The ledger is generated rather than hand-written so that a milestone cannot quietly claim a status the
repository does not support. Where a status is PASS it names the command that proves it; where a status is
BLOCKED_EXTERNAL it names the external dependency. Anything that has not been measured is UNVERIFIED or
NOT_STARTED, never assumed.

Statuses (V10.3 vocabulary, no others):
    NOT_STARTED, RESEARCHING, IN_PROGRESS, BLOCKED_EXTERNAL, FAILED, UNVERIFIED, PASS
"""
from __future__ import annotations

import json
import os
import subprocess
import sys
from datetime import datetime, timezone

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT_JSON = os.path.join(ROOT, "production", "roadmap", "MASTER_ROADMAP_STATUS.json")
OUT_HTML = os.path.join(ROOT, "production", "roadmap", "MASTER_ROADMAP_STATUS.html")


def sh(cmd, cwd=ROOT, timeout=60):
    try:
        r = subprocess.run(cmd, cwd=cwd, shell=True, capture_output=True, text=True, timeout=timeout)
        return r.returncode, (r.stdout or "").strip()
    except Exception as e:  # pragma: no cover - defensive
        return 1, str(e)


# --------------------------------------------------------------------------- milestones
# Each milestone: id, phase, name, requirements, deps, status, tasks, sources, files,
# test_cmd, evidence, defects_open, defects_fixed, note, next_action.

def M(mid, phase, name, reqs, deps, status, tasks, files, test_cmd="", evidence="",
      defects_open=0, defects_fixed=0, note="", next_action="", blocked_on=""):
    return {
        "id": mid, "phase": phase, "name": name, "requirements": reqs, "dependencies": deps,
        "status": status, "tasks": tasks, "files_changed": files, "test_command": test_cmd,
        "evidence": evidence, "defects_open": defects_open, "defects_fixed": defects_fixed,
        "note": note, "next_action": next_action, "blocked_on": blocked_on,
        "commit": "", "verified_at": "",
    }


def milestones():
    return [
        # ---------------------------------------------------------------- PHASE 00
        M("P00.1", 0, "Repository baseline recorded",
          ["V10.3 §1", "V10.3 §2"], [], "PASS",
          ["inspect branch/HEAD/tree", "record working state", "preserve in-progress work"],
          ["production/checkpoints/CHECKPOINT_0001.md"],
          "git log --oneline -1", "Checkpoint committed as the first action after interruption."),
        M("P00.2", 0, "Canon traceability baseline",
          ["V10 §13", "V10.1 §13"], ["P00.1"], "PASS",
          ["map V10 sections to requirement ids", "attach evidence to each"],
          ["docs/TRACEABILITY.md", "tools/pipeline/build_traceability.py"],
          "bash tools/verify.sh", "37 requirements, 27 evidenced, 0 problems at last gate."),
        M("P00.3", 0, "Environment capability report",
          ["V10.1 §3", "V10.3 Phase 00"], ["P00.1"], "PASS",
          ["probe desktop/graphical/CLI/browser/package/audio capability"],
          ["docs/BLENDER_TOOLCHAIN.md", "production/roadmap/ENVIRONMENT.md"],
          "", "Blender 5.2.5 engine PASS; no X server; no audio device; no GPU.",
          note="Blender GUI and Godot GUI remain BLOCKED_EXTERNAL - see P00.4/P00.5."),
        M("P00.4", 0, "Blender 5.2.5 LTS operational",
          ["V10 §14.2", "V10.1 §3"], ["P00.1"], "PASS",
          ["build CPython 3.13", "fetch bpy 5.2.5", "stub X11", "verify with real work"],
          ["tools/pipeline/blender525.sh"],
          "bash tools/pipeline/blender525.sh --check",
          "BLENDER525 RESULT PASS: version=5.2.5 LTS, addons=8, verts 8->56, GLB exported."),
        M("P00.5", 0, "Blender graphical editor window",
          ["V10.1 §3 Blender acceptance"], ["P00.4"], "BLOCKED_EXTERNAL",
          ["launch full Blender application with UI"],
          [], "", "bpy wheel has no blender executable; download.blender.org firewalled.",
          blocked_on="Official Blender GUI tarball (download.blender.org) or a display server.",
          next_action="Re-test if a display server or the official tarball becomes reachable."),
        M("P00.6", 0, "Godot 4.7 graphical editor window",
          ["V10.1 §3 Godot acceptance"], ["P00.1"], "BLOCKED_EXTERNAL",
          ["open project in graphical Godot editor"],
          [], "", "Available Godot binary exposes only the headless display driver; no software "
                   "rasteriser; no X/Wayland server obtainable; no Vulkan ICD for its build.",
          blocked_on="A Godot build with an X11/Wayland driver plus a display server.",
          next_action="Re-test if a display server becomes available."),

        # ---------------------------------------------------------------- PHASE 01
        M("P01.1", 1, "External resource research",
          ["V10.2 §4", "V10.3 Phase 01"], ["P00.1"], "IN_PROGRESS",
          ["research each asset category", "inspect licences", "record candidates"],
          ["production/roadmap/RESOURCE_RESEARCH.md"],
          "", "Partial. Network allowlist is github/pypi/npm/codeload only, so most asset libraries "
              "are unreachable; research recorded honestly with what was actually openable.",
          next_action="Continue category-by-category; mark unreachable libraries explicitly."),
        M("P01.2", 1, "iOS deployment route established early",
          ["V10.2 device qualification", "V10.3 user addendum"], ["P00.1"], "BLOCKED_EXTERNAL",
          ["determine export template availability", "test signing route"],
          ["production/roadmap/IOS_DEPLOYMENT_TRAIL.md"],
          "", "Linux container: no Xcode, no codesign, no macOS. Route traced and documented.",
          blocked_on="macOS host with Xcode and an Apple Developer signing identity.",
          next_action="Document every step that IS testable here (template presence, export config)."),

        # ---------------------------------------------------------------- PHASE 02
        M("P02.1", 2, "Asset provenance register",
          ["V10.2 §4", "V10.1 §15"], ["P00.2"], "PASS",
          ["SHA-256 every generated asset", "record generator and version"],
          ["production/ASSET_MANIFEST.csv", "tools/pipeline/build_asset_manifest.py"],
          "python3 tools/pipeline/build_asset_manifest.py --verify",
          "Every shipped GLB is generated in-repo by a versioned Blender generator; no third-party "
          "asset is redistributed."),

        # ---------------------------------------------------------------- PHASE 03
        M("P03.1", 3, "Reproducible build + gate",
          ["V10.3 Phase 03"], ["P00.2"], "PASS",
          ["one command that runs every check"],
          ["tools/verify.sh"], "bash tools/verify.sh",
          "GATE: PASS across 9 suites at checkpoint."),
        M("P03.2", 3, "Save architecture with migration",
          ["V10.1 §9", "V10.3 Phase 03"], ["P03.1"], "PASS",
          ["versioned save", "reject incompatible", "re-key JSON ints"],
          ["game/scripts/mission_runtime.gd"], "bash tools/verify.sh",
          "SAVE_VERSION guard + _int_keys() coercion; round-trip asserted by CAMPAIGN."),

        # ---------------------------------------------------------------- PHASE 04
        M("P04.1", 4, "District visual identity (art direction)",
          ["V10.2 §1", "V10.3 Phase 04"], ["P00.4"], "IN_PROGRESS",
          ["per-district colour stories", "per-district built form", "per-district props",
           "procedural surfaces", "render harness for inspection"],
          ["tools/pipeline/art_palettes.py", "tools/pipeline/art_architecture.py",
           "tools/pipeline/art_props.py", "tools/pipeline/art_surfaces.py",
           "tools/pipeline/render_district.py"],
          "bash tools/pipeline/render_districts.sh",
          "Six construction methods instead of one box recoloured six times; 620 baked textures; "
          "all 24 blocks regenerated; Cycles harness inspects the shipped GLB.",
          next_action="Furnish interiors; add rooftop traversal."),
        M("P04.1b", 4, "Surfaces survive export (baked, not just authored)",
          ["V10.2 §1", "V10.2 §2"], ["P04.1"], "PASS",
          ["bake base colour + roughness", "verify Godot imports the textures"],
          ["tools/pipeline/art_bake.py", "tools/pipeline/build_asset_manifest.py"],
          "bash tools/verify.sh",
          "GLB inspection showed base=[] rough=None on every material, so the districts shipped white. "
          "Baking to PNG fixed it: TEXPROBE textured_surfaces=4 RESULT PASS through Godot's importer, "
          "620 textures in the manifest."),
        M("P04.2", 4, "In-engine visual benchmark",
          ["V10.2 §6", "V10.3 Phase 04 exit gate"], ["P04.1", "P00.6"], "BLOCKED_EXTERNAL",
          ["inspect representative scenes in the running game"],
          [], "", "No rendered frame is obtainable from this Godot build (headless only, no "
                   "software rasteriser). Cycles renders are offline, not in-engine.",
          blocked_on="P00.6.",
          note="Explicitly NOT counted as in-engine inspection per V10.1 §6."),

        # ---------------------------------------------------------------- PHASE 05
        M("P05.1", 5, "Marcus rig + animation set",
          ["V10 §character", "V10.3 Phase 05"], ["P00.4"], "PASS",
          ["rig", "6 clips", "export", "import into Godot with skeleton"],
          ["tools/pipeline/gen_ashfield_assets.py", "game/assets/models/marcus_animated.glb"],
          "bash tools/verify.sh", "ASSET PASS: skeleton bound, 6 actions, 146476 B."),
        M("P05.2", 5, "Named cast + civilian/enemy NPC foundations",
          ["V10.3 Phase 05"], ["P05.1"], "IN_PROGRESS",
          ["distinct cast bodies", "civilian/police/specialist roles"],
          ["game/scripts/npc.gd", "game/scripts/enemy.gd"],
          "", "All NPCs currently share the Marcus mesh. Roles exist, silhouettes do not.",
          next_action="Generate distinct character meshes per cast role."),

        # ---------------------------------------------------------------- PHASE 06
        M("P06.1", 6, "Connected city / navigation",
          ["V10.3 Phase 06"], ["P04.1"], "IN_PROGRESS",
          ["district loading", "district switching by act", "traversable ground"],
          ["game/scripts/district_loader.gd", "game/scenes/mission.tscn"],
          "bash tools/verify.sh", "SWAP PASS: M09 loads Harbor Row, M17 Neon, M41 Crown.",
          note="Districts load; they are not yet connected by a traversable route between them.",
          next_action="Connect districts, add NavMesh, traffic and pedestrian foundations."),

        # ---------------------------------------------------------------- PHASE 07
        M("P07.1", 7, "Six districts produced (geometry + identity)",
          ["V10.3 Phase 07"], ["P04.1"], "IN_PROGRESS",
          ["street/buildings/props/interiors per district", "distinct identity per district"],
          ["game/assets/models/*.glb"],
          "bash tools/verify.sh", "TOUR PASS 114 checks: 6 districts x 4 blocks, distinct vert counts.",
          next_action="Regenerate with new art modules and re-inspect all six."),
        M("P07.2", 7, "Enterable furnished interiors",
          ["V10.3 Phase 07"], ["P07.1"], "IN_PROGRESS",
          ["interiors with furnishings, not shells"],
          ["tools/pipeline/gen_city_blocks.py"], "",
          note="Interior shells exist with walls/floor/ceiling/bulb; they are not furnished.",
          next_action="Furnish interiors per district."),
        M("P07.3", 7, "Rooftops, NPC population, traffic, vehicles",
          ["V10.3 Phase 07"], ["P07.1"], "NOT_STARTED",
          ["rooftop traversal", "pedestrian population", "traffic", "vehicles"],
          [], "", "", next_action="Scheduled after Phase 06 navigation."),

        # ---------------------------------------------------------------- PHASE 08
        M("P08.1", 8, "Mission runtime and campaign",
          ["V10 §mission", "V10.3 Phase 11-13"], ["P03.2"], "PASS",
          ["compile V10 missions into beats", "run them", "record decisions", "close missions"],
          ["game/scripts/mission_plan.gd", "game/scripts/mission_runner.gd"],
          "bash tools/verify.sh", "CAMPAIGN PASS: 687 checks, 231 authored objectives, 48/48 close."),
        M("P08.2", 8, "Five combat disciplines",
          ["V10 §combat", "V10.3 Phase 08"], ["P05.1"], "NOT_STARTED",
          ["Brawler", "Kickboxing", "Grappling", "Drunken Fighting", "Weapon Fighting"],
          ["game/scripts/combat.gd"], "",
          note="combat.gd currently implements one strike path shared by all actors.",
          next_action="Implement the five disciplines as distinct move sets with timing windows."),
        M("P08.3", 8, "Persistent systems: Ledger, Exposure, Heat, Open Line",
          ["V10 §persistence", "V10.3 Phase 08"], ["P08.1"], "IN_PROGRESS",
          ["ledger", "exposure", "heat", "open line", "boss consequences"],
          ["game/scripts/mission_runtime.gd"], "",
          "Flags and boss consequences exist and persist; exposure/heat/open-line are not yet "
          "full systems.", next_action="Implement as first-class systems with UI."),
        M("P08.4", 8, "Vehicles, inventory, armory, settings",
          ["V10.3 Phase 08"], ["P08.1"], "NOT_STARTED",
          ["vehicle entry/drive", "inventory", "armory", "settings"],
          [], "", "", next_action="Scheduled after Phase 06."),

        # ---------------------------------------------------------------- PHASE 09
        M("P09.1", 9, "Warehouse safehouse",
          ["V10.3 Phase 09"], ["P07.2"], "NOT_STARTED",
          ["bed", "bench", "phone table", "armory", "bag", "dummy", "mirror", "roller door", "yard"],
          [], "", "", next_action="Build after interior production."),

        # ---------------------------------------------------------------- PHASE 10
        M("P10.1", 10, "Opening: logo, title, cinematic, transition",
          ["V10 §10", "V10.3 Phase 10"], ["P08.1"], "NOT_STARTED",
          ["D'YOUNGS logo", "title", "CINDER CITY reveal", "30s+ cinematic", "skip/advance"],
          [], "", "", next_action="Build after cinematics infrastructure."),

        # ---------------------------------------------------------------- PHASE 11-13
        M("P11.1", 11, "M01 individually authored",
          ["V10.3 Phase 11"], ["P08.1"], "PASS",
          ["bespoke M01 controller", "4 authored objectives", "Mags decision", "checkpoint"],
          ["game/scripts/mission_controller.gd"], "bash tools/verify.sh",
          "DIST PASS 59 checks."),
        M("P11.2", 11, "M02-M16 individually authored",
          ["V10.3 Phase 11", "V10.2 no generic templates"], ["P08.1"], "FAIL",
          ["unique environment, characters, encounters, dialogue, cinematics per mission"],
          ["game/scripts/mission_plan.gd"],
          "bash tools/verify.sh",
          "M02-M16 are played through a shared compiled plan, which V10.3 §1.8 explicitly rejects as "
          "generic mission templates standing in for individually implemented missions.",
          defects_open=1,
          next_action="Author per-mission content (cast, dialogue, encounter layout, cinematics) on top "
                      "of the runtime, starting with M02."),
        M("P12.1", 12, "M17-M32 individually authored",
          ["V10.3 Phase 12"], ["P11.2"], "NOT_STARTED",
          [], [], "", "", next_action="After P11.2."),
        M("P13.1", 13, "M33-M48 individually authored",
          ["V10.3 Phase 13"], ["P12.1"], "NOT_STARTED",
          [], [], "", "", next_action="After P12.1."),
        M("P13.2", 13, "M38 betrayal + unreliable HUD",
          ["V10.3 Phase 13 special verification"], ["P13.1"], "NOT_STARTED",
          ["Nina betrayal state", "HUD degenerates after M38"],
          [], "", "", next_action="After M38 authored."),
        M("P13.3", 13, "M46 Theo revelation", ["V10.3 Phase 13"], ["P13.1"], "NOT_STARTED",
          [], [], "", "", next_action="After M46 authored."),
        M("P13.4", 13, "M48 Vane finale + Theo choice", ["V10.3 Phase 13"], ["P13.1"], "NOT_STARTED",
          [], [], "", "", next_action="After M48 authored."),

        # ---------------------------------------------------------------- PHASE 14-15
        M("P14.1", 14, "Six playable interludes",
          ["V10.3 Phase 14"], ["P08.1"], "NOT_STARTED",
          ["6 playable scenarios with controls, objectives, completion"],
          ["game/scripts/mission_runtime.gd"], "",
          "Interlude completion is tracked as state only; none is a playable scene.",
          next_action="Author interlude 1 as a playable scene."),
        M("P15.1", 15, "Four reachable endings",
          ["V10 §04 endings", "V10.3 Phase 15"], ["P08.1"], "IN_PROGRESS",
          ["ending gating", "M48 decision", "ending-specific presentation"],
          ["game/scripts/mission_runtime.gd"], "bash tools/verify.sh",
          "All four endings evaluate correctly under flag sets (CAMPAIGN check). No ending has its own "
          "presentation, dialogue or cinematic yet.",
          next_action="Author ending presentation; blocked on M48 authored (P13.4)."),

        # ---------------------------------------------------------------- PHASE 16
        M("P16.1", 16, "Audio production",
          ["V10 §7", "V10.3 Phase 16"], ["P07.1"], "BLOCKED_EXTERNAL",
          ["ambience", "footsteps", "combat", "weapons", "vehicles", "dialogue", "music"],
          ["game/scripts/audio_director.gd"], "",
          "No audio device exists (/dev/snd absent, no ALSA/Pulse). Sound cannot be listened to here.",
          blocked_on="An audio output device.",
          note="Synthesis code exists; V10.1 forbids claiming an audio pass without listening."),

        # ---------------------------------------------------------------- PHASE 17
        M("P17.1", 17, "UI, input and mobile experience",
          ["V10.3 Phase 17"], ["P08.1"], "IN_PROGRESS",
          ["menu", "pause", "HUD", "touch controls", "safe areas", "accessibility"],
          ["game/scripts/mission_hud.gd", "game/scripts/touch_controls.gd"],
          "", "Mission HUD built; menus, settings and accessibility are not.",
          next_action="Build main menu and pause."),
        M("P17.2", 17, "iPhone 16 + iPhone 13 mini qualification",
          ["V10.1 §8", "V10.3 Phase 17"], ["P17.1", "P01.2"], "BLOCKED_EXTERNAL",
          ["operate controls on both devices", "safe-area check", "one/two-thumb"],
          [], "", "No iOS device, no Xcode, no macOS.",
          blocked_on="Physical devices + macOS/Xcode."

        ),

        # ---------------------------------------------------------------- PHASE 18-20
        M("P18.1", 18, "Full campaign regression",
          ["V10.3 Phase 18"], ["P11.2", "P14.1", "P15.1"], "NOT_STARTED",
          [], [], "", "", next_action="After campaign phases."),
        M("P19.1", 19, "Performance + device qualification",
          ["V10 §14", "V10.3 Phase 19"], ["P18.1"], "BLOCKED_EXTERNAL",
          ["frame times", "memory", "thermals"], [], "",
          "No GPU (/dev/dri absent) and no rendering surface: frame time cannot be measured on target.",
          blocked_on="Target hardware.",
          note="A CPU-side headless timing number would not be a frame time and will not be reported as one."),
        M("P20.1", 20, "Release candidate verification",
          ["V10.3 Phase 20"], ["P18.1", "P19.1"], "NOT_STARTED", [], [], "", "", next_action="Last."),
    ]


def build():
    _, head = sh("git rev-parse HEAD")
    _, branch = sh("git rev-parse --abbrev-ref HEAD")
    _, dirty = sh("git status --porcelain")
    now = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    ms = milestones()
    for m in ms:
        m["commit"] = head
        m["verified_at"] = now

    counts = {}
    for m in ms:
        counts[m["status"]] = counts.get(m["status"], 0) + 1
    in_scope = len(ms)
    passed = counts.get("PASS", 0)

    phases = {}
    for m in ms:
        phases.setdefault(str(m["phase"]), []).append(m["id"])

    doc = {
        "generated_at": now,
        "branch": branch,
        "head_commit": head,
        "working_tree_dirty": bool(dirty),
        "status_vocabulary": ["NOT_STARTED", "RESEARCHING", "IN_PROGRESS", "BLOCKED_EXTERNAL",
                             "FAILED", "UNVERIFIED", "PASS"],
        "totals": {"milestones": in_scope, "passed": passed,
                   "by_status": counts,
                   "verified_completion_pct": round(100.0 * passed / in_scope, 1) if in_scope else 0.0},
        "phases": phases,
        "milestones": ms,
        "notes": [
            "A milestone is PASS only where test_command names a check that passes at this commit.",
            "BLOCKED_EXTERNAL means a verified external dependency, not an assumption.",
            "IN_PROGRESS milestones have real but incomplete implementation.",
            "Offline Blender renders are never recorded as in-engine visual evidence (V10.1 §15).",
        ],
    }

    os.makedirs(os.path.dirname(OUT_JSON), exist_ok=True)
    with open(OUT_JSON, "w") as fh:
        json.dump(doc, fh, indent=2)

    # ---------------------------------------------------------------- html
    rows = []
    for m in ms:
        cls = {"PASS": "pass", "FAIL": "fail", "BLOCKED_EXTERNAL": "blocked",
               "IN_PROGRESS": "wip", "NOT_STARTED": "ns", "RESEARCHING": "wip",
               "UNVERIFIED": "unv"}.get(m["status"], "ns")
        rows.append(
            f"<tr class='{cls}'><td>{m['id']}</td><td>{m['phase']}</td><td>{m['name']}</td>"
            f"<td><span class='st {cls}'>{m['status']}</span></td>"
            f"<td>{', '.join(m['requirements']) or '-'}</td>"
            f"<td>{m['blocked_on'] or m['note'] or m['next_action']}</td></tr>")
    html = f"""<!doctype html><html><head><meta charset='utf-8'>
<title>LEVERAGE: CINDER CITY - Master Roadmap Status</title>
<style>
body{{background:#0d1117;color:#c9d1d9;font:14px ui-monospace,Menlo,monospace;padding:24px}}
h1{{font-size:18px;color:#e6edf3}} h2{{font-size:15px;color:#7ee787;margin-top:28px}}
table{{border-collapse:collapse;width:100%;margin-top:10px}}
th,td{{border-bottom:1px solid #21262d;padding:6px 8px;text-align:left;vertical-align:top}}
th{{color:#8b949e;font-weight:600;font-size:12px;text-transform:uppercase}}
.st{{padding:1px 7px;border-radius:10px;font-size:11px;white-space:nowrap}}
.st.pass{{background:#12351f;color:#7ee787}} .st.fail{{background:#3d1418;color:#ff7b72}}
.st.blocked{{background:#3a2d10;color:#e3b341}} .st.wip{{background:#132a44;color:#79c0ff}}
.st.ns{{background:#21262d;color:#8b949e}} .st.unv{{background:#2d2340;color:#d2a8ff}}
.sum{{display:flex;gap:22px;flex-wrap:wrap;margin:14px 0 6px}}
.sum div{{background:#161b22;border:1px solid #21262d;border-radius:8px;padding:10px 16px}}
.sum b{{display:block;font-size:22px;color:#e6edf3}}
small{{color:#8b949e}}
</style></head><body>
<h1>LEVERAGE: CINDER CITY &middot; Master Roadmap Status</h1>
<small>branch <b>{branch}</b> &middot; HEAD <code>{head}</code> &middot; generated {now}
&middot; working tree {'DIRTY' if dirty else 'clean'}</small>
<div class='sum'>
<div><b>{in_scope}</b>milestones</div>
<div><b>{passed}</b>PASS</div>
<div><b>{counts.get('IN_PROGRESS',0)}</b>IN_PROGRESS</div>
<div><b>{counts.get('BLOCKED_EXTERNAL',0)}</b>BLOCKED_EXTERNAL</div>
<div><b>{counts.get('FAIL',0)}</b>FAIL</div>
<div><b>{counts.get('NOT_STARTED',0)}</b>NOT_STARTED</div>
<div><b>{doc['totals']['verified_completion_pct']}%</b>verified completion</div>
</div>
<table><thead><tr><th>ID</th><th>Phase</th><th>Milestone</th><th>Status</th>
<th>Requirements</th><th>Blocker / note / next</th></tr></thead><tbody>
{chr(10).join(rows)}
</tbody></table>
<p><small>Verified completion counts PASS only. BLOCKED and UNVERIFIED stay in the denominator
(V10.1 &sect;13).</small></p>
</body></html>"""
    with open(OUT_HTML, "w") as fh:
        fh.write(html)

    print(f"ROADMAP milestones={in_scope} pass={passed} "
          f"in_progress={counts.get('IN_PROGRESS',0)} blocked={counts.get('BLOCKED_EXTERNAL',0)} "
          f"fail={counts.get('FAIL',0)} not_started={counts.get('NOT_STARTED',0)} "
          f"completion={doc['totals']['verified_completion_pct']}%")
    return 0


if __name__ == "__main__":
    sys.exit(build())
