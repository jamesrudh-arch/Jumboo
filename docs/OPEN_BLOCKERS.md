# OPEN BLOCKERS

Every blocker is stated with what it stops, what it does **not** stop, and exactly what would
clear it. Nothing here is an excuse to idle.

---

## B-01 · CANON DOCX NOT RECEIVED — clears story/mission authoring only

**What is missing.** Mandate 02 names "the LEVERAGE Full Canon Story and Level Pipeline DOCX"
as the story and mission authority. It was not attached to this order. The upload contained
`LEVERAGE_ARENA_ULTIMATE_PRODUCTION_CONSTITUTION.html` and five owner review screenshots.
A filesystem-wide search for `*.docx` returned nothing.

**What this blocks.** Mission identity, mission sequence, character names beyond the two
already in the owner's own Constitution and screenshots, dialogue content tied to canon,
character fates, clue design, twist reveal timing, the ending, and credits.

**What this does not block.** Mandates 01, 03, 04, 05 (original world), 06 (the constrained
starting position, which the Constitution itself specifies), 07, 08, 09, 10, 11, 12, 13, 15,
16 (mechanics), 17 (weapon production pipeline), 18, 19, 20, 21, 25, 26, 27, 28, 29, 30, 31,
32, 33, 34, 35. That is the overwhelming majority of the build.

**How work proceeds.** Everything canon-independent is built to production standard now. Where
a mission needs canon, the slot is built and left labelled `PENDING CANON` with a real
data-driven mission graph behind it, so dropping the canon in is authoring content, not
building a system.

**To clear.** Attach the DOCX. It lands in `story/STORY_VAULT/`, gets hashed, and the
traceability matrix is built against it.

---

## B-02 · NO PHYSICAL iOS DEVICE — blocks `VERIFIED ON DEVICE` only

**What is missing.** Mandate 30 requires iPhone 13 mini (minimum) and iPhone 16 (target) device
verification with iOS/Metal export, heat, battery and frame pacing measured on hardware.

**What this blocks.** The status `VERIFIED ON DEVICE` for any requirement. That status is not
claimed anywhere in this project.

**What this does not block.** Everything else. The game runs on the Godot 4.7 mobile renderer
and is measured in this environment: build size, load time, per-frame cost, draw calls,
instance counts, memory, texture budget. Those numbers are recorded as desktop-CPU-renderer
measurements and are labelled exactly that way. A requirement can reach `VERIFIED` by its
functional test; device status stays open and unclaimed.

**To clear.** A macOS host with Xcode and a connected device. The export preset and build
script are produced here so the device run is a matter of running them.

---

## B-03 · SOFTWARE RASTERISER, NOT A GPU — constrains capture, not the game

**Measured.** With the full asset library resident, the engine renders at **5–10 s per frame**
under the headless SwiftShader rasteriser. The framebuffer-readback capture path stalls after
roughly three frames while the page's wall clock keeps running.

**What this blocks.** Bulk in-game photography at 640×360 and above, and long unedited video
captures, at the framing a released game would use.

**What this does not block.** Renders at reduced resolution, isolated showcase scenes, and the
game's own logic, which is measured by log and by test rather than by pixel. Every screenshot
in `docs/evidence/` states what produced it.

**To clear.** Any GPU-backed environment, or a native Godot binary rather than the web build.

---

## B-04 · iOS EXPORT PRESET — needs a macOS build host

**What is missing.** `godot` CLI is not installed here; the engine is present as a **web export
template** (4.7.2) which is what every build and screenshot in this repository was produced
with.

**What this blocks.** Producing a `.ipa`. Mandate 30's iOS/Metal verification.

**What this does not block.** The Godot project itself is a normal 4.7 project; it opens in any
4.7 editor. Build scripts for all three targets (`web`, `ios`, `android`) are written and
committed.

**To clear.** A setup with the Godot 4.7 editor binary plus the iOS export template.
