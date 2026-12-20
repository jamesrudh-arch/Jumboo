# Reference Game Audit — what they actually do, and what we take from it

Status: research pass, no code changed. Written after the owner rejected "it looks nothing like
GTA, Sifu, DMC or Mortal Kombat" as a fair reading of the build.

This document studies five shipped games **by system, with numbers**, extracts the transferable
rule behind each, and then states plainly what LEVERAGE has and has not got. It ends with a
ranked upgrade list and an explicit "do not copy this" section.

The point is not to imitate. Sifu's parry window is not our parry window; it is evidence about
what players can perceive and react to, and that evidence is portable. Everything else is ours.

---

## 0. The finding that matters most

Before the reference games: **the game currently has no exit from its own opening.**

`provisional_call.gd` emits `call_completed` at line 137:

```gdscript
func _conversation_finished(_name: StringName) -> void:
	if phase != "conversation":
		return
	phase = "complete"
	call_completed.emit()
```

Nothing anywhere connects to that signal:

```
$ grep -rn "call_completed" game --include=*.gd --include=*.tscn
game/provisional_call.gd:4:signal call_completed
game/provisional_call.gd:137:	call_completed.emit()
```

So the call ends and the process keeps running a static camera over a frozen pose forever. That
is the report "the game just stops there and doesn't move past there", and it is a correct
report. No amount of polish on the opening fixes it; the opening has nowhere to hand off to.

This reframes the whole task. The reference games below all earn their openings because the
opening is a **promise about a loop that already exists**. BioShock's descent works because
Rapture is playable the moment you land. Our opening is currently a promise about a loop that
has not been built.

---

## 1. Sifu — the defence-first grammar

### What it does

Sifu is Sekiro's posture system rebuilt for a brawler, with the crucial inversion in who
regenerates.

- **Structure** is a second bar, starting empty, filling as you absorb hits. Full = guard broken =
  open to a finisher. Enemies have the same bar.
- **The inversion:** the player's structure regenerates reasonably fast; an enemy's regenerates
  *very slowly*. Players can therefore commit to a long fight and work one target out of a crowd
  without the target healing its composure back. This is the single most important number in the
  game, and it is a design choice, not a difficulty setting.
- **Three defensive verbs, and they are not interchangeable:**
  - **Guard** (hold block): safe, structure cost. Absorbs anything except the unblockable.
  - **Deflect** (the *staple*): a generous window, reported up to ~1 second, that **shrinks on
    repeated presses** to punish mashing.
  - **Parry** (the *specific*): tight, reported ~12–20 frames at 60 fps (0.2–0.33 s). High risk,
    interrupts a combo, and with the right upgrade can end a fight outright.
- **Slipping and hopping** (block + back / block + forward) are the dodge reads for high and low.
  They keep you in the pocket, unlike the dash which pulls you out of the fight.
- **Unblockables are colour-coded** (orange glow) and must be avoided, not guarded. The player's
  read is a colour, resolved in a fraction of a second.
- **Environmental coupling:** attacks change by proximity — a bar, a wall, stairs, a held weapon.
  The world is part of the move list.
- Over 160 moves on the protagonist.

### The transferable rules

1. **A staple defence must be forgiving; a specific defence must be tight.** If every defensive
   verb is equally hard, players learn one and never the others. Give them a wide, cheap answer
   and a narrow, expensive one.
2. **Regeneration asymmetry is how you make a long fight readable.** Slow enemy recovery, fast
   player recovery. We invert this at our peril.
3. **Tight windows should shrink under spam.** The window is a skill signal, so its width has to
   respond to how it is being used.
4. **Timeout is the design.** A 0.2–0.33 s read is achievable; anything under ~0.15 s is a coin
   flip on a phone.

### What LEVERAGE takes

Our melee must have **exactly three defensive answers** and they must be different in kind:
a guard (structure cost), a deflect (wide, decaying), and a parry (narrow, huge payoff). Enemies
get a slow-recovering composure bar. No fourth verb until the first three are proven.

### What we must not copy

The aging mechanic, the roguelite rerun structure, and the hard-scripted "door stays locked until
every goon is down". Our street has to breathe; a locked room after every fight is not our game.

