# Engineering blocker register

Every row is a thing that stops work, with its **actual cause** established by testing, the
solutions attempted, and what happened. A blocker is only allowed to stay open if the attempts are
recorded — a failed attempt is not an excuse for an unrecorded limitation.

Status values: **CLEARED** (solved, evidence exists) · **MITIGATED** (a working route exists but the
original route is still shut) · **OPEN** (nothing works yet) · **EXTERNAL** (needs the owner or a
device; state exactly what).

---

## B-01 · No engine that can execute the project · CLEARED

**Cause.** Two separate things were conflated in the earlier record:

1. There is no *prebuilt Godot binary* reachable — `release-assets.githubusercontent.com` (where
   GitHub release assets live) and `downloads.tuxfamily.org` both refuse connection here.
2. The only engine that had been tried, the npm package `@ringozz/godot-web-wasm32`, is a
   **WebGPU-only** build. `strings` over its wasm shows 83 WebGPU references and **zero**
   `webgl2`/`WebGL` occurrences. This sandbox's browser has no WebGPU adapter.

So the earlier conclusion "Godot cannot run here" was really "that one build cannot".

**What was tried, in order.**

| # | Attempt | Result |
|---|---|---|
| 1 | `codeload.github.com` whole-repo tarball | **Works** — 17.8 MB downloaded. This route was never tried before and it reopens binary acquisition. |
| 2 | Search for a Linux Godot binary committed to a repo | `u1f596/HatTrick` has one, but it is a **Git LFS pointer** and LFS media hosts are blocked. No other candidate. |
| 3 | npm `@ringozz/godot-web-wasm32` 4.8.0-703 and 4.7.2-700 | Both WebGPU-only. Confirmed by string scan of both tarballs. |
| 4 | Chromium 131 found at `/tmp/chromium` + NSS libs in `/tmp/leverage-chromium/lib` | **Runs.** `--version` OK, zero missing libs. |
| 5 | GPU probe over CDP (`tools/lab/gpu_probe.mjs`) | **WebGL2 renders and reads back a real pixel** (`[255,102,0,255]`), ASTC/ETC2/BPTC/ETC1 compression exposed. `navigator.gpu` absent. |
| 6 | Emscripten to build the WebGL2 web template | Blocked: emsdk downloads from `storage.googleapis.com`, which is unreachable. No emscripten package exists on npm or PyPI that bundles a toolchain. |
| 7 | **Build Godot from source natively** | `git clone` of `godotengine/godot` at `4.7-stable` **works** (424 MB checkout). g++ 12, make, binutils and libstdc++ are present. |

**Solution taken.** Compiled the engine from the 4.7-stable source tree:

```
platform=linuxbsd target=editor vulkan=no x11=no pulseaudio=no dbus=no \
speechd=no fontconfig=no alsa=no udev=no
```

`pkg-config` was missing, so a shim (`/tmp/shimbin/pkg-config`) reports "not found" for every
dependency — which is correct here, because every optional dependency is deliberately off.

**What this gives and what it does not.**

| | |
|---|---|
| Real engine executing the real project | **Yes** — scene tree, GDScript, physics, signals, timers, input map, resource import |
| Editor operations (`--import`, `--export-pack`) | **Yes** — the *editor* target is what was built |
| Rendered frames | **No** — there is no GL/EGL driver, so the display server is `dummy` |
| Performance numbers | **No** — nothing is rasterised |

Rendering remains available through WebGL2 + a Compatibility-renderer web template, which needs
Emscripten (attempt 6, still open). That is tracked as **B-10**.

**Regression guard.** `tools/lab/godot_headless.sh` refuses to run without a binary and prints the
exact build command. `tools/lab/engine_smoke.sh` fails if the engine stops booting.

---

## B-02 · iPhone device verification · EXTERNAL

**Cause.** No iPhone 13 mini or 16, no macOS host, no Xcode, no signing identity. iOS export also
needs the editor with the iOS export template, which is served from the blocked release host.

**Owner action required, exactly this.** Install the prepared project on the device with Xogot or a
Godot 4.7 editor, run it, and report: frame rate, memory, thermal state, and whether the opening
scene renders. `docs/DEVICE_TEST_PLAN.md` is the procedure.

**Not claimed anywhere.** The status `VERIFIED ON DEVICE` does not appear in this repository.

---

## B-03 · Base canon not supplied · EXTERNAL

**Cause.** The canon states its own coverage limit: the 48-slot structure and story anchors are
known, but the verbatim text of every mission and the six interludes is marked
`SOURCE RECOVERY REQUIRED`. Mission titles, dialogue and interlude content are deliberately not
fabricated.

**Consequence.** Twenty-five requirements sit at `SPEC` partly because of this.

---

## B-04 · Read-only `refs/pull/*` on the remote · MITIGATED

**Cause.** `refs/pull/1..116/head` still exist and GitHub does not permit deleting them
(`{"message":"refs/pull/* is read-only."}`). They cannot be removed without owner action on the
remote. They are harmless to the build; they are noise in history.

---

## B-05 · Asset hosts unreachable · MITIGATED

**Cause.** DNS/TLS blocking at the sandbox boundary. Measured this session:

