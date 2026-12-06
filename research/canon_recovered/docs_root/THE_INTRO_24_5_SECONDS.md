# The intro — 24.5 seconds

Status: **specification and first key frames. Not approved. No motion built yet.**

The intro is a conversation in a kitchen between Marcus and Ruth, and it turns on him not
answering her question. Three lines, and the whole thing is about the fourth beat: the one
where he does not speak.

---

## 1. The canon

| | |
|---|---|
| **RUTH** | *"Are you leaving now?"* |
| **MARCUS** | *"I don't know."* |
| **RUTH** | *"That's the first honest answer you've given me in weeks."* |

Everything below exists to protect those twelve words. The shot list is deliberately
quiet — no camera flourishes, no music swell, no cut on the line. The only violence is
the pause before *"I don't know"*, and the camera must not help him.

---

## 2. The 24.5-second budget

| Time | Duration | Shot | What carries it |
|---|---|---|---|
| **0.0 – 3.0** | 3.0 s | Black. Room tone only: a fridge, rain on a window, a strip light ticking as it warms | Sound. Nothing to look at is a decision, and it buys the audience's attention for free |
| **3.0 – 7.0** | 4.0 s | The strip light stutters on. Marcus in the kitchen doorway, coat already on, keys in hand, backlit from the corridor | The coat is the whole story. He is already gone and has not said so |
| **7.0 – 10.5** | 3.5 s | Ruth at the table, three-quarter, not looking up. Two cups. One is his and it is full | The full cup. She made it before she asked |
| **10.5 – 13.0** | 2.5 s | Ruth, closer. **"Are you leaving now?"** | Delivered without accusation. A question she already knows the answer to |
| **13.0 – 16.0** | 3.0 s | Marcus. He starts to answer twice. **"I don't know."** | 1.4 s of nothing before the line. This is the beat the film exists for |
| **16.0 – 20.0** | 4.0 s | Ruth looks up for the first time. **"That's the first honest answer you've given me in weeks."** | She is not angry. That is what makes it unbearable |
| **20.0 – 21.5** | 1.5 s | Hold on Marcus. He does not move. Cut on his stillness, not on a reaction | Refusing the reaction shot is the whole direction |
| **21.5 – 22.0** | 0.5 s | Black. One beat of room tone | Separation before the idents |
| **22.0 – 23.4** | 1.4 s | **D'Youngs** studio ident | First of the two screens |
| **23.4 – 24.5** | 1.1 s | **LEVERAGE** — the wordmark, then the V holds | Second screen |

**Total: 24.5 s.** Scene 21.5 s, idents 3.0 s.

### Why the scene is 21.5 and the idents are 3.0

The two idents are not decoration, they are the promise that the game starts now. Three
seconds is the shortest that reads as deliberate rather than as a glitch. The scene gets
everything else.

### The 1.4-second silence

From 13.0 to 14.4 Marcus says nothing. On a phone this will feel like a long time, and
that is why it is there — it is the only moment in the intro that costs the player
anything. **If this beat has to be cut for a platform constraint, the intro should be
redesigned, not shortened.** Flagging that now rather than discovering it in the edit.

---

## 3. Camera and light

| | |
|---|---|
| **Format** | 9:16 portrait for the phone, with a 16:9 safe crop for capture |
| **Lens** | 40–50 mm equivalent. Long enough to compress the room, short enough to be in it |
| **Light** | One warm practical: the strip light over the table, 3200 K. Everything else is spill. No fill on Marcus's face at 13.0 — his eyes should go to shadow exactly when he lies |
| **Colour** | Ink `#10171D` shadows, Amber `#E0B77E` practical. The palette is already the light |
| **Focus** | On eyes, both characters. Ruth at 1.2 m, Marcus at 0.9 m for the answer beat only |

The light does the acting. On the question, Ruth is lit and Marcus is not. On the answer,
the strip light is the only thing between them and it is above his eyeline, so his eyes
sit in shadow while she can see him.

---

## 4. What this needs that does not exist

Being blunt about the gap between this document and a finished intro:

| Need | State |
|---|---|
| **Marcus at 90 cm** | **Ready.** Pass three. Hair, eyes, skin normals |
| **Ruth at 1.2 m, three-quarter** | **Partial.** `chef-woman` scan exists at conversational distance. No hair or eye work, which is fine at 1.2 m in profile |
| **The kitchen** | **Does not exist.** No set, no props, no dressing. This is the largest single blocker |
| **The strip light as a practical** | Does not exist |
| **Two cups, one full** | Does not exist |
| **Room tone, kettle, rain, light tick** | The original `call_audio/` is recoverable at `4b6f9f4^` but it was the phone-call package, not room tone. This needs recording |
| **Three lines of voice** | Not recorded. Not cast |
| **D'Youngs ident in motion** | Mark exists, animation does not |
| **LEVERAGE sting** | The original `.wav` is recoverable at `4b6f9f4^`. Not auditioned |

The honest summary: **the intro cannot be shot until the kitchen exists**, and the kitchen
is a set-dressing problem, not a character problem. That is the reason the street pass
comes after this one rather than beside it — the same asset work covers both.

---

## 5. What was rendered for this document

Two key frames of Marcus in the intro's lighting, at the two beats that matter: before he
answers, and after. Same light, same lens, same framing — only the performance differs.
They exist to test whether the lighting idea works at 4K before anything else is built.

See `previews/intro/marcus-before.png` and `previews/intro/marcus-after.png`.

What they prove: the warm practical against an Ink background holds up, and Marcus reads at
90 cm. What they do not prove: anything about the room, Ruth, or motion.
