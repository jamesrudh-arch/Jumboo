# Canon review: what the build has, what the canon asks for, and what I would change

Written against the canon story (`docs/canon/`, the 48-mission six-act structure) and the
code as it stands at `3551f25`. Recommendations only: nothing here changes the canon, and the
canon's own README rules still hold (the brother is unnamed in the audio, Ruth's scene is
last, the knowledge rule is non-negotiable).

## 1. The gap that matters most is not content, it is the loop

The canon's loop is: **phone rings → take a job → buy gear → drive across town → fight or
sneak → escape → return to a city that kept living.**

The build currently has: a warehouse opening, a street you can walk with working controls,
solid buildings and doors, obstacles, wildlife, a day cycle and a map. What it does not have
is a *job* — the HUD objective says "reach the shop" and then there is a wave of hostiles
with no framing. That is a sandbox, not a mission.

**Recommendation: build one complete mission end to end before any second mission.** The
canon already tells you which: **Mission 2, Rent Day**. It is the cheapest possible proof of
the whole loop and it uses only what exists (Ashfield residential blocks, collectors, fists,
one objective, one escape).

A "Rent Day" that is genuinely done looks like this, and every line of it is a small system
the rest of the game reuses:

| Beat | Already in the build | Needs building |
|---|---|---|
| A phone call opens the job | `provisional_call.gd` (voice + caption) | a re-entrant call presenter usable mid-street |
| Three waves of collectors | `street_pressure.gd` | wave definitions per mission instead of per street |
| A neighbour is dragged out (canon complication) | — | a rescue interactable, a timer, a bystander that can die |
| The fight draws a crowd and the crowd calls it in | — | the Heat hook: a witness → patrol → cordon |
| Escape | — | a second objective and a "leave the block" condition |
| Debrief, money, gear | — | a mission result screen and one shop |

That table is the real build order. It is also honest about size: the missing items are four
small systems, not 48 missions.

## 2. The four canon pillars, and what each one needs mechanically

The canon's pillars are Pressure, Cost, "everyone is playing someone", and Earned Power. Two
of the six signature ideas are, as the canon itself says, the ones everything else leans on.
My read, as an engineer rather than a designer, is that only two of the six are expensive —
and they are not the two the canon nominates.

### Leverage Strikes — cheap, and the best first feature after the mission loop

The canon says this is one of the two hardest. It is not. A Leverage Strike is: an enemy
carries a secret, a condition fires (health below a threshold, or the player holds the right
item), time slows for about a second, a prompt appears, and the enemy changes state. Every
part of that already exists in this codebase in another form: `feel.gd` already has time
scaling for hitstop, `enemy_body.gd` already has states, and the phone already has a
presenter. A first version is roughly a day's work and it is the thing that makes the game
*Leverage* rather than a brawler.

**I would build it before the nemesis system, before Heat, before Exposure.** It is the only
mechanic that turns the title into a verb.

### The lying HUD — the expensive one, and I would defer it

This is the one I disagree with the canon about ranking first. A HUD that lies means every
marker, route and warning must be able to be *wrong* in a way the player can detect by
reading the city. That is not a UI feature; it is a second truth model running beside the
first, and it is worthless until the city is dense enough that "read the street instead" is
a real alternative. Build it in Act 4, when there is something to read.

What to do now instead, for about an hour of work: make the objective marker *conditionally*
honest. When the player has no line of sight to the objective and no map data for it, draw it
as a dashed outline rather than a solid diamond. It costs nothing, teaches the player that
markers have states, and is the scaffolding the lie later hangs on.

### Cost — needs one decision, not code

"Every victory costs something permanent" is the pillar that most shapes a player's memory,
and it is the one most likely to be quietly dropped under schedule pressure. It needs a
single data structure now: an `outcome` record per mission (who lived, who died, what was
taken) that the save file keeps and dialogue reads. Ten fields. Writing it after mission 20
means rewriting every mission.

### Earned Power — already partly true, and worth protecting

The street already gets harder as Marcus gets better (`street_pressure.gd` escalates waves),
which is the canon's rule in miniature. The risk is the shop: the moment gear is bought with
money and money comes from waves, the difficulty curve inverts. Keep gear gated behind
Leverage and trainers as the canon says, not behind cash.

## 3. Where the canon is fighting the platform

These are the places I would change the canon, not the code.

**48 missions at 2–3 minutes each is the wrong shape for a phone.** Two minutes is shorter
than a session: a player who opens the game on a bus gets one mission and a loading screen.
The canon's own "pocket missions" idea answers this, but it is listed as an extra. I would
invert it: **make the 48 story missions 4–6 minutes with a hard checkpoint in the middle**,
and keep the 2-minute jobs as the side content. Same total play time, half the friction, and
the checkpoint is what makes a phone session forgiving.

**Six districts as six separated powers is a lot of art for one team.** The canon says the
districts connect by road, which is right. I would go further: build **one district and one
neighbouring district's edge**, and make the other four read as skyline and lighting from the
first. The build already does this well — the glass towers in the distance are doing more
work for "Cinder City" than a fourth walkable street would.

**Twelve named characters before the first mission is playable is the classic failure
mode.** The cast is strong; the risk is that Calloway, Hanlon, Maddox, Lila, Mags and Ruiz all
need to *exist in the world* before any of them can matter. Pick three for Act 1 (the canon's
own structure suggests Nina, Mags, and the unnamed-caller) and let the rest arrive when the
player has a reason to want them.

**"The HUD betrays you" and "the phone rings mid-fight" fight each other on a touchscreen.**
A call overlay during a fight on a 6-inch screen is either unreadable or it blocks the
controls. The canon's Open Line is the better version of the same idea: keep the call audio
running with captions in a corner, never a modal. Worth writing into the bible as a
constraint, because it will otherwise be built as a modal.

## 4. Concrete next steps, in the order I would take them

1. **Mission 2, Rent Day, end to end.** Wave definitions, a rescue interactable, a witness
   that raises heat, a leave-the-block objective, a result screen. This is the vertical slice.
2. **Leverage Strike, first version.** One secret on one enemy, one trigger, three outcomes
   (freeze, flee, turn). Reuse `feel.gd` for the slow.
3. **The outcome record.** Ten fields per mission, written to the save, read by dialogue.
   Do it before there is dialogue to break.
4. **Heat, levels 1–2 only.** A witness, a patrol, a cordon. Stop there until it is fun.
5. **One shop, one trainer.** Mags and the back-alley gym, both already in the canon's Act 1.
6. **Then** the second mission, and only then the second district.

## 5. What I would not do yet

- Exposure's four thresholds. It is a second reputation system and it needs Heat to exist
  first.
- The nemesis system. It needs persistent enemies and a save format; it is a fifth mission
  feature, not a first.
- The Ledger screen. It is a UI over the outcome record in item 3; build the record first.
- Interludes, story packs, online. All of it waits for the loop to be fun once.
