# The intro: what is actually built, and what I got wrong

![What exists](previews/intro/intro-what-exists.png)

This document replaces `THE_INTRO_24_5_SECONDS.md`, which was **wrong**.

**Correction to an earlier version of this file.** I first wrote here that Ruth, the counter
and *"Are you leaving now?"* did not exist anywhere in the project. That was itself wrong.
They are real canon — **Ruth Vale, Marcus's mother, food counter** — and the scene is real.
My error was **placing it in the intro**. It is the **final scene, M11 "The Cost"**, and it
deliberately bookends the opening phone call.

So: the person and the line are yours. The kitchen, the two cups, the 24.5-second placement
and the claim that it was the opening were mine, and they were wrong.

The real intro was in the git history the whole time, and I never looked.

> For the full canonical order, see **`docs/THE_PIPELINE.md`**. For the story bible,
> `docs/canon/`.

---

## What the intro actually is

A **phone call**. Marcus is alone. The phone rings on a bench, answers itself, and his
brother — unnamed throughout — tells him someone is following him.

It is **24.36 seconds** of dialogue, sample-accurate, and it is already built and approved:

| Speaker | Line |
|---|---|
| Marcus | Hey. You all right? |
| Brother | Marcus, listen to me. I think someone's following me. |
| Marcus | Where are you? |
| Brother | I don't know. I thought I lost them, but they're here. Marcus, don't come looking for me. |
| Marcus | What? Tell me what you can see. I'll come get you. |
| Brother | Wait. Someone's at the door. I have to go. |
| Marcus | No, wait. Stay on the line. Hello? |

Recovered to `brand/intro/call_audio/`: seven separate WAVs, the assembled
`first_call_preview.wav` (24.36 s), and `dialogue_timeline.json` with a sample boundary and
a SHA-256 per line. The README records that **you approved this dialogue and these two
voices**. It has never been presented back to you since.

## The order you set, intact

> studio identity → title/reveal → roughly 30-second cinematic → **automatic voiced phone
> call with visible pickup** → warehouse → city

Recovered verbatim from `brand/intro/README.md`. Two things in it matter more than anything
in my invented version:

1. **The call is automatic.** It starts and is answered **without a mandatory tap**. The
   red and green circles on the screen are a prop detail, not an interaction.
2. **The pickup is visible.** You asked for the phone to actually be picked up before the
   scene was approved. That request is still open.

---

## What was lost, and what I recovered

The clear-out commit `4b6f9f4` deleted `brand/intro/` — 36 files, 370 MB. Most of it is
recoverable from git; the previews are not, because they only ever lived outside version
control.

Recovered and now in the repo:

| What | Why it matters |
|---|---|
| `call_audio/` (9 files) | the approved performances, the timeline, the per-line hashes |
| `mocap_research/` (6 files) | CMU 80_25/80_26 etc., the motion the conversation was built on |
| `phone/incoming_call_study.blend` | the approved phone design, renderable |
| `phone/incoming_call_motion.blend` | the approved 3 s ring/vibration study |
| `phone/connected_call_study.blend` | the answered-call screen |

Still recoverable but not restored (370 MB total against a 128 MB patch budget): the nine
large studies — `cinematic_shot_study`, `call_reaction_study`, `mouth_motion_study`,
`conversation_motion_study`, the two `table_pickup_*` experiments,
`environment_phone_at_ear_study`, `phone_at_ear_study`. Any of them can be pulled back
individually from `47051ac`.

**The previews are gone from git entirely.** No `docs/previews/intro/*.mp4` existed in any
commit. Nobody, including you, can look at the intro as it stood — only the assets survive.

---

## What the phone looks like

Rendered from the recovered approved scene at 860×1150, 64 spp. **BROTHER · Mobile ·
INCOMING CALL**, with the decline and answer circles and *"Incoming voice call"*.

This is the one part of the intro that is genuinely finished as a design. It has simply
never been shown to you in this conversation.

---

## The pickup, honestly

You asked for the pickup and it has never been delivered. The history documents five
attempts that all failed, and the README is unusually blunt about each:

- the hand pressed onto the display instead of gripping the sides;
- 135 thumb and 40 index vertices ended up **inside** the phone box;
- the free arm stayed in an A-pose;
- a later fit put **1,852 left-hand vertices through the tabletop**.

I rebuilt it from scratch rather than reusing those, and I found the reason they all failed,
which none of the earlier notes identified:

**The hand mesh cannot close far enough to grip a phone.**

Measured on the actual mesh — 31,005 edges in the right hand, across five curl amounts:

| Curl | Worst edge stretch | Edges over 1.5× | % edges damaged |
|---|---|---|---|
| 0.2 | 1.34× | 0 | **0.00%** |
| 0.4 | 1.71× | 11 | **0.04%** |
| 0.6 | 2.10× | 88 | 0.28% |
| 0.8 | 2.65× | 172 | 0.55% |
| 1.0 | 3.43× | 267 | 0.86% |

At the closure a grip actually needs — around 1.0 — the knuckles tear open. The rendered
close-up shows black gaps through every joint. This is not a posing problem and no amount
of angle-searching fixes it: **it is the skinning**. The approved source is a Grab3D model
rigged automatically, and auto-rigs do not carry correct finger weights.

The delivered diagnostic reaches the phone and lands three fingertips within 3–4 cm of the
edge, with the deepest penetration at 0.4 cm and the curl held at the 0.45 limit so the
mesh holds together. **It is not a grip.** The fingers hang over the long edge and the
thumb does not oppose. I am not going to call that finished, because you would see it
immediately and you did last time.

### What fixing it actually requires

1. **Correct finger weights** — repaint the hand so each phalanx owns its vertices. This is
   the real fix and it is a day of weight painting, not an afternoon.
2. **Or** swap the hands for a rigged pair with production weights and hide the originals
   under the cuff.
3. **Or** shoot the pickup where the hand is behind the phone body, and accept it.

---

## The regressions I found while doing this

These are worse than the missing intro, because they were silently destroying work:

1. **`marcus_sculpted.glb` and `marcus_hair_groomed.glb` have zero vertex groups.** The
   167,662-vertex body is in both, but the skinning was dropped on export. **Marcus cannot
   be posed from either file.** Only the source still has its 54 groups. Restored as
   `assets/characters/marcus/marcus_rigged.glb`.
2. My own `THE_INTRO_24_5_SECONDS.md` was fabricated, as above. Removed.
3. `docs/previews/scans/street-material-test.png` was deleted by a stray command and has
   been restored.

## What is still missing from the intro

- the pickup, for the reason above;
- any rendered motion — the approved studies exist as `.blend` but **no video survives**;
- lip sync (the source has no face bones or shape keys at all);
- the 30-second cinematic body around the call;
- the title reveal that follows it.

## The honest position

The intro is **not close to done**. What exists is: approved dialogue, an approved phone
design, approved motion direction, and five documented failed pickup attempts. What does
not exist is a single moving frame anyone can watch.

The next move that actually advances it is the finger weights, because every remaining step
— pickup, hold, the call playing over it — sits behind that one blocker.
