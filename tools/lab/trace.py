#!/usr/bin/env python3
"""LEVERAGE requirements traceability.

Every requirement the project has ever committed to, one row each, with a status that has to be
backed by something the repository can show. The point is that a claim cannot exist without an
implementation reference and a piece of evidence.

    python3 tools/lab/trace.py                 # coverage report
    python3 tools/lab/trace.py --json          # machine readable
    python3 tools/lab/trace.py --verify        # check every declared evidence file exists
    python3 tools/lab/trace.py --gaps          # only what is not done

Statuses, in order of strength:

  VERIFIED     implemented, and something executed here produces the evidence
  IMPLEMENTED  code exists and is exercised, but no automated evidence in this environment
  PARTIAL      some of it exists; the row says which part
  SPEC     declared in canon/design, nothing built
  BLOCKED      blocked by a cause. The cause must be listed and its id must exist in the register.
  REJECTED     explicitly decided against; the decision must be quoted

`evidence` entries are paths, test names, or engine output strings. `--verify` confirms paths exist
and that every BLOCKED row points at a real blocker id in docs/BLOCKER_REGISTER.md.
"""

import argparse
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

# (id, area, requirement, status, implementation, evidence, notes)
REQUIREMENTS = [
    # ---------------- world ----------------
    ("W-01", "world", "Cinder City with six named districts",
     "VERIFIED", "game/world/world.gd + city.gd, wired into main.tscn",
     ["game/world/world.gd", "game/world/city.gd", "game/tests/world_test.gd",
      "tools/lab/world_check.sh"],
     "All six districts load in the shipped main scene (WORLDTEST 28/28), the player walks to all "
     "six entrances under real collision, and the 25 existing mission tests still pass. Geometry "
     "remains grey-box primitives: this verifies an integrated world, NOT finished art. No "
     "streaming, no LOD, no NavMesh."),
    ("W-02", "world", "Hearthline — residential: walk-up apartments, family businesses, elevated rail",
     "PARTIAL", "game/world/city.gd::_build_residential",
     ["game/world/city.gd", "game/world/city_test.gd"], "walk-ups, family shopfronts with awnings, elevated rail deck on piers. Grey-box primitives only; no art pass, no interiors, no NPCs, no missions in this district."),
    ("W-03", "world", "Glassward — commercial: bank concourse, civic offices, corporate atrium",
     "PARTIAL", "game/world/city.gd::_build_commercial",
     ["game/world/city.gd", "game/world/city_test.gd"], "4 towers, civic concourse, 9-column colonnade, atrium dome. Grey-box primitives only; no art pass, no interiors, no NPCs, no missions in this district."),
    ("W-04", "world", "Violet Mile — nightlife: music venues, service lanes, licensed security",
     "PARTIAL", "game/world/city.gd::_build_nightlife",
     ["game/world/city.gd", "game/world/city_test.gd"], "5 venues with emissive neon fascia, service lane, dumpsters, security kiosk. Grey-box primitives only; no art pass, no interiors, no NPCs, no missions in this district."),
    ("W-05", "world", "Foundry Reach — industrial: repair yards, workshops, power distribution",
     "PARTIAL", "game/world/city.gd::_build_industrial",
     ["game/world/city.gd", "game/world/city_test.gd"], "3 sawtooth workshops, pylon array, transformer yard, fence line. Grey-box primitives only; no art pass, no interiors, no NPCs, no missions in this district."),
    ("W-06", "world", "Low Cross — criminal territory: contested public market",
     "PARTIAL", "game/world/city.gd::_build_low_cross",
     ["game/world/city.gd", "game/world/city_test.gd"], "12 small units, paved market square, 6 stalls with canopies. Grey-box primitives only; no art pass, no interiors, no NPCs, no missions in this district."),
    ("W-07", "world", "Breakwater — docks: container lanes, customs, ferry, warehouses",
     "PARTIAL", "game/world/city.gd::_build_docks",
     ["game/world/city.gd", "game/world/city_test.gd"], "container lanes (27 boxes), quay wall, water plane, customs, ferry terminal+pier. Grey-box primitives only; no art pass, no interiors, no NPCs, no missions in this district."),
    ("W-08", "world", "Warehouse must exist in the game",
     "VERIFIED", "game/world/warehouse.gd",
     ["game/world/warehouse.gd", "docs/evidence/warehouse_v1"],
     "Owner-mandated fence: street/neighbourhood is separate; no airport or city roads here."),
    ("W-09", "world", "Interiors enterable from the street",
     "PARTIAL", "warehouse has a working roller door (open_roller_door)",
     ["game/world/warehouse.gd"], "One interior, one door. No street to enter it from."),
    ("W-10", "world", "Weather: rain, wet roads, puddles, fog",
     "BLOCKED", "", [], "Sprites exist (80 CC0 particle sprites) but no authored weather system "
     "and no wet-road shader. Blocker: B-11."),
    ("W-11", "world", "Day/night cycle",
     "SPEC", "", [], "Two night HDRIs acquired; no cycle implemented."),
    ("W-12", "world", "Population density, crowds, traffic",
     "PARTIAL",
     "game/sim/entity_director.gd + population_balance.gd + entity_registry.gd",
     ["game/sim/entity_director.gd", "game/sim/population_balance.gd",
      "game/sim/entity_registry.gd", "game/tests/crowd_acceptance.gd",
      "tools/lab/crowd_check.sh"],
     "Population architecture implemented and measured (SIMTEST 79/79). Capacity, pressure and "
     "district balance live in population_balance.gd; the registry owns identity. DENSITY IS GATED: "
     "tools/verify.sh stage 11 stands the player at all six district entrances and requires >=24 "
     "animated characters within 45 m in every one (measured 55-118 typical, floor 24, not "
     "lowered). Traffic and animals exist as instanced entities without driving or behaviour. Crowd "
     "rendering is unmeasured (no GPU). Pedestrians are GPU-skinned and animated: 24 inside 45 m "
     "cost ~190-210 us/frame (anim_bench), marginal 0.07 MB each. Visual realism is UNVERIFIED "
     "(B-16): no frame has ever been rasterised here."),
    ("C-10", "characters", "Skinned crowd rendering and animation system",
     "PARTIAL", "game/sim/skinned_character.gd + animation_scheduler.gd",
     ["game/sim/skinned_character.gd", "game/sim/animation_scheduler.gd",
      "game/tests/skin_gpu_test.gd", "game/tests/anim_bench.gd"],
     "GPU skinning (Skeleton3D + Skin + ARRAY_BONES) with direct pose writes: 27.9 us FULL / 8.0 us "
     "REDUCED / 0.8 us STATIC per 67-joint character, against 622-857 us CPU. 43 UAL mocap clips "
     "retargeted by semantic role onto ALL FOUR rigs (65/67, 49/49, 65/65, 65/67 joints). Native "
     "clips on these rigs are unusable and were silently shrinking characters (B-17: soldier played "
     "at 1.10 m instead of 1.57 m); retargeting fixed it and every rig now holds its rest height "
     "under every clip. Animation LOD is distance-based and independent of simulation tier, with "
     "phase staggering. 24 dense characters ~190-210 us/frame. VERIFIED: loading, binding, pose "
     "propagation, clip distinctness, LOD ordering, memory, leak freedom, rest height and foot lift "
     "under clips. UNVERIFIED: everything visual (dummy renderer) and GPU skinning cost on a "
     "device."),
    ("C-11", "characters", "Visual realism: anatomy, faces, hair, clothing, materials",
     "SPEC", "", [],
     "NOT IMPLEMENTED as art. Existing rigs are placeholder quality: xbot has a faceless head, "
     "soldier/michelle are untextured, multidao is 1.2k tris with painted flat faces. No modelled "
     "hair, no clothing geometry, no face features. This is the top Milestone 2 blocker (B-16)."),
    ("C-12", "characters", "Appearance variation: build, face, hair, clothing, palette",
     "PARTIAL", "game/sim/entity_view.gd::CHARACTER_MODELS/model_for/tint_for",
     ["game/sim/entity_view.gd"],
     "Model choice and colour tint are derived from a stable hash of the entity id, so appearance is "
     "persistent across bind/release. The crowd now draws readyplayer first (modelled face, eyes, "
     "teeth, beard, separate clothing meshes, 8/10 texture slots) rather than the faceless xbot. "
     "Still 5 model slots and a tint: no body builds, hairstyles, clothing sets or accessories, so "
     "it does not meet the no-clone-city bar. Visual effect UNVERIFIED (no frame)."),
    ("W-13", "world", "Environmental storytelling and destruction",
     "SPEC", "", [], "No destruction system."),

    # ---------------- characters ----------------
    ("C-01", "characters", "Ten named characters, canon-locked, not to be invented",
     "BLOCKED", "", [], "Names are canon; dossiers incomplete. Blocker: B-03 (canon not supplied)."),
    ("C-02", "characters", "Marcus Vale playable protagonist",
     "VERIFIED", "game/actors/player.gd + assets_converted/characters/multidao_10.levm",
     ["game/actors/player.gd"], "Custom .levm skinned format with a GDScript renderer "
     "(game/core/levm_skinned.gd)."),
    ("C-03", "characters", "Realistic human geometry with pores, eyes, teeth",
     "PARTIAL", "MakeHuman CC0 base mesh + Triplegangers head scan in asset_review",
     [], "Photoreal head scan exists for stills. Not rigged, not in game, not mobile-budgeted."),
    ("C-04", "characters", "Facial rig with ARKit blendshapes",
     "PARTIAL", "2 VRoid V110 characters, 124/122 morph targets, verified by Blender renders",
     ["asset_review/previews/characters_vrm"], "Stylised anime faces, not photoreal. "
     "Renders are Blender evidence, not engine evidence."),
    ("C-05", "characters", "Lip-sync / viseme animation",
     "PARTIAL", "viseme_A/E/O shape keys proven to deform",
     ["asset_review/previews/expressions"], "Shapes exist and deform. No runtime lip-sync driver."),
    ("C-06", "characters", "Eye animation",
     "SPEC", "", [], "No eye driving implemented. Blocker-free: eyeball bones exist in UAL/VRM "
     "rigs, this is unbuilt, not unbuildable."),
    ("C-07", "characters", "Clothing, hair on characters",
     "PARTIAL", "Michelle, Ready Player Me avatar, VRoid outfits in asset_review",
     [], "Rendered in Blender. Not retargeted to the game rig."),
    ("C-08", "characters", "Skeleton + retargeting pipeline",
     "PARTIAL", "65-joint UAL rig, VRM rigs; native load+play proven by tools/lab/skin_bench.sh",
     ["asset_review/previews/combat", "tools/lab/skin_bench.sh"],
     "7/7 skinned rigs load and PLAY their clips natively (measured). No retargeting tool yet: the "
     "UAL rigs share bone names with each other, but nothing maps UAL->VRM or UAL->LEVM."),

    # ---------------- animation / combat ----------------
    ("A-01", "animation", "Locomotion: walk, run, sprint, turn, idle, jump, fall",
     "VERIFIED", "game/actors/player.gd states + UAL1 clips",
     ["game/actors/player.gd", "asset_review/previews/combat"],
     "Player state machine has idle/walk/run/sprint/attack/dodge/interact. UAL1 has the clips."),
    ("A-02", "animation", "Punch, kick, block, dodge, counter",
     "PARTIAL", "game/core/clip_map.gd + tools/lab/clipmap_check.sh",
     ["game/core/clip_map.gd", "tools/lab/clipmap_check.sh"],
     "MEASURED 5/11 combat verbs have a real, tested-animating clip: punch, heavy, dodge, "
     "hit_reaction, knockdown. Six have NO clip in UAL or any reachable library: kick, block, "
     "counter, takedown, clinch, ground. Blocker B-12 for the grappling family; kick/block/counter "
     "are missing assets, not missing code. Binding is proven in a test rig, NOT yet wired into "
     "player.gd."),
    ("A-03", "animation", "Boxing / kickboxing animations",
     "PARTIAL", "UAL Punch_Jab, Punch_Cross, Melee_Hook rendered",
     ["asset_review/previews/combat"], "No kickboxing set exists in any reachable source."),
    ("A-04", "animation", "Grappling, wrestling, clinch, takedowns, ground fighting",
     "BLOCKED", "", [], "CMU index grepped in full: no such clips. No reachable library has them. "
     "Blocker: B-12."),
    ("A-05", "animation", "Hit reactions, stagger, knockdown, KO",
     "PARTIAL", "UAL Hit_Chest, Hit_Head, Hit_Knockback, Death01 rendered",
     ["asset_review/previews/combat"], "Clips exist and render. Not wired to combat state."),
    ("A-06", "animation", "Weapon combat",
     "PARTIAL", "UAL Sword_Block + sword combos; Pistol aim/reload/shoot",
     ["asset_review/previews/combat"], "Clips only. No weapon system in game."),
    ("A-07", "animation", "Cinematic sequences",
     "VERIFIED", "game/core/shot_cam.gd",
     ["game/core/shot_cam.gd"], "Screenshot camera rig used for evidence capture."),
    ("A-08", "animation", "Driving animations",
     "PARTIAL", "UAL1 Driving_Loop", ["asset_review/previews/combat"],
     "Clip exists. No vehicle system to drive with."),
    ("A-09", "animation", "Interaction and idle animations",
     "VERIFIED", "player.gd interact state + warehouse POIs",
     ["game/actors/player.gd", "game/world/warehouse.gd"], ""),

    # ---------------- vehicles ----------------
    ("V-01", "vehicles", "Drivable vehicles with physics",
     "SPEC", "", [], "game/vehicles/ is empty."),
    ("V-02", "vehicles", "Vehicle interiors, dashboards",
     "PARTIAL", "three.js Ferrari 458 cabin, 6 interior renders",
     ["asset_review/previews/vehicles_interior"],
     "Real modelled cabin, Blender evidence only. Not imported to Godot."),
    ("V-03", "vehicles", "Working doors, wheels, suspension",
     "PARTIAL", "Ferrari has per-wheel nodes (wheel/tire/rim/brake/nuts)",
     [], "Wheels are separate nodes. Doors are NOT separate pivoted nodes in any model held."),
    ("V-04", "vehicles", "Vehicle damage",
     "SPEC", "", [], "No damage model."),
    ("V-05", "vehicles", "Traffic behaviour and pedestrian interaction",
     "SPEC", "", [], "Not started."),

    # ---------------- gameplay systems ----------------
    ("G-01", "gameplay", "Player controller (third person)",
     "VERIFIED", "game/actors/player.gd (304 lines)",
     ["game/actors/player.gd"], "CharacterBody3D, states, camera-relative movement."),
    ("G-02", "gameplay", "Camera rig",
     "VERIFIED", "game/actors/camera_rig.gd", ["game/actors/camera_rig.gd"], ""),
    ("G-03", "gameplay", "Input map incl. touch",
     "VERIFIED", "game/core/input_map.gd", ["game/core/input_map.gd"],
     "Installed at boot; emulate_mouse_from_touch enabled."),
    ("G-04", "gameplay", "Mission system",
     "VERIFIED", "game/missions/mission_01.gd", ["game/missions/mission_01.gd"],
     "One mission. 48-slot campaign is canon (B-03)."),
    ("G-05", "gameplay", "Quest progression",
     "PARTIAL", "mission_01 has internal phase progression",
     ["game/missions/mission_01.gd"], "No campaign-level progression."),
    ("G-06", "gameplay", "Save / load",
     "SPEC", "", [], "Not implemented."),
    ("G-07", "gameplay", "Inventory",
     "SPEC", "", [], "Not implemented."),
    ("G-08", "gameplay", "AI and NPC behaviour",
     "SPEC", "", [], "No NPC AI."),
    ("G-09", "gameplay", "Dialogue system",
     "SPEC", "", [], "No dialogue runtime."),
    ("G-10", "gameplay", "Police and faction systems",
     "SPEC", "", [], "Not implemented."),
    ("G-11", "gameplay", "UI, HUD, map, radar, prompts",
     "PARTIAL", "game/ui/hud.gd (84 lines)",
     ["game/ui/hud.gd"], "HUD only. No map, radar or menu."),
    ("G-12", "gameplay", "Settings, accessibility",
     "SPEC", "", [], "Not implemented."),
    ("G-13", "gameplay", "World streaming",
     "SPEC", "", [], "Single scene; no streaming."),
    ("G-14", "gameplay", "Economy",
     "SPEC", "", [], "Not implemented."),
    ("G-15", "gameplay", "Automated playthrough test",
     "VERIFIED", "game/core/selftest.gd (309 lines)",
     ["game/core/selftest.gd"], "Drives the real input map through the real mission and prints "
     "TEST PASS/FAIL lines."),

    # ---------------- audio ----------------
    ("S-01", "audio", "Combat, footstep, cloth, door, machinery SFX",
     "PARTIAL", "73 Ogg files staged (Meta Oculus pack, CC0)",
     ["asset_review/previews/audio_spec"], "Files exist and are decoded/measured. NOT AUDITIONED."),
    ("S-02", "audio", "Ambience and weather audio",
     "PARTIAL", "urban/construction/machine-room ambience loops staged", [],
     "Staged only, not in game."),
    ("S-03", "audio", "Music",
     "SPEC", "", [], "No music."),
    ("S-04", "audio", "Voice acting and dialogue audio",
     "SPEC", "", [], "No voices. Canon dialogue incomplete (B-03)."),
    ("S-05", "audio", "Spatial audio and mixing",
     "SPEC", "", [], "Not implemented."),
    ("S-06", "audio", "Audio can be auditioned",
     "PARTIAL", "spectrogram sheets + browser <audio> players in the gallery",
     ["asset_review/gallery/index.html"],
     "Playable by the owner. Not heard in this environment, so not approved."),

    # ---------------- vfx ----------------
    ("X-01", "vfx", "Particle sprites: smoke, fire, dust, sparks, blood, glass",
     "PARTIAL", "80 CC0 Kenney sprites + 24 flare textures",
     ["asset_review/previews/vfx_particles"], "Smoke/fire/dust/sparks/decals exist. No blood or "
     "glass shards. Not tested in the Mobile renderer."),
    ("X-02", "vfx", "VFX tested in the target renderer",
     "SPEC", "", [], "Cannot be claimed: no GPU rasteriser. Blender renders are not engine tests."),

    # ---------------- engineering ----------------
    ("E-01", "engineering", "Native Godot engine available for real execution",
     "VERIFIED", "tools/lab/godot_headless.sh + engine built from source",
     ["tools/lab/godot_headless.sh"],
     "Godot compiled from 4.7-stable source, platform=linuxbsd, x11=no, vulkan=no."),
    ("E-02", "engineering", "Godot qualification harness",
     "VERIFIED", "tools/lab/ engine runner", ["tools/lab/godot_headless.sh"], ""),
    ("E-03", "engineering", "Requirements traceability",
     "VERIFIED", "tools/lab/trace.py (this file)", ["tools/lab/trace.py"], ""),
    ("E-04", "engineering", "Automated verification gate",
     "VERIFIED", "tools/verify.sh", ["tools/verify.sh"], "parse + lint + engine run."),
    ("E-05", "engineering", "Asset validation and measurement tooling",
     "VERIFIED", "measure_glb.py, verify_gltf.py, render_* tools",
     ["tools/review"], "33 review tools."),
    ("E-06", "engineering", "Word-from-official-asset-library acquisition",
     "BLOCKED", "", [], "Asset hosts unreachable. Blocker: B-05. Mitigated by GitHub-mirror and "
     "codeload routes (which do work)."),
    ("E-07", "engineering", "iPhone device verification",
     "BLOCKED", "", [], "No device, no macOS, no Xcode. Blocker: B-02."),
    ("E-08", "engineering", "WebGPU-free rendering path",
     "VERIFIED", "Chromium + WebGL2 verified rendering a real pixel",
     ["tools/lab/gpu_probe.mjs"],
     "WebGL2 renders and readback succeeds; WebGPU absent. This is the path to real engine frames."),
]