---

## 2. Devil May Cry 5 — the fight as a performance

### What it does

- **Style Rank** D → C → B → A → S → SS → **SSS**. It rises on *variety* (different moves,
  weapons, cancels, movement) and **falls when you repeat the same move twice in a row or take a
  hit**.
- **The music is the meter.** Each rank adds layers of the battle track. The player hears their
  own performance rating before they read it.
- **Cancels are the vocabulary.** Jump-cancelling, weapon-swapping mid-string, Dante's four
  real-time styles (Trickster / Swordmaster / Gunslinger / Royal Guard). Skill ceiling is
  effectively unbounded, and the game is clearable at B without touching any of it.
- **Camera and lock-on are the widely criticised part.** Lock-on is required for some moves and
  forbidden for others, target switching is unreliable in a crowd, and reviewers across the board
  cite it as the game's weakest system. Its camera was called the worst in years by at least one
  outlet.
- Level design is the other consistent criticism: "arena to arena", "the back half is the same
  level in different colours".

### The transferable rules

1. **Grade variety, not speed.** A style meter that rewards *doing something different* teaches
   the move list better than any tutorial.
2. **Put the meter in the audio.** This is free and it is the most effective feedback in the
   genre.
3. **The floor and the ceiling must both exist.** Clearable without mastery; endlessly deep with it.
4. **Learn from their failure:** lock-on in a crowd is a solved problem elsewhere. Do not
   reproduce DMC5's version of it.
5. **Arena-to-arena level design reads as cheap**, no matter how good the combat is. Their own
   players say so.

### What LEVERAGE takes

A **style meter without the letter grades** — our version should name a *manner* of fighting, in
the fiction (how the street talks about you), not print "SSS". We take the rule "grade variety and
punish repetition", and the rule "the audio is the meter". We explicitly reject their lock-on and
their arena structure.

---

## 3. Mortal Kombat 11 — the numbers underneath the hits

### What it does

MK11 is the most legible teaching tool in the list because NRS publishes frame data and built a
tutorial around it.

- Every move is **startup → active → recovery**. Recovery is what you cannot cancel out of.
- **Hit advantage** = frames you can act before the opponent can. **Block advantage** = the same
  when blocked. Positive on block = safe pressure; negative = punishable.
- **Frame trap** = leaving a gap smaller than the opponent's fastest startup. Canonical example
  from the community: a +13-on-hit ender into a 17-frame normal, against a 5-frame jab, is a
  guaranteed follow-up — a 5-frame jab cannot get out.
- **Dial-in strings** vs create-a-combo: in MK a string is guaranteed once the first hit lands,
  regardless of hit advantage. Combos are authored, not emergent.
- **Hurtboxes are character data**, and their inconsistency is a live complaint — some avatars
  make core pressure strings whiff for no readable reason.
- **Restands** deny wake-up options and are prized precisely for that.

### The transferable rules

1. **Publish the numbers to yourself.** A move without written startup/active/recovery/hit
   advantage is not a designed move, it is an animation.
2. **Hit advantage is the currency of "did that feel fair".** If the player is hit during what
   looks like their turn, the game is lying.
3. **Hurtbox consistency is a trust issue.** One enemy whose hurtbox disagrees with its silhouette
   poisons every fight with it.
4. **Authored strings beat emergent ones for a brawler.** Our combos should be short, authored,
   and guaranteed — not physics accidents.

### What LEVERAGE takes

We will keep a **frame table per attack** (startup/active/recovery/advantage) in the repo, and
every attack change goes through it. This is the single highest-leverage process change available
to us and it costs nothing but discipline.

---

## 4. Grand Theft Auto V — the city as an argument

### What it does

- The open world was the bulk of production. **Field research trips** across Southern California,
  **Google Maps and Street View projections** of LA to lay out the road network, **census data**
  and documentaries to reproduce demographic spread.
- 49 square miles, deliberately **condensed**: "the essence of what's really there in a city, but
  in a far smaller area". Density of landmarks is far higher than real LA.