| Host | Result |
|---|---|
| `api.github.com`, `github.com`, `codeload.github.com` | **reachable** |
| `registry.npmjs.org`, `pypi.org`, `files.pythonhosted.org` | **reachable** |
| `objects.githubusercontent.com`, `release-assets.githubusercontent.com` | blocked |
| `raw.githubusercontent.com` | blocked |
| `kenney.nl`, `sketchfab.com`, `opengameart.org`, `quaternius.com`, `polyhaven.com`, `archive.org`, `deb.debian.org` | blocked |

**Mitigation that works.** `codeload.github.com` tarballs plus the GitHub API raw route
(`Accept: application/vnd.github.raw`) deliver whole repositories, including binaries. 273 files
have been acquired this way and none of them came from an official asset host.

**What is still shut.** Anything that only exists behind a marketplace login or a release asset:
the official Godot export templates, Sonniss audio, 3dscanstore scans, Fab/CGTrader/Sketchfab
models, Mixamo rigs.

---

## B-06 · MetaHuman not viable on target hardware · FINDING, NOT A BLOCKER

Recorded so the visual direction stays honest: MetaHuman LOD0 is 24K–60K triangles on the head
alone with 700–800 joints and 710 FACS blendshapes. Community figures put groom VRAM at ~800 MB for
50 cards-only characters. That does not fit an iPhone 13 mini budget.

---

## B-10 · No rendered engine frame · CLEARED (frames captured; route recorded)

**Cleared on this branch.** Frames of the game now exist: six districts plus pedestrian close-ups at
1280x720, in `docs/evidence/milestone2_visual/`, captured from the live wasm build.

**The route, because the earlier conclusion was that none existed.** This project already ships a
Godot 4.7.2 wasm32 export under `tools/godot_web/`. It had never produced a frame for three
environmental reasons, each now fixed: the bundled Chromium could not load `libnss3`
(`/tmp/chromium-libs/lib`), the harness had no beacon/shot endpoints, and the project was mirrored
into the engine's virtual filesystem one HTTP request per file. `tools/lab/visual_capture.mjs` drives
the page and takes `canvas.toDataURL()` **after the engine presents a frame**, so the pixels are the
engine's own WebGL2 output, not a mock-up.

**Its limit, stated once.** There is no hardware GPU: this is SwiftShader, a CPU rasteriser. It proves
appearance and proves nothing about device frame rate. Performance claims stay with B-02.

**What is still not rendered or not claimed.** No mobile-resolution frame and no Metal frame exists.
Draw-call counts and FPS on an iPhone are unmeasured and unclaimed.

---

## B-10 (superseded record) · The display-server analysis that explained the earlier failures

**Original cause, as recorded.** Rendering needs either a native GL driver (absent: `libGL.so.1` not
present, no Mesa, no Xvfb, and `deb.debian.org` is blocked so nothing can be installed) or a Godot
build targeting WebGL2. Every npm Godot build found is WebGPU-only, and Emscripten's toolchain
downloads from a blocked host.

**This was two-thirds wrong, and the wrong parts cost real time.** Superseded findings:

- **"No native GL driver" is not the whole story, and GL is not the only path.** A full
  Godot 4.7-stable build from source with `vulkan=yes` completed here (1 h 41 m). The Vulkan
  backend links. `/tmp` holds a Vulkan loader (`libvulkan.so.1`), a software ICD
  (`libvk_swiftshader.so`) and its JSON. A direct C probe against that stack returns
  `vkCreateInstance = 0` with **1 physical device**. There is a working Vulkan 1.0 software GPU in
  this sandbox.
- **"WebGL2 does work in the browser" was the useful clue, and it is real** — `tools/lab/gpu_probe.mjs`
  renders a triangle and reads back `[255,102,0,255]`. But it does not follow that a web template is
  the only route, and the web template was never obtained.

**Root cause, measured, one line.** The build exposes only the **headless** display server, and that
server registers only the `dummy` rendering driver:

```
$ godot --help | grep display-driver
  --display-driver <driver>   Display driver ... ["headless" ("dummy")]
$ godot --display-driver sdl
  Unknown display driver 'sdl', aborting.  Valid options are  and 'headless'.
RD_PROBE display=headless / local_rendering_device=NULL
```

So the wall is **not** "the sandbox has no GPU". It is: *the only display server buildable without
X11/XKB exposes only a dummy renderer, and SwiftShader reached through the loader needs a
window/swapchain path it does not provide.*

**Next step, and what not to repeat.** Do **not** rebuild with `vulkan=yes` again — that is already
done and adds nothing by itself (recorded in `docs/NATIVE_ENGINE.md` §6). The missing dependency is
X11/xkbcommon headers, or a display server that exposes a RenderingDevice headlessly. Both need a
package source: there are no apt indices and no reachable `.deb` mirror.

**State of the superseded record.** The analysis above remains correct about the NATIVE build: it
exposes only the headless display server, so SwiftShader through the Vulkan loader has no
window/swapchain path. It stopped being the blocker once the wasm route was used instead.
Because the cause is a specific missing display-server dependency rather than an absent GPU, this
blocker no longer excuses the rendering, VFX and visual-verification backlog by default: everything
that can be verified without pixels (geometry, collision, budgets, animation playback, load cost) is
now verified by other means.

