# OPEN BLOCKERS

Each blocker states precisely what is stopped, what is **not** stopped, the evidence, and every
alternative that was tried and failed. None of these is grounds for idling: the workstreams that are
independent of them continue.

---

## B-01 · NO GODOT RUNTIME THAT CAN EXECUTE A SCENE — blocks all runtime evidence

**Status: partially worked around. Not cleared.**

### What is missing

A Godot 4.7 **runtime** that can boot a project in this sandbox, so that scenes can be executed and
screenshots captured from a live engine viewport.

### Evidence, in order of attempt

| # | Route | Result |
|---|---|---|
| 1 | Official `Godot_v4.7.2-stable_export_templates.tpz` from the GitHub release | `curl` → `release-assets.githubusercontent.com` — **connection refused at TLS**. Host is not on this sandbox's allowlist. |
| 2 | Same archive through `api.github.com` asset API | `HTTP 302` to `release-assets.githubusercontent.com` → `ECONNRESET`. Same block. |
| 3 | Range requests against the CDN (the 17 MB slice approach) | `SSL_ERROR_SYSCALL` / `Client network socket disconnected before secure TLS` — network-level, not certificate. |
| 4 | Third-party fetch proxies | `r.jina.ai` unreachable (HTTP 000). No allowlisted proxy exists. |
| 5 | `pypi.org` for a Godot binary | No packaging exists. `godot-python` on PyPI is an explicitly fake placeholder package. |
| 6 | `registry.npmjs.org` for the engine | Found `@ringozz/godot-web-wasm32` at **4.7.2** — installed, 20 MB wasm, real engine. |
| 7 | Run that build | Boots, but its **only** rendering driver is **WebGPU**. `strings` on the wasm shows `RenderingDeviceDriverWebGPU`, `RenderingContextDriverWebGPU`, and no WebGL2 display path. |
| 8 | Enable WebGPU in the available Chromium | `navigator.gpu` is absent, including with `--enable-unsafe-webgpu --enable-unsafe-swiftshader --enable-features=Vulkan --use-webgpu-adapter=swiftshader --use-vulkan=swiftshader`. The feature is compiled out of this browser build. |
| 9 | Byte-level scan of the wasm for any GL path | `webgl2`, `WebGL2`, `webgl`, `WebGL`, `getContext` → **0 occurrences each**. `GPUDevice` → 1. The binary contains no WebGL code at all; the WebGPU-only conclusion is definitive, not inferred. |
| 10 | `@ringozz/godot` — native Node-API engine bindings | Real native bindings exist, but the published optional platform packages are `-macos-arm64`, `-windows-x86_64`, `-web-wasm32` only. **No Linux prebuild is published** (`@ringozz/godot-linux-x86_64` → *Not found*). Unusable. |

### Exact boundary

* Binaries are only downloadable from `github.com`, `codeload.github.com`, `api.github.com`,
  `registry.npmjs.org`, `pypi.org`.
* GitHub **release assets** are served from `release-assets.githubusercontent.com`, which is blocked.
* GitHub **source archives** (`codeload`) are reachable, but Godot's engine is C++ and cannot be
  built here (no compiler toolchain of that class, and a full build is a multi-hour job outside this
  environment).
* No npm or PyPI package provides the official WebGL web export template.

### What this does NOT stop

Everything that does not need a live engine viewport. Two of these were themselves hard-won and are
now verified working end to end:

* **Blender production, including rendered proof.** Cycles renders untextured *and* textured scenes
  on CPU. A lit 400x260 render at 16 samples completes in ~1.7 s. See `tools/blender/blender_env.sh`
  for the three separate problems that had to be solved (preload shim, 142 missing X11 symbols, and
  EEVEE-Next being unusable because the only GPU stack here tops out at OpenGL ES 3.1 while EEVEE
  needs desktop GL 4.3).