def blocker_ids():
    path = os.path.join(ROOT, "docs", "BLOCKER_REGISTER.md")
    if not os.path.isfile(path):
        return set()
    txt = open(path).read()
    return set(re.findall(r"\bB-\d{2}\b", txt))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--verify", action="store_true")
    ap.add_argument("--gaps", action="store_true")
    args = ap.parse_args()

    rows = []
    problems = []
    for rid, area, req, status, impl, ev, notes in REQUIREMENTS:
        m = re.search(r"B-\d{2}", notes or "")
        if status == "BLOCKED" and not m:
            problems.append("%s is BLOCKED but names no blocker id" % rid)
        for e in ev:
            p = os.path.join(ROOT, e)
            if not os.path.exists(p):
                problems.append("%s evidence missing: %s" % (rid, e))
        if status in ("VERIFIED", "IMPLEMENTED") and not impl:
            problems.append("%s claims %s but has no implementation reference" % (rid, status))
        rows.append(dict(id=rid, area=area, requirement=req, status=status,
                         implementation=impl, evidence=ev, notes=notes))

    known = blocker_ids()
    for r in rows:
        if r["status"] == "BLOCKED":
            for m in re.findall(r"B-\d{2}", r["notes"]):
                if m not in known:
                    problems.append("%s references %s which is not in BLOCKER_REGISTER.md"
                                    % (r["id"], m))

    if args.json:
        print(json.dumps({"requirements": rows, "problems": problems}, indent=2))
        return 0

    counts = {}
    for r in rows:
        counts[r["status"]] = counts.get(r["status"], 0) + 1

    if args.gaps:
        for r in rows:
            if r["status"] not in ("VERIFIED",):
                print("%-6s %-12s %-9s %s" % (r["id"], r["area"], r["status"], r["requirement"]))
        return 0

    print("LEVERAGE requirements — %d rows" % len(rows))
    print()
    order = ["VERIFIED", "IMPLEMENTED", "PARTIAL", "SPEC", "BLOCKED", "REJECTED"]
    for s in order:
        if s in counts:
            print("  %-11s %3d  (%4.1f%%) %s"
                  % (s, counts[s], 100.0 * counts[s] / len(rows), "#" * counts[s]))
    print()
    areas = {}
    for r in rows:
        a = areas.setdefault(r["area"], {"VERIFIED": 0, "total": 0})
        a["total"] += 1
        if r["status"] == "VERIFIED":
            a["VERIFIED"] += 1
    print("  by area")
    for a in sorted(areas):
        v, t = areas[a]["VERIFIED"], areas[a]["total"]
        print("    %-12s %2d/%2d verified  %s" % (a, v, t, "█" * v + "·" * (t - v)))
    print()
    if args.verify:
        if problems:
            print("PROBLEMS (%d):" % len(problems))
            for p in problems:
                print("  ! " + p)
            return 1
        print("verify: every evidence path exists, every BLOCKED row names a registered blocker.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