---

## B-11 · No authored weather system · OPEN

Sprites exist (80 CC0 particle sprites: smoke, fire, dust, sparks). There is no rain emitter, no
wet-road shader, no puddle material and no fog volume. This is production work, not acquisition.

---

## B-12 · Grappling / wrestling / takedown animations do not exist in any reachable library · MITIGATED

**Cause.** The CMU index was grepped in full for `fight|wrestl|grappl|throw|push|shov|hit|stagger|
fall|knock|ground|get up|stand up|block` and contains no grappling, wrestling, clinch, takedown,
ground-fighting or KO clips — only a two-subject arm-wrestle, playground drops and object-catching.
No other reachable library has them.

**Mitigation.** 86 UAL clips cover punching, hit reactions, knockdown, death, block, throws and
get-up. What is missing is specifically the grapple/clinch/ground game.

---

## B-13 · Two CPUs and 3 GB RAM · MITIGATED

A from-source Godot build takes hours here. It is tractable only because everything optional is
disabled. Asset batch renders are limited to ~2 workers.

---

## B-14 · Hard-coded population ceiling (`MAX_NPCS := 6`) · CLEARED

**Cause, exactly.** `game/world/npc_spawner.gd` declared `const MAX_NPCS := 6` and enforced it with
`if n >= MAX_NPCS: break` inside a loop over six hard-coded district patrols. It was not an engine
limit and not a device limit: it was a placeholder standing in for a crowd architecture that did not
exist. Every entity kind except that one pedestrian was population-zero — no enemies, no factions, no
animals, no vehicles, no spawn/despawn radius anywhere in the project.

**What replaced it (Milestone 1).** Five new systems, none of which contains a population count:

| file | role |
|---|---|
| `sim/entity_kind.gd` | the two enums: what an entity **is** (Kind) and what budget it is being given (Tier) |
| `sim/entity.gd` | the persistent record — identity, faction, district, position, route, state, tier, activations |
| `sim/entity_registry.gd` | identity + indexes + admission + eviction + JSON snapshot. No capacity field exists |
| `sim/budget_governor.gd` | the cost model and the tier planner. No entity count exists |
| `sim/entity_view.gd` | the pooled visible body (CharacterBody3D, shared geometry per kind) |
| `sim/crowd_renderer.gd` | the MultiMesh draw-count governor, independent of simulation |
| `sim/entity_director.gd` | lifecycle: demand → admission → plan → bind → simulate → persist |
| `data/population.cfg` | district demand **weights**; the loader refuses `max`/`limit`/`cap` keys |

**How the count is decided now.** `capacity = frame_budget × sim_share × headroom ÷ measured cost`,
multiplied by a demand saturation ratio, apportioned to districts by weight. The only tunable that
affects *how many* is `sim_share` (a share of one frame). `headroom` and the per-entity cost are
measured at runtime from `Performance` monitors and from the director's own timing.

**Evidence.** `SIMTEST 79/79`; `WORLDTEST 33/33` with 128 records and 33–55 live pedestrian bodies
where six were previously the maximum; `SCALEBENCH` growth 165 → 860 records, contraction 860 → 106,
recovery 106 → 836, all inside the governor's budget. Reproduced CPU skinning cost: 614–897 µs per
actor per frame (see B-15).

**Residual honesty.** B-10 (no rendered frame) still applies: no draw call, pixel or fps figure in
this milestone is measured. `rendering/limits/opengl/max_lights_per_object = 8` still caps per-object
lighting, which is a rendering limit and is *not* a population limit.

---

## B-15 · CPU skinning costs ~0.6–0.9 ms per actor · MEASURED, NOT YET CLEARED

**Cause.** `core/levm_skinned.gd` transforms every vertex on the CPU each frame. The export template
used here ships no glTF module, so rigged characters are converted to `.levm` and posed in GDScript.

**Independently reproduced** (`game/tests/skin_bench.gd`, `tools/lab/skin_check.sh`), this build,
this machine, timing `advance()` only:

| model | vertices | 1 actor | 12 actors | per actor |
|---|---|---|---|---|
| multidao_10 | 899 | 665.6 µs | 8,305 µs | ~692 µs |
| multidao_05 | 899 | 615.2 µs | 8,125 µs | ~677 µs |
| multidao_24 | 899 | 620.1 µs | 7,702 µs | ~642 µs |
| bento | 1,279 | 811.6 µs | ~10,281 µs | ~857 µs |

The previously reported "~900 µs" is confirmed as the right order of magnitude and slightly high for
a 899-vertex character; **cost tracks vertex count**, not character count. A 16.7 ms frame affords
~24–27 CPU-skinned actors *and nothing else*, which is why crowds cannot use this path.

**Mitigation shipped.** The population rendering path is not this one. `sim/entity_view.gd` shares
one mesh and one material per kind (`core/kit.gd` caches), and `sim/crowd_renderer.gd` draws crowds
through a single `MultiMesh` with a runtime `visible_instance_count`. Neither path runs CPU skinning.

