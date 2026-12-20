# Device acceptance procedure — iPhone

This is the exact procedure for the part of Milestone 2 that cannot be completed remotely. Everything
that could be done in this environment has been done and is linked below; this sheet exists so that
the remaining device work is a 20-minute task for one person, not a re-development.

Cite this file's step numbers in any report. Do not write "verified on device" for any step not run.

---

## 1. What you need

- An iPhone 13 mini or iPhone 16 (the stated targets), iOS 16 or later.
- **Xogot** (Godot for iPad/iPhone) installed, OR a Godot 4.7 editor on a macOS host with an Xcode and
  a signing identity for the iOS export template.
- The repository checked out at the commit named in the report.

---

## 2. Run it

**Route A — Xogot (no Mac required).**

1. Copy the `game/` directory onto the device (AirDrop the folder, or `git clone` on device).
2. Open Xogot, choose *Import project*, select the `game/` folder.
3. Do not change any project setting. `project.godot` already sets
   `renderer/rendering_method="mobile"` for both desktop and mobile.
4. Press Play.

**Route B — Godot on a macOS host + Xcode.**

1. Open `game/project.godot` in the Godot 4.7 editor and install the iOS export template.
2. `game/export_presets.cfg` is already committed, so the iOS preset appears without re-creating it.
   It is configured for `com.leverage.cindercity`, minimum iOS 16.0, landscape, and it excludes
   `tests/*` from the shipped bundle. Verified by `tests/ios_export_check.gd` (`IOSCHECK 11/11`), which
   checks that the file parses and agrees with `project.godot`. **That check does not export, sign or
   install anything.**
3. Before exporting, put your Apple team ID in `application/app_store_team_id` (it is deliberately
   empty — a signing identity is not something this repository can supply or fabricate).
4. *Project → Export → Export Project*, then build with Xcode.
5. The project requires no plugins and no native extensions; it is pure GDScript plus the converted
   `.levmsk` assets under `game/assets_skinned/`.

---

## 3. What to look at, in order

Each step names the acceptance question it answers. Take a screenshot for every step and name it
`stepN_<district>.png`.

| # | Action | Question it answers |
|---|---|---|
| 1 | Watch the opening warehouse scene for 60 s | Does the scene render at all on Metal? Any shader-error overlay? |
| 2 | Walk out into **Hearthline** | District renders; pedestrians present |
| 3 | Walk to **Glassward** | Denser district; is density visible? |
| 4 | Walk to **Violet Mile** | Crowd is textured, not white |
| 5 | Walk to **Foundry Reach** | Crowd present |
| 6 | Walk to **Low Cross** | Crowd present |
| 7 | Walk to **Breakwater** | Lightest district; crowd still present |
| 8 | Stand still in the densest crowd and look around for 30 s | Pedestrians animate (walk cycle, arm swing); no T-pose; no exploded or disjointed limbs |
| 9 | Approach one pedestrian to ~2 m | Faces, hair/clothing and textures read acceptably at close range |
| 10 | Look at the shadows under pedestrians | Shadows are cast and land under the body |
| 11 | Play for 5 minutes continuously | Stability: no crash, no growing stutter, no memory warning |
| 12 | Note the thermal state and any frame-rate drop over those 5 minutes | Thermal behaviour, which no CPU rasteriser can predict |

---

## 4. What to report back

For each numbered step: pass, fail, or not-reachable, plus the screenshot.

Additionally, four numbers, taken as-is from the device (do not estimate):

- **Frame rate** during steps 2-8, in the densest crowd.
- **Memory** in use at the end of step 11.
- **Thermal state** after step 12 (nominal / fair / serious / critical, from iOS settings if needed).
- **Whether the app was still running** at the end of step 11.

---

## 5. iOS handoff — exactly what remains, and what each item needs

Nothing below is done. Each line names the artefact or credential required, so this is a checklist
rather than a hope. None of it can be produced in the repository or in a Linux sandbox.

| # | Step | Requires | What it produces | Status |
|---|---|---|---|---|
| iOS-1 | **Export execution** | Godot 4.7 editor on macOS, **iOS export template** installed, `export_presets.cfg` (already committed) | An `.xcodeproj` and a `.pck` | **NOT RUN** |
| iOS-2 | **Apple signing** | An Apple Developer account, a **Team ID** in `application/app_store_team_id` (deliberately empty), a signing certificate and provisioning profile | A signed `.ipa` | **NOT RUN** |
| iOS-3 | **Installation on iPhone** | A physical iPhone 13 mini or 16, iOS 16+, a trustable developer certificate on the device | The app installed and launching | **NOT RUN** |
| iOS-4 | **Device rendering validation** | The above | Whether the frames in `docs/evidence/milestone2_visual/` reproduce on Metal, or show shader errors | **NOT RUN** |
| iOS-5 | **FPS measurement** | The above plus a frame counter on screen or in logs | Real frame rate in the densest crowd (steps 2-8) | **NOT RUN** |
| iOS-6 | **Draw-call measurement** | The above plus `RenderingServer.get_rendering_info(...)` output | Real draw calls per frame | **NOT RUN** |
| iOS-7 | **Thermal testing** | The above plus 5-15 minutes of continuous play | Thermal state and any sustained frame-rate drop | **NOT RUN** |

**What is already true, and is all that a non-Mac environment can establish:**

- `game/export_presets.cfg` exists, parses in the engine, and agrees with `project.godot`
  (`IOSCHECK SUMMARY pass=11 fail=0`): platform `iOS`, reverse-DNS bundle identifier, minimum iOS 16.0,
  relative export path, `tests/*` excluded from the shipped bundle, `rendering_method=mobile` in both
  keys, landscape, touch-to-mouse emulation.
- The project is pure GDScript with no native extensions and no plugins, so there is nothing to compile
  beyond the export template itself.
- **The preset cannot be validated by exporting here.** `IOSCHECK` proves the configuration is coherent;
  it does not prove the export runs, signs, installs or launches.

**Do not report any of iOS-1..7 as passed without the artefact each names.** If a step is skipped, say
it was skipped.

---

## 6. What is already proven, so you are not asked to re-check it

Everything here was verified in this repository and does not need repeating on device:

- Crowd population and animation counts per district (`CROWDTEST`, floor 24 animated).
- Skinning, materials and textures render correctly — see `docs/evidence/milestone2_visual/`, which
  contains real engine frames of all six districts and two close-ups.
- Simulation cost stays inside its budget under load (`SIMTEST pass=82 fail=0`, `SCALEBENCH` all PASS).
- **Character rigs are intact and stand out of their bind pose** (`SKINEXT RESULT PASS fails=0`, 12/12
  across four rigs x walk/idle/jog; `SIMTEST static_character_frozen_out_of_bind_pose`).
- **Two human models ship** (`readyplayer`, `michelle`). `xbot` is excluded as non-human and `soldier`
  as animating with a permanently raised arm (B-21). So step 8 should show two differently-built
  pedestrians walking correctly - not four. Expect a visible clone ratio, which is the open
  `M2-CHR-08` failure and not something to re-report from the device.

**What device testing adds, and nothing else does:** whether the same frames appear on Metal, at what
frame rate, and whether the phone stays cool and stable.