- **Time:** 2 real minutes = 1 in-game hour; a full day in 48 real minutes.
- **Light is the thesis.** Art director Aaron Garbut: "The buildings, the people, the cars, the
  architecture, even the smog, it all centers around the sunshine." For the enhanced version they
  added **ambient light pollution over Los Santos at night** that dissipates in bad weather.
- **Density is a dial, not a constant.** A population slider changes pedestrians and cars. Time of
  day shifts *who* is on the street (commuters by day, club-goers and less savoury crowds at
  night) and *what* spawns.
- **Continuity of people:** a pedestrian seen at an East Los Santos bus stop can reappear working
  in the gardens of a Rockford Hills mansion. Sprinklers come on in the morning in wealthy
  Morningwood. These are cheap and they are what makes the city read as inhabited.
- **Vegetation breaks the hard edges.** RDR taught them to add greenery to "break up the hard
  edges [and] straight lines" of the open world.

### The transferable rules

1. **Research the real place, then compress it.** Do not invent a city; sample one and condense.
2. **Light is the identity, not the post-process.** Our night street is dark because we have not
   built its light, not because night is dark.
3. **Density is a dial you tune per district and per hour**, and the *cast* of the street changes
   with the hour.
4. **Cheap continuity beats expensive detail.** The same face in two districts is worth more than
   another shader.
5. **Green breaks concrete.** Even at night, planting softens a street into a place.

### What LEVERAGE takes

Cinder City is a **port city at night**, so the equivalent of Garbut's sunshine is *wet sodium
light and the harbour glow*. We take: a real reference city, condensed; density as a tunable dial;
the night cast ledger (who is out at 02:00 vs 19:00); recurring faces; planting on every street.

---

## 5. The crowd-combat problem (Arkham lineage) — how eight enemies stay fair

This is the system most likely to make or break LEVERAGE, because our street fights are crowds.

### What shipped games do

- **Attack tokens.** A per-target pool of permissions to swing. Industry defaults: **melee 1,
  heavy 1, ranged 2**. No token, no swing — you keep pressure instead of attacking.
- **Engagement slots.** A ring of positions around the target that enemies reserve, so they
  surround instead of stacking on one bearing. A representative implementation uses **6 slots,
  60° apart, refreshed every 0.2 s**, with enemies reserving the nearest free slot.
- **Reissue delay.** A freed slot stays out of circulation briefly so the next attack reads as a
  turn rather than a pile-on.
- **Token stealing.** Doom 2016 let an on-screen enemy steal a token from an off-screen one, and
  force the off-screen attacker to cancel. The player never sees the cancellation, only the
  attack they can read. This is the single cleverest trick in the list.
- **Difficulty is the pool size**, not enemy damage. 1 token = tense, 3 = overwhelming, with no
  brain re-authored.
- **Attack timings:** enemies idle 3.0 s ±0.5 before requesting, and rest 2.0 s after attacking.
  The randomness is what stops it feeling like a queue.
- **Motion warping** pulls the attacker into contact so a lunge never visibly whiffs (Spider-Man).
- The known cost, stated by players: paired-animation free-flow makes it hard to hit *the one you
  meant to* in a crowd, and it fights you when the game asks for precision.

### The transferable rules

1. **The player can track roughly one incoming melee attack.** Encode that once, in a pool, where
   it can be tuned. Everything else is bookkeeping around it.
2. **Tokens fix timing, slots fix space.** One without the other gives you either a pile-on or a
   conga line.
3. **Randomness in the wait, order in the rules.** A ±0.5 s jitter and a first-come race make the
   choreography feel unscripted while staying fair.
4. **Steal from off-screen, never from on-screen.** That is where "it's never unfair" comes from.
5. **Do not copy paired animation wholesale.** Its targeting cost is real. Our answer: tokens and
   slots, but **real hitboxes** for the player's strikes, with warping only on the enemy's lunge
   into contact.

---

## 6. Game feel — the numbers behind "juice"

These are the only concrete figures that matter at 60 fps.