**Still open.** The player remains on the CPU path, and a *skinned* crowd needs GPU skinning verified
on a device — see B-16, which records the shipped GPU-skinned crowd path and what it does not prove. A GPU-skinned reference measured
1.3 µs/frame for 19 bone-pose updates under the dummy renderer, but the actual vertex transform on a
real GPU is unmeasured — B-02 (no device) applies.

---

## B-16 · Character ART is unverifiable without pixels · CLEARED (appearance), B-02 for performance

**What was wrong, and how it was found.** Every claim below was invisible to the headless test suite,
which asserts that poses are written and that bones move. None of these tests looks at a pixel, and
all four defects passed with `SIMTEST pass=79 fail=0`:

1. **Skinning.** `skin.add_bind(j, Transform3D())`. A Godot skin transforms a vertex as
   `bone_global_pose * bind_pose`; with an identity bind pose, a mesh whose vertices already carry the
   rest pose had each joint's rest transform applied a *second* time. Heads detached, limbs stretched
   into spikes, and the whole crowd rendered as white shards. Fixed by binding `inverse(global rest)`.
2. **Textures (format).** The wasm runtime the game actually renders in has **no JPEG codec at all**.
   Measured inside that runtime: `save_jpg_to_buffer()` returns **0 bytes** and
   `load_jpg_from_buffer()` returns **err 31**, while a PNG round-trips at 512x512. The desktop engine
   decodes the same files 2/2 and 9/9, which is why nobody saw it. `convert_skinned.py` now emits PNG.
3. **Textures (corrupt slicing).** The converter ignored `bufferView.byteOffset`, so images were
   sliced from the wrong offset; the bytes still began with a JPEG SOI, so the corruption was only
   visible in the SOF marker (progressive `SOF2`, and sampling factors of `h=0`).
4. **Duplicate body.** The instanced crowd MultiMesh drew a 1.2 m grey cylinder beside every
   pedestrian *in addition to* the rigged character - two render paths for one entity. Invisible while
   both were textureless; obvious the moment the rigs worked.

**Evidence, from inside the wasm runtime** (`MATAUDIT`, printed by `tests/visual_acceptance.gd`):

| model | materials | with_texture | first map |
|---|---|---|---|
| soldier | 2 | **2** | 1024x1024 |
| readyplayer | 9 | **7** | 1024x1024 |
| michelle | 1 | **1** | 512x512 |
| xbot | 2 | 0 | - (ships no textures, by design) |

Before the fix the same line read `soldier 2 / with_texture=0` and `readyplayer 9 / with_texture=0`.

**Rendered frames** (SwiftShader software rasteriser, 1280x720, `docs/evidence/milestone2_visual/`):
all six districts, plus two pedestrian close-ups. The crowd reads as recognisable, textured humans
with correct shadows.

**A correction to an earlier version of this entry.** Those first frames also contained exploded
bodies, which were mistaken for debris lying on the pavement. They were rigs being torn apart by the
clip they played - see **B-19**. The frames in the evidence directory were re-captured after the crowd
was restricted to the one intact rig, and the earlier ones were replaced rather than kept.

**What this does NOT prove.** SwiftShader is a CPU rasteriser. These frames are strong evidence of
geometry, materials, skinning, lighting and composition. They are **not** evidence of device frame
rate, Metal shading precision or thermal behaviour, which remain **BLOCKED on B-02**.

**Still not met, correctly attributed to art and to canon, not to this bug fix:**
- `readyplayer` carries 7 of 9 texture slots; `soldier` 2 of 2. Normal and roughness maps are
  deliberately not extracted (a shader and cost question, unmeasured on target).
- Variation is tint plus five model slots. There are no hairstyles, clothing geometry, body builds or
  accessories, so "no clone city" is **not** met.
- `soldier`'s bind-space AABB is Z-up while its skeleton is Y-up, and `michelle`/`xbot` carry metres
  against centimetre bones. The shipped bind poses render correctly, but the assets are internally
  inconsistent and a future converter change must not assume one convention. Recorded, not papered
  over: an attempt to switch to the glTF-authored `inverseBindMatrices` was measured, made `xbot`
  separate at the joints while `michelle` was unchanged, and was reverted.

## B-19 · Three of four character rigs are destroyed by the clips they play · **RESOLVED (2026-11-27)**

**The defect.** `soldier`, `michelle` and `xbot` are correct at their bind pose and torn apart by any
real animation. Skinned vertex positions - the same arithmetic the GPU performs, using the runtime's
own bones and bind poses after ten frames of a gameplay clip - give these extents in metres:

| rig | Walk_Loop | Idle_Loop | Jog_Fwd_Loop |
|---|---|---|---|
| readyplayer | 0.49 x 1.84 x 1.24 **PASS** | 0.62 x 1.87 x 1.08 **PASS** | 0.54 x 1.79 x 0.96 **PASS** |
| soldier | 1.98 x 1.66 x 1.95 FAIL | 2.32 x 1.85 x 1.86 FAIL | 1.89 x 1.50 x 2.89 FAIL |
| michelle | 0.35 x 1.38 x 1.40 FAIL | 0.44 x 0.79 x 1.02 FAIL | 1.16 x 2.03 x 1.69 FAIL |
| xbot | 2.40 x 1.58 x 1.92 FAIL | 2.44 x 1.41 x 1.52 FAIL | 2.05 x 1.86 x 2.43 FAIL |

