# The five decisions, recorded

Your answers, and what each one changes. Recorded so they stop being questions.

---

## 1. Engine: **Godot**

**Locked.** The web build (`game_web/`) is retired as a product; it stays in history only as
a reference for combat maths that were already simulated.

This is the right call for realism, and for a specific reason worth writing down: Godot 4
has a **Forward+ / Mobile renderer pair with real PBR**, and from 4.4 it has a **Metal
backend on Apple platforms** rather than routing iOS through MoltenVK. The web build could
never reach the material and lighting quality in `assets/materials/curated/` because WebGL
cannot carry it. Godot can.

The Godot project is restored to `game/` — 30 files, 39 MB, from commit `5681647`. It
already contains:

| File | What it does |
|---|---|
| `main.tscn` / `main.gd` | the identity opening: D'Youngs → LEVERAGE → establishing shot → call |
| `studio_intro_3d.gd` | the title sequence |
| `provisional_call.gd` / `.tscn` | the automatic call: ring, pickup, cut, 24.36 s dialogue |
| `locomotion/character_motor.gd` | the movement base |
| `locomotion/touch_stick.gd` | the touch stick |
| `tests/` (7 files) | smoke tests for identity, motor, touch, call timing, captions |
| `assets/intro/*.glb` | the pickup and conversation, as real skinned animation |

**And it has been seen running on your phone.** The README records that the revised opening
displayed correctly on the device after the grey-screen fix. That makes it the only part of
this project with a confirmed device run.

Two things to fix before building on it:

1. **Mobile renderer is set, resolution is 1280 × 720.** That has to come up (see §4).
2. **Project is Godot 4.4-era and was opened in Xogot.** Confirm the engine version before
   adding systems, because `AnimationTree` and rendering behaviour differ across 4.x.

---

## 2. Voice: **actors if possible, otherwise TTS + subtitles**

**Decided.** The plan, in cost order:

| Tier | Who | How |
|---|---|---|
| 1 | **Marcus** and **Ruth** | real actors if the budget allows — they carry the two bookend scenes |
| 2 | **Eli (the brother)** | actor or a high-tier TTS; 7 lines only |
| 3 | the remaining five speaking characters | TTS + subtitles |
| 4 | everyone else | subtitles |

**Non-negotiable:** subtitles ship for **every** line regardless of which tier it lands in.
Canon already requires scalable subtitles and readable captions with sound off. Voice is an
enhancement layer on top of text, never the only carrier.

**What this means technically:** the dialogue runtime must treat a line as data —
`{speaker, text, audio_id, optional_choice, optional_state_change}` — where a missing
`audio_id` renders the text and does not fail. That is already how `call_caption_data.gd`
works, so this is extension, not a rebuild.

**Licensing rule that stands:** no raw Mixamo FBX in the repo; no account that has to be
bypassed; TTS must be a commercial-use tier.

---

## 3. Devices: **iPhone and Android**

**Decided.** Two real constraints follow, and they are different:

| | iPhone | Android |
|---|---|---|
| Backend | **Metal** (Godot 4.4+) | **Vulkan** 1.0+ |
| Thermal | aggressive throttling after ~10 min | varies wildly by chipset |
| Safe area | notch / Dynamic Island, bottom home bar | punch-hole / gesture bar |
| Input | haptics via `Input.vibrate_handheld` | haptics, quality varies |

**Consequences for the design:**

1. **One layout, two safe areas.** Both must be tested, not assumed. The UI is anchored to
   safe-area insets, never to absolute pixels.
2. **Thermal is a real system.** A 4K-asset city will throttle. Dynamic resolution scaling
   is not optional, it is a shipping requirement.
3. **Haptics are a table, not a constant.** Canon already specifies the table — launcher
   1.0, silenced pistol 0.20, **zero past 30 m** — so distance-attenuated rumble is already
   designed.
4. **Android is the wider spread.** Test on a mid-range device, not a flagship, or the
   floor is unknown.

---

## 4. Resolution: **my recommendation**

You asked me to recommend. Here it is, plainly.

**"4K" cannot mean native 3840 × 2160 on a phone, and it should not.** No reference game
does it — not GTA V, not Genshin, not the games in `LEVERAGE_reference_game_audit.md`. A
phone panel is 1170–1440 px wide. Rendering 3840 wide means rendering 6–10× the pixels it
will actually display, and paying the thermal bill for detail nobody can see.

What "4K" should mean, and what I recommend:

| Layer | Recommendation |
|---|---|
| **Assets** | **True 4K.** 4096² textures for hero surfaces, 2048² for everything else, high-poly meshes, real PBR. This is where "4K quality" is real and visible |
| **Internal render** | **1080p–1440p**, dynamically scaled between a floor and a ceiling based on measured frame time |
| **Upscale** | temporal upscale to the device panel; **MetalFX** on iOS, **FSR 3.1** on Android, where available |
| **Cinematics** | render at **4K** — the intro is pre-computed and can afford it |
| **UI** | vector/scaled, always native panel resolution, never a texture |
| **Target** | **30 fps locked** for the world, 60 for menus, with a hard thermal watchdog |

**Why this is the honest answer and not a compromise:** the thing that makes a frame look
4K is *material fidelity and lighting*, not pixel count. The street test in
`docs/THE_STREET_AND_THE_FIFTEEN_CATEGORIES.md` proved that — real 2K PBR under a real HDRI
read as photographic at 1920 × 1080 while low-poly geometry at any resolution read as a toy.
Push the assets to 4K and keep the render sane, and it will look like the bar. Push the
render to 4K and keep the assets thin, and it will look like a phone straining.

I will build to 1440p internal with a 1080p floor, and we tune on your hardware.

---

## 4b. The unseen party: **stays unseen** (owner, this turn)

The entity above Rusk and Pavel is deliberately unidentified. The owner does not know who
it is and does not want to. Rules that protect it are in `docs/THE_UNSEEN_PARTY.md`.

M10 resolves Eli's release and every personal betrayal; it never reaches the party above.
M11's unanswered phone call is the mystery's final form, and it was already written that way.

---

## 5. Is the story complete?

**No.** It is roughly **a third written**, and I will give you the exact accounting in
`docs/THE_STORY_STATE.md` rather than a summary.

The short version: four of eleven missions have full scene-by-scene scripts with verbatim
dialogue. Seven exist as one-line summaries. The six-act structure is asserted in three
documents and **never mapped to the missions**. And none of the eleven exists as a playable
scene.

---

## What is now unblocked

With Godot locked, the build order in `docs/THE_PIPELINE.md` can actually run:

1. **Marcus's hand weights and face rig** — blocks every intro frame
2. intro beats B1–B3, B5, B7 — the unblocked ones
3. the warehouse
4. intro complete, end to end
5. menu + the whole feel layer, on device
6. Hearthline to the 4K bar
7. living layer + M01 playable
8. remaining districts, missions, cast

Stage 1 starts now. It needs no further decisions.