| Effect | Typical | Notes |
| --- | --- | --- |
| Hit-stop, light | 40–60 ms (2–4 frames) | Freeze both parties |
| Hit-stop, heavy | 80–100 ms (5–6 frames) | Beyond ~0.12 s it reads as a stutter |
| Screen shake, light | trauma 0.1–0.3 | trauma² so small hits stay subtle |
| Screen shake, explosion | trauma 0.6–1.0 | Decay in ~4 frames, or it feels seasick |
| Hit flash | 80–150 ms | White on the target |
| Crossfade between locomotion states | 0.10–0.30 s | Under 0.1 s = popping |
| Coyote time | 100–150 ms | Quietly the best accessibility feature there is |
| Input buffer | 100–200 ms | A press made slightly early should still fire |

From Disney's twelve principles, the three that carry weight in games:

- **Anticipation** on the player's attack creates a direct conflict with responsiveness. The
  resolution: **a squash frame at the moment of input, action starts immediately.** The player
  feels the wind-up without waiting for it. Anticipation on *enemies* is unambiguously good — it
  is the telegraph.
- **Follow-through** is implemented as secondary motion: cloth, hair, a settling camera, a
  particle trail that outlives its emitter.
- **Timing is the lever you iterate on most.** 3 frames reads as violence; 12 frames of the same
  move reads as weight.

And the rule that governs all of it: **feel is responsiveness + readability first, juice third.**
Polish on top of lagging controls is paint on a broken machine. Test on grey rectangles.

Accessibility is not optional here: shake and flash belong behind a Reduced Motion setting; hit
stop and slow-mo behind a toggle; buffering and coyote time should simply always be on.

---

## 7. What makes an opening work

Across the best-regarded openings the pattern is consistent, and it is not "a long cutscene".

- **BioShock** shows Rapture, the splicers, plasmids and the Little Sisters in the first ten
  minutes, then hands you a weapon in it.
- **Uncharted 2** opens on a cold open — bleeding, hanging off a cliff — with no explanation.
- **The Last of Us** uses the prologue to state the game's thesis (intimacy, then brutality), and
  the rest of the game keeps that promise.
- **DOOM Eternal** opens in chaos because the game is chaos.
- **Subnautica** uses contrast: a tight lifepod, then an ocean and a crashed ship that dwarf you.

The FTUE literature says the same thing in production language: **lead with the fantasy, not the
interface.** The first ten minutes are a promise, not a tutorial. Strong openings tell players
exactly what they are getting so the ones who want it stay.

### The transferable rules

1. **The opening's job is to state the thesis and then get out of the way.** Ours is: your brother
   is gone and the city took him. The call states it. Then the street must let the player *act* on
   it.
2. **End the opening on a verb, not a fade.** The last beat of an opening should hand the player a
   control they will use for the rest of the game.
3. **Never open with a cutscene you cannot walk out of.** Every opening above hands over fast.
4. **Earn the length.** 24 seconds of phone call is defensible *if* the next thing the player does
   is walk into the rain looking for him.

---

## 8. Where LEVERAGE actually stands

Blunt, system by system.