A human is roughly 0.5 m wide, 1.6-1.9 m tall and 0.6 m deep. A 2 m horizontal extent out of a 0.5 m
body is a limb thrown across the screen; a collapsed height means the rig folded.

**Why every earlier check missed it.** Two separate measurement errors, both now fixed:

1. Probes used the bind pose, or `clip_names()[0]`, which is `A_TPose`. At the bind pose all four rigs
   are perfect. Rendering with the clip each rig ACTUALLY plays reproduces the tear immediately.
2. `Skeleton3D.get_bone_global_pose()` returns the pose from the last ENGINE frame. A `SceneTree`
   script never runs one, so repeated calls returned the same stale transform and every clip measured
   as "static". The local poses written by `advance()` are correct; the global chain must be rebuilt
   from them, which is what `tests/skin_extent_check.gd` now does.

**Historic mitigation, now retired.** While this was open, `sim/entity_view.gd` shipped `readyplayer`
only, on the grounds that a street of correct humans that all look alike beats a street containing
exploded bodies. That was recorded at the time as making **M2-CHR-08 worse**, and it did. All four rigs
ship again now that the defect is resolved; see the Resolution section below.

**Regression guard.** `game/tests/skin_extent_check.gd` runs inside `tools/lab/sim_check.sh`. It fails
for the three broken rigs on purpose, so the defect stays visible in every suite run instead of being
forgotten, and it would fail loudly if `readyplayer` regressed.

**Two hypotheses tested and DISPROVEN. Do not repeat them.**

1. **Duplicate spine binding.** It was real: `_ROLE_RULES` had `("spine1", ("spine_01", "spine1",
   "spine"))`, and `"spine"` is a substring of `"spine1"`/`"spine2"`, so all three mixamo spine bones
   matched one rule and all three were driven by the source's `spine_01`. Fixed with exact spine
   matching, reconverted, re-measured: **extents did not improve** (`soldier` Walk 1.98 -> 1.93 wide).
   The fix is kept because it is correct, but it was not the cause.
2. **Retargeting.** Converted all three broken rigs with their NATIVE clips instead
   (`soldier` Idle/Run/Walk, `michelle` SambaDance, `xbot` agree/headShake/idle/...), so no retarget
   math ran at all. **Still broken**: `soldier` Run measured 3.94 x 4.36 x 3.03. The defect is in the
   source assets, not in the retargeting.

3. **Bind poses.** Compared each rig's authored `inverseBindMatrices` against the inverse of its
   joint globals, per joint. `readyplayer` agrees exactly (worst 0.0000). `michelle` and `xbot` agree
   to 0.0001 - their matrices carry a x100 scale, which is the metres-against-centimetres mismatch
   already known, and they are self-consistent. Only **`soldier` is inconsistent**: all 49 of 49
   bind matrices disagree, worst error **100.0 at the hips**. So a wrong bind pose explains `soldier`
   and does NOT explain `michelle`/`xbot`. Do not "fix" all four by swapping bind matrices.

**What the evidence now points to, and what to measure next.** For `michelle` and `xbot` the bind
pose is provably right, so the defect must be in the POSE space - how a clip's joint rotations compose
with the rest pose. The rig that works has a real skeletal
roll - `LeftArm` rest is rotated 57.65 deg, `LeftUpLeg` 183.78 deg, `Spine` 7.88 deg. The three broken
rigs have essentially zero roll on the same bones (`soldier`: Hips 180, Spine 0, LeftArm 0; `xbot`:
all zero). Zero roll is consistent with a bind pose stated in a space whose axes do not match the bone
chain, which is the same class of inconsistency already recorded for `soldier` (mesh Z-up, skeleton
Y-up) and for `michelle`/`xbot` (metres against centimetre bones). The next measurement is each rig's
glTF `inverseBindMatrices` against the joint globals, per joint, to find where they disagree.

### Resolution — the mesh's vertex space is not the skeleton's bone space

A skinned vertex is authored in the space of the MESH; the joints live in the space of the SKELETON.
Three of the four rigs disagree, and they disagree in two different ways:

| rig | relation | measured |
|---|---|---|
| readyplayer | consistent | ratio 1.025 |
| soldier | **axis mismatch** — body authored lying down, arms spread | mesh 184.79 x 44.39 x 183.22 vs bones 86 x 155.5 x 12 |
| michelle | **unit mismatch** — metres against centimetres | ratio 0.01056 |
| xbot | **unit mismatch** plus an axis swap | ratio 0.01016 |

Two independent defects had to be fixed together; fixing either alone made the measurements worse.

1. **The root-joint normalisation divided only the root's TRANSLATION** by the armature scale, leaving
   every child joint in a different unit from its parent. The skeleton's own extent read
   `86 x 155 x 12` instead of `1.77 x 1.55 x 0.25` — a correct shape computed in two units at once.
   That poisoned every later comparison, which is why the space solver kept selecting a wrong axis
   mapping. Fixed by dividing the whole root local matrix.

