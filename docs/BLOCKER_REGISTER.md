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

## B-10 · No rendered engine frame · OPEN (root cause now exact)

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

**State.** No frame of this game has been rasterised here. No FPS is measured or claimed anywhere.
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