| System | Reference standard | LEVERAGE | Verdict |
| --- | --- | --- | --- |
| Identity (D'Youngs mark) | Mark plus name, then the title | Mark GLB contains "D'YOUNGS GAMES" but the name sits at y≈0.5 against a camera framed `y∈[-0.95, 5.85]` — effectively bottom-edge, and the owner reports seeing the mark alone | **Fix: reframe, and add the date line** |
| Title reveal | Wordmark plus icon, timed | Wordmark, city line, tagline and icon with staged reveals at 0.9/1.7/2.5 s | Sound |
| The call | A scene, not a test | Real 3D pickup and conversation GLBs, approved 24.4 s audio, sample-accurate caption data, CC toggle | Good bones, **known cut** between pickup and conversation |
| Hand-off after the call | Must exist | **Nothing. No listener on `call_completed`** | **Blocking defect** |
| Street / city | GTA-grade density dial | Web build has a street; Godot build has none | **Missing** |
| Locomotion | Coyote time, buffer, camera lag | `character_motor.gd` and `touch_stick.gd` exist | Unaudited |
| Combat | Three defensive verbs, tokens + slots | None | **Missing** |
| Crowd AI | Token pool 1 melee / 2 ranged | None | **Missing** |
| Style grading | Variety, audio-integrated | None | **Missing** |
| Game feel | Hitstop/shake/flash table | None | **Missing** |
| Frame data | Written per attack | None | **Missing** |
| Voice beyond the call | Full cast | One approved call, 7 lines | Missing |

The honest summary: **the opening is real work and mostly good; the game behind it does not exist
yet.** The owner's comparison to GTA, Sifu, DMC and MK is fair, and the gap is not polish, it is
systems.

---

## 9. Ranked upgrade list

Ordered by how much of the gap each closes per unit of risk.

1. **Exit the opening.** Connect `call_completed` to a real playable state. Nothing else matters
   until the game moves. This is the difference between a demo that stops and a game.
2. **The D'Youngs mark, done properly.** Mark + "D'YOUNGS GAMES" + a rights line, reframed so the
   name is inside the shot, on the same camera as the wordmark. Cheap, highly visible, directly
   requested.
3. **Coyote time, input buffering, camera lag, run/walk acceleration.** Four small changes that
   make the character feel like a game rather than a model being dragged.
4. **Hitstop / shake / flash table wired to one place.** Even with no combat, the locomotion
   landing and the door opening should hit.
5. **Three defensive verbs and the composure bar**, with the frame table written first.
6. **Attack tokens and the slot ring** for crowd fights. One melee token, six slots, ±0.5 s jitter,
   off-screen token steal.
7. **Night light: sodium street lamps, wet-road specular, harbour glow, interior spill.** This is
   our version of Garbut's sunshine and it is what will make screenshots stop looking generic.
8. **Density dial and the night cast ledger.** Who is on the street at 02:00 versus 19:00, and the
   same face in two districts.
9. **Style grading in the fiction**, integrated into the music layers.
10. **The full cast of voices.** The call proves the pipeline works; the rest of the story needs
    the same treatment.

---

## 10. What we are deliberately not copying

- **Sifu's aging and rerun loop.** Our story is one night, and it is linear on purpose.
- **Sifu's locked-room gating.** The street stays open.
- **DMC5's lock-on.** It is the most criticised system in that game. We use slots and soft
  targeting instead.
- **DMC5's arena-to-arena level design.** Their own players call it the weakest part.
- **MK's dial-in combo strings as a combat model.** We take the frame discipline, not the string
  system; our fights are spatial, not 2D.
- **GTA's satirical sprawl and its stroad urbanism.** Cinder City is a compressed port district,
  not a parody of LA's road network.

---

## Sources

Sifu: Steventus, "Deep Design Dive: Sifu"; PC Mag and Polygon reviews; GameSpot beginner's guide;
r/SifuGame parry-frame discussion; PCMag "Why Mastering Sifu's Defensive Gameplay Is So Rewarding".

DMC5: Game Fanatics, PC Gamer, Metro and Gazettely reviews; iTechGuides "Phantom Blade Zero vs
Devil May Cry 5"; The Scientific Gamer; r/DevilMayCry threads on camera and lock-on.

MK11: Kotaku on the tutorial; SuperCombo wiki "Attack Attributes"; Steam and r/MortalKombat
threads on hit advantage and frame traps; EventHubs on hurtbox inconsistency.

GTA V: Wikipedia "Development of Grand Theft Auto V"; AllNightMenu "Idling In Los Santos";
PCGamesN on traffic and pedestrian density; r/notjustbikes on the road network.

Crowd combat: Sidhvi Gandikota, "Free-Flow Melee Combat"; StraySpark "Attack Tokens in UE5";
LGHTS "Making Combat Feel Good"; serfofcinder "Enemy AI Tech Talk" (Doom 2016 token stealing);
GameDev.net tactical circle thread; r/truegaming on free-flow's targeting cost.

Game feel: Egmatic "How to Make Your Game Feel Good"; gamejuice.co.uk "Disney's 12 Animation
Principles Applied to Games"; kellymears.me "Game Feel"; Atthree/GameFeel values table.

Openings: WatchMojo and ScreenRant best-openings lists; game-changr "Stop Teaching, Start
Seducing"; nastyrodent "Onboarding and FTUE Design".

Godot: codingquests.io 3D controller; lc/skills Godot animation performance guidance
(<60 bones mobile, crossfade 0.1–0.3 s, `travel()` only on state change).