2. **Nothing made the bind pose consistent with the vertices.** The converter now measures the
   mesh/bone relation per asset — an axis permutation and a uniform scale — and writes it as
   `_bind_scale`. The runtime binds with `bind = inverse(rest) * scale`, so `bone_global * bind` is a
   uniform `vscale` at rest and only the animated deviation shows.

**Choosing the axis permutation.** Extent shape cannot decide it for `soldier`: its arm span (184.79)
and height (183.22) differ by 0.8%, so two candidates scored 0.156 and 0.158 and the higher one swapped
width with depth, splaying the body to 3 m. The mesh ORIGIN decides it, because these characters stand
on the origin: the height axis runs from the ground to the crown, so the body's midpoint sits at half
its extent on that axis, while the other two axes pass through the body and put their midpoints near
zero. Measured midpoint/extent per axis — clean separation, from the mesh alone, with no units, no pose
and no per-asset special case:

```
soldier      [0.000, 0.009, 0.500]  -> Z
readyplayer  [0.791, 0.061, 0.109]  -> Y
michelle     [0.001, 0.498, 0.033]  -> Y
xbot         [0.000, 0.498, 0.055]  -> Y
```

**Result.** `SKINEXT RESULT PASS fails=0`, all four rigs, all three clips. Nothing is excluded and
`MAX_WIDTH=1.35` / `MIN_HEIGHT=1.2` / `MAX_HEIGHT=2.15` are unchanged:

```
readyplayer  0.47x1.77  0.59x1.82  0.52x1.67
soldier      0.85x1.89  0.76x1.99  1.00x1.58
michelle     0.53x1.53  0.62x1.57  0.54x1.39
xbot         0.72x1.71  0.75x1.72  1.29x1.63
```

`soldier`'s rest pose went from `1.81 x 0.42` (lying down) to `1.54 x 1.54 x 0.35`. All four rigs now
ship in the crowd, which is what closes **M2-CHR-08**. The three earlier disproofs still stand and were
not repeated.

### Second defect found while verifying this in a rendered frame: the street stood in its bind T-pose

Unrelated to the rigs — four separate causes in the crowd's animation scheduling: STATIC returned
before writing anything, the phase stagger skipped `advance()` entirely, `advance()` advanced its
stride counter even on calls it refused, and `_has_pose` was set only on the STATIC path. Measured on
the live crowd before the fix: 55 characters bound, `anim_written=0`, every one T-posed. Now
`anim_written=116`. A guard (`static_character_frozen_out_of_bind_pose`) fails the suite if it returns.

### Methodological defect worth recording

The visual capture harness loads `tools/godot_web/game.pck`, which had been built hours before these
fixes. Street frames captured before that was noticed were testing stale code — the T-poses were real,
but the four-rig change had not been in the build at all. Any change to `game/` must be followed by
`sync_web_assets.mjs` **and** `build_pack.mjs` before a capture means anything.

**Also recorded.** `soldier`'s mesh bind space is Z-up against a Y-up skeleton, and `michelle`/`xbot`
carry metres against centimetre bones. Switching the bind poses to the glTF-authored
`inverseBindMatrices` was tried and measured: it made `xbot` separate at the joints, left `michelle`
unchanged, and was reverted. The shipped bind poses render `readyplayer` correctly.

---

## B-21 · `soldier` holds a raised LEFT arm through the entire walk cycle · OPEN (rig excluded from crowd)

**The defect, stated precisely.** `soldier`'s **left** upper arm sits at **+60..+75 degrees** of
elevation for the whole `Walk_Loop` cycle. Its **right** arm is correct at **-69..-62 degrees**, so the
rig is not "saluting" symmetrically: the two arms disagree with each other by **133 degrees of mean
elevation**. A permanent raised arm is visible in
`docs/evidence/milestone2_visual/shot-arm_posture.png` (left `readyplayer`, middle `soldier`, right
`michelle`, all three playing `Walk_Loop` at the same instant).

This is a DIFFERENT defect from B-19. B-19 was geometry (the mesh's space did not match the bones');
this one is animation. The rig passes `SKINEXT` because a raised arm does not violate a body-extent
bound, which is why a rendered frame was required to find it.

**Measured, not inferred.** Upper-arm elevation, 24 samples of `Walk_Loop`, per arm:

```
rig           LEFT            RIGHT           L/R mean asymmetry
readyplayer   -10 .. +9       -10 .. +9        0 deg
soldier       +60 .. +75      -69 .. -62     133 deg   <<< defect
michelle       -6 .. +17       -6 .. +16        0 deg
xbot          -69 .. -45      -66 .. -46        0 deg
```

**Root cause, found and measured.** The retarget copies a bone's rotation **delta** and re-applies it
in the target's own local frame. That is only sound when the two rigs orient that bone the same way,
and `soldier` is the one rig in the pack where one bone's local frame is not the mirror of its
partner's. Comparing every bone against its own mirror image, `|L - mirror(R)|` per rig:

```
rig           clavicle       arm            forearm
library       0.000          0.000          0.000
readyplayer   0.000          0.000          0.000
michelle      0.003          0.006          0.002
xbot          0.000          0.000          0.000
soldier       1.414  <<<     0.000          0.000
```

`1.414` is the maximum possible separation for a unit quaternion, i.e. a 180 degree disagreement.
`soldier`'s `clavicle_l` rest is `(0.707, 0.707, 0, 0)` — 180 degrees about the `(1,1,0)/sqrt2`
diagonal — while its `clavicle_r` rest is `(0, 0, 0.707, 0.707)` — 180 degrees about `Z`. Those two
are not mirror images, so the left shoulder's local basis is rotated 180 degrees relative to the
mirror-built right one. Every downstream bone inherits it: `soldier`'s arm-chain rest frames are 179
degrees from the library's, in the plane of the `(X+Z)` diagonal. A delta authored for the library
therefore swings the left arm the wrong way round, which lands it up and stays there. The right chain
is correctly mirrored, which is why that arm has been fine all along.

**What is now ruled out, with the measurement that rules it out.**

1. **Not the joint mapping.** All four rigs map `LeftArm <- upperarm_l`, `LeftForeArm <- lowerarm_l`,
   `RightArm <- upperarm_r`, `RightForeArm <- lowerarm_r`. Verified by dumping `role_map` per rig.
2. **Not the asset's animation.** `soldier.glb` carries native `Idle`/`Run`/`Walk`/`TPose` clips.
   Converting it with **no clip library at all** (no retargeting anywhere) and playing its own `Walk`
   gives a correct, naturally swinging arm at **-22 .. +27 deg**. The asset animates fine; the
   retarget is what breaks it.
3. **Not bone roll.** Soldier's arm-chain rest frames differ from the library's by 179.3 degrees about
   `(0.707, -0.006, 0.707)` — the `(X+Z)` diagonal, **not** the bone's own axis. A roll would be an
   axis of `(0,1,0)`. The roll hypothesis that earlier drafts of this entry advanced is **disproven**;
   the real asymmetry is in the clavicle, one bone above the arm.
4. **Not the composition order.** `tgt_rest * (src_rest^-1 * src_local)` versus
   `(tgt_rest * src_rest^-1) * src_local` both give the same curve.
5. **Not `get_bone_global_pose()`.** Under the dummy renderer that call returns a stale value that
   never changes as the pose is written; a probe built on it reported a constant elevation for every
   phase and produced a false PASS. All figures in this entry come from manual parent-before-child
   composition of the pose transforms.

**Correction to an earlier claim in this entry.** An earlier version of this document said a global
rest-frame correction "was attempted and made things worse on every rig". That attempt built its
correction matrix from `convert_skinned.global_matrix()`, whose quaternion convention is the
**transpose** of the textbook one, so the matrices it composed were wrong and the angles it reported
(including a "180 degrees about local `Z`" on `soldier`) do not exist. Redone in plain quaternion
space the numbers are as given above. The correction is not disproven; it is simply not yet applied.

**Repair attempts this cycle, and why they are NOT shipped.** Every one of these was converted on a
scratch copy, measured with the engine, and then reverted. The verified converter at `8bdbe89` is
untouched.

| attempt | soldier LEFT | soldier RIGHT | other rigs | verdict |
|---|---|---|---|---|
| baseline (`8bdbe89`) | +60..+75 | -69..-62 | unchanged | shipped |
| per-bone `C*d*C^-1`, all bones | +65..+70 | +65..+70 | readyplayer and michelle both broke, dropped to -69/-71 | rejected |
| `C*d*C^-1` on arm chain only | +45..+63 | +46..+72 | readyplayer -55..-37 | rejected |
| 180 deg about local Y on arm bones | -71..-65 | +67..+76 | others bit-identical | rejected: swaps sides |
| repair `clavicle_l` from mirrored `clavicle_r` | +45..+63 | +47..+73 | - | rejected |
| world-orientation transfer | +65..+70 | +65..+70 | - | rejected |

The pattern is consistent and is the reason none of these ship: the left arm can be brought down, but
only by putting the right arm up, or by damaging `readyplayer`/`michelle`. A local-frame conjugation
redistributes the error between the two arms because the left chain's frame defect is inherited by
everything under it, including the parts the delta is then applied to. Fixing it correctly means
handling the clavicle frame itself rather than conjugating the delta downstream of it, and that is not
yet done.

**Shipped mitigation, and why.** `soldier` is **excluded from `CHARACTER_MODELS`**. Adding a visibly
broken character to raise the model count is exactly what the acceptance criteria forbid, so the crowd
ships two genuinely acceptable human rigs rather than three where one arm stays up. `soldier` remains
in `tests/skin_extent_check.gd` and the B-17/B-19 audits so its geometry stays measured.

**Evidence from the current build.** `game/tests/phase_probe.tscn`, captured from the `game.pck` rebuilt
at this commit: `docs/evidence/milestone2_visual/shot-b21_soldier_phases.png` shows `soldier` at
`Walk_Loop` phases 0 / 0.25 / 0.5 / 0.75 with **both arms held high in every phase**; the matching
`shot-b21_readyplayer_phases.png` and `shot-b21_michelle_phases.png` show both reference rigs with arms
low and swinging. The rendered frame and the numeric guard agree, and both say the rig is still broken.