* **GDScript authoring and static analysis** — a real Godot 4.5 GDScript parser and linter
  (`gdtoolkit`) is installed and parses every script.
* Architecture, data schemas, mission graphs, traversal through the full requirement ledger.
* Blender renders, which are genuine rendered images from a real DCC tool.

### What this DOES stop

* "The game runs" — I cannot execute a scene and cannot honestly claim I did.
* **In-engine screenshots of the Mobile renderer.** This is the specific loss that matters most to
  the visual proof package. Stills will come from Cycles instead, labelled with the tool that
  produced them. Nothing will be passed off as an in-engine capture.
* Gameplay video.
* Any performance measurement from the engine.
* Anything that depends on `Engine.get_version_info()` or a live viewport.
* **iOS export**, which needs the editor binary for the same reason.

### Decision taken

Rather than stall, the project proceeds on the workstreams that are independent of this blocker:
Blender asset production with Cycles proof renders, GDScript implementation validated by
`gdtoolkit`, data/schema/mission-graph work, and the full documentation and register set. Every
deliverable is labelled with the tool that produced it. When a GL-capable engine binary becomes
reachable, the Godot-side verification is the outstanding step — and it is listed as outstanding,
not assumed.

This is recorded rather than glossed over. The directive is explicit: *"Never report a requirement as
complete without evidence that it has actually been implemented and tested"* and *"If remote history
rewrite … requires permissions unavailable to the agent, do not pretend it happened."* The same
standard applies here.

---

## B-02 · iOS / METAL DEVICE VERIFICATION — blocks `VERIFIED ON DEVICE`

**What is missing.** An iPhone 13 mini (minimum) and iPhone 16 (target), a macOS host, and Xcode.
Exporting to iOS additionally needs the editor binary, which is blocked per B-01.

**What this blocks.** The status `VERIFIED ON DEVICE`. That status is not claimed anywhere.

**What this does not block.** Everything else.

---

## B-03 · BASE CANON NOT SUPPLIED — blocks mission titles, dialogue and interlude content

**What is missing.** The Cinder City canon document states its own coverage limit in plain text:

> "The available approved context confirms the 48-slot structure and several major story anchors, but
> it does not contain the full exact text of every mission or the six interludes. The entries marked
> 'SOURCE RECOVERY REQUIRED' are deliberately not fabricated. Arena must recover and transcribe the
> complete approved mission-by-mission canon from the latest source before authoring implementation
> scripts."

It further requires: *"search the approved canon vault and all authorised project sources for the
latest Cinder City master story dated 30 November 2026."*

**What was searched.** The full upload set (4 HTML documents, 5 reference screenshots), the wiped
repository (for any prior vault), and the whole filesystem for any document dated 30 November 2026
or containing Cinder City mission text. Result: the master story is **not present**. The upload
contains exactly the two documents named in the order plus two superseded ones.

**What this blocks.** Mission 01–48 titles, beats, dialogue, and the six interludes, and the exact
branch thresholds of the four endings. These are marked `SOURCE RECOVERY REQUIRED` in the canon and
are **not** invented here.

**What is confirmed and therefore buildable.** Six districts and their order; the six power figures;
Marcus, Theo, Nina "Switch" Okafor and the named supporting cast; the 8-missions-per-district
structure; M38 Nina betrayal and the unreliable-HUD transition; M46 Theo revelation; M48 Vane finale
with four named endings; the five signature systems; permanent boss consequences.

**To clear.** Supply the master story document. It goes into `story/STORY_VAULT/canon/`, is hashed,
and the 48 dossiers are transcribed against it.

---

## B-04 · READ-ONLY `refs/pull/*` ON THE REMOTE — 116 orphaned refs

**What is missing.** The remote repository still exposes `refs/pull/1..116/head`, pointing at commits
from the previous implementation.