**New regression guard.** `game/tests/b21_arm_check.gd` measures upper-arm elevation over every walk
clip for every rig on disk and asserts **both arms separately** plus their symmetry. The earlier
version of this investigation measured only the left arm; that is exactly how a half-fixed rig would
have passed. The guard currently reports `B21 RESULT FAIL fails=2` (soldier LEFT raised, soldier L/R
asymmetry 133 deg), which is the honest state and must stay failing until the rig genuinely walks.

**Related, same change.** `xbot` is also excluded, for a different and simpler reason: it is a
stylised balloon-headed android with no facial texture and no clothing geometry, so it is not a human
pedestrian at all. That one is an appearance decision and is asserted by
`SIMTEST soldier_not_in_crowd_raised_arm` / `xbot_not_in_human_crowd`.

---

## B-17 · Native animation clips were silently shrinking characters · CLEARED

**Symptom.** `soldier` measured 1.57 m at rest and 1.10 m while playing `Idle`. Every character
using native clips was being scaled down mid-animation, and the foot-lift measurement read 0.000.

**Cause.** These are non-Unreal rigs. `soldier`'s own clips animate a bone span of **610 rig units
(6.1 m)** on a 1.06 m hips skeleton, so the clip translations are in a different space from the bind
pose. Playing them is not a scale bug in the loader; the data is simply not compatible.

**Fix.** Every model is converted with `--clips .../animation_library/UAL1_Standard.glb`, i.e. the
Unreal-standard clip set is retargeted onto each rig (65/67, 49/49, 65/65, 65/67 joints matched, 43
clips each). After retargeting all four rigs hold their rest height under every clip: xbot 1.60 m,
soldier 1.57 m, michelle 1.37 m, readyplayer 1.64 m, with walk foot lift 0.15–0.19 m and sprint lift
0.54–0.87 m. **Always pass `--clips` with the UAL1 set when converting**; native clips are unusable
on these rigs and must not be "repaired".

## B-18 · Crowd density was measured, not guaranteed, and one district measured EMPTY · CLEARED

**Symptom.** The P5 gate (≥24 animated within 45 m) failed intermittently. Repeated identical runs
produced Violet Mile 22 and Violet Mile 126, Breakwater 17 and Breakwater 50. Worse, six successive
sweeps of the real game each produced exactly ONE district measuring **zero** bound and zero
animated within 45 m — a different district each time — while the registry held 500–800 records.

**Not a measurement artefact.** Standing at Violet Mile with 496 records alive, **none** were in
Violet Mile. The district had been emptied and nothing refilled it.

**Three causes, all in the director's balance logic:**

1. `retention_allowance()` was pumped up by a recent peak population, so a demand change on a busy
   world created hundreds of records and then the allowance fell back; `_relieve_pressure()` then
   deleted the excess **furthest from the player first**. The player is only ever in one district, so
   the other five were always at the top of the eviction order and were drained first.
2. The growth test compared one registry-wide count against one registry-wide target, so "the world
   has enough people" was true while a district had none. No code path ever put them back.
3. `relieve` ran after `regrow` on the same tick, so anything the repair added while the world was
   full was deleted immediately, and the repair was blocked from running at all at the high-water
   mark.

**Fix.** Pressure is now spread across districts: each removal takes one record from whichever
district is furthest **over its own target**, recomputed per removal (distance from the player is
only a tie-break *within* a district). A district repair pass puts back anyone a district is short
of, and when the world is at its high-water mark it moves an unbound record instead of creating one,
via `entity_registry.move_to_district()`, so the record count does not move. Measured after the fix:
36 consecutive district measurements across six sweeps, minimum **28**, typical 40–120. The floor of
24 was not lowered and the gate no longer needs a retry.

**Also fixed here.** Damping measurement-driven growth (`CONSERVATIVE_GROWTH 0.6`, a `% 8` cadence
and a demand epoch so caller-driven growth is still immediate) took view releases from **170+ to
3–14** over the same span, and capacity is now a high-water mark (`peak_held`, `peak_admitted`)
rather than a per-tick reading, which removed the population hunt.

**Residual risk, stated.** The population still settles by tracking a measured per-character cost,
so the figure moves between runs. In the gate the median of a settle window is gated and the worst
sample is printed, so a district that only sometimes reaches the floor stays visible. See B-02 for
why no frame can be shown.

**Evidence that the fix holds, not just that the gate passes.** The gate was temporarily given a
best-of-three retry while the defect was live. After the fix, **12 consecutive single sweeps passed**
(4 interactive + an 8-run background streak), with the worst single district measurement across them
at 28 and typical 40–120. The retry has therefore been REMOVED and stage 11 gates one sweep
directly: a retry would have hidden exactly the bug it was hiding before.

**Not a blocker (measured, so no longer open).** Foot sliding is addressed by selecting clips from
measured ground speed; whether the stride matches at every speed is unverified without rendering.