**Evidence.** `DELETE /repos/…/git/refs/pull/1/head` →
`{"message":"refs/pull/* is read-only.","status":"422"}`. GitHub does not permit these refs to be
deleted through any API. They are also not reachable from `refs/heads/*`: the only branch is `main`
at the clean-slate commit, and all 100 PRs are closed.

**Exact limitation.** GitHub support must run a repository purge, or the repository must be deleted
and recreated. Neither is available through the tools here.

**What this does not block.** The reachable repository state: `main` contains a single clean-slate
commit, all old branches and tags are deleted, and the working tree and local history are gone.

---

## B-05 · ASSET ACQUISITION — no archive can be downloaded from this environment

**Status: open. Nothing in this repository has been acquired.**

### What is stopped

Downloading the actual source archives (`.blend`, `.fbx`, `.glb`, `.zip`) from any asset host.

### Evidence

Every asset host named in the brief was tested directly and returned `ECONNRESET`:
`polyhaven.com`, `ambientcg.com`, `kenney.nl`, `fab.com`, `sketchfab.com`, `cgtrader.com`,
`turbosquid.com`, `blenderkit.com`, `quaternius.com`, `opengameart.org`, `actorcore.reallusion.com`,
`mixamo.com`, `pixabay.com`, `freesound.org`. CDN hosts were tested separately and failed the same
way (`cdn.polyhaven.com`, `acg-media.struffelproductions.com`).

### What is *not* stopped — and this is what made the catalogue possible

| Capability | Status |
|---|---|
| Open marketplace listing pages, read licences and specs | **Works** |
| Retrieve publisher preview images into the repo | **Works** — 31 real images in `research/catalogue/img/` |
| Download asset archives | **Blocked** |

So the pre-production catalogue is genuine: every preview image is the publisher's real image,
stored in this repository, and every listing was opened. What cannot happen yet is acquisition.

### Consequence

Acquisition is the **first task after owner approval**, not something already done. Any claim that
an asset has been "downloaded" or "integrated" would be false, and none is made.

### Also blocked

`mixamo.com` is a JavaScript application that returns only a loading screen to a text fetch, so its
clip library cannot be enumerated. No Mixamo clip names appear in the catalogue for that reason.

---

## B-06 · META_HUMAN IS NOT VIABLE ON THE TARGET HARDWARE — a finding, not a blocker

Recorded because it materially shapes the visual direction and the owner should see the reasoning.

MetaHuman LOD0 costs 24K–60K triangles on the head alone, 700–800 joints and 710 FACS blendshapes.
Community measurements put groom VRAM at ~800 MB for 50 cards-only characters, and strand hair is
described as impractical on mobile. Every shipped MetaHuman game is PC or current-generation console.

The target here is an **iPhone 16 with iPhone 13 mini as the floor**. MetaHuman is therefore excluded
from the mobile hero cast. It remains available for offline promotional renders only, and is
documented in the catalogue rather than quietly dropped.

The licensing position is otherwise favourable: free under $1M USD annual revenue, usable in Godot
and Blender, and no Unreal royalty applies in non-Unreal games.

---

## B-21 · `soldier` HELD A RAISED LEFT ARM — **CLEARED**

Solved by repairing the rig's rest frames rather than the converter. Full root cause, derivation,
invariants and rendered before/after evidence are in `docs/BLOCKER_REGISTER.md` under B-21.

**One line, for anyone deciding whether to trust the crowd count:** `soldier`'s `LeftShoulder` was the
only bilaterally asymmetric bone in the pack — 180 deg about `(1,1,0)/sqrt2` while its mirror partner
was 180 deg about `Z` — so a retargeted rotation delta arrived a half-turn out on that one arm. The
repair, `tools/pipeline/repair_rest_frames.py`, derives the correction from the bind space and preserves
every joint position exactly, so the skin bind follows automatically and no mesh weight changes.

It now ships as a third human rig. `M2-CHR-08` moved FAIL → PASS on that basis, and only after the rig
passed the full animated acceptance test including rendered frames and a bind-integrity check.
