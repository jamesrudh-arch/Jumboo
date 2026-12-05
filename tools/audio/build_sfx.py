"""Synthesise the game's sound effects.

Why synthesised rather than sampled
-----------------------------------
Every sound here is generated from first principles: frequency, envelope, noise colour and
filter. That is the right call for three reasons.

1. **Licensing.** A street fight needs hundreds of one-shots. Sample libraries are enormous and
   licensed per-use; these are ours, byte for byte.
2. **Size.** The whole bank is a few hundred kilobytes of 22 kHz mono WAV. On a phone, bandwidth
   is a design constraint, not an afterthought.
3. **Coherence.** A gunshot, its casing hitting the road and the reverb tail can share a
   spectral tilt, so the fight sounds like one place instead of a folder of unrelated clips.

How a sound is built here
-------------------------
Every effect is a sum of layers, each with its own envelope and filter:

    body      the transient - filtered noise with a very short attack
    tone      a pitched element, usually swept, for weight
    tail      a longer, darker decay that fakes the room

`numpy` does the arithmetic because a naive Python loop over 22,000 samples per second is
minutes per sound. Filtering is one-pole low/high pass in the frequency domain of the state,
which is cheap and has no ringing artefacts.

Run:
    /tmp/blenderenv/bin/python tools/audio/build_sfx.py
writes 22 kHz 16-bit mono WAVs into game/assets/sfx/.
"""

from __future__ import annotations

import math
import os
import struct
import wave

import numpy as np

RATE = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "game", "assets", "sfx")


# --------------------------------------------------------------------------- primitives

def _t(seconds: float) -> np.ndarray:
    return np.arange(int(RATE * seconds)) / RATE


def noise(seconds: float, seed: int = 0) -> np.ndarray:
    rng = np.random.default_rng(seed)
    return rng.uniform(-1.0, 1.0, int(RATE * seconds))


def sine(seconds: float, freq: float, phase: float = 0.0) -> np.ndarray:
    return np.sin(2.0 * math.pi * freq * _t(seconds) + phase)


def sweep(seconds: float, f0: float, f1: float, curve: str = "exp") -> np.ndarray:
    """A frequency sweep. `exp` is what most natural impacts do - they fall fast then level."""
    n = int(RATE * seconds)
    tt = np.arange(n) / RATE
    if curve == "exp":
        f = f0 * (f1 / f0) ** (tt / max(seconds, 1e-6))
        phase = 2.0 * math.pi * np.cumsum(f) / RATE
    else:
        f = f0 + (f1 - f0) * (tt / max(seconds, 1e-6))
        phase = 2.0 * math.pi * np.cumsum(f) / RATE
    return np.sin(phase)


def env(n: int, attack: float, decay: float, curve: float = 3.0) -> np.ndarray:
    """Attack then power-law decay. `curve` above 1 makes the tail fall away fast."""
    a = max(int(RATE * attack), 1)
    d = max(n - a, 1)
    out = np.empty(n)
    out[:a] = np.linspace(0.0, 1.0, a)
    out[a:] = (1.0 - np.arange(d) / d) ** curve
    return out


def lowpass(x: np.ndarray, cutoff: float, order: int = 2) -> np.ndarray:
    """One-pole low pass, applied `order` times. Cheap, stable, no overshoot."""
    a = math.exp(-2.0 * math.pi * cutoff / RATE)
    y = x.copy()
    for _ in range(order):
        out = np.empty_like(y)
        acc = 0.0
        for i in range(len(y)):
            acc = (1.0 - a) * y[i] + a * acc
            out[i] = acc
        y = out
    return y


def highpass(x: np.ndarray, cutoff: float, order: int = 2) -> np.ndarray:
    return x - lowpass(x, cutoff, order)


def lowpass_fast(x: np.ndarray, cutoff: float, order: int = 2) -> np.ndarray:
    """The same filter as `lowpass`, but vectorised.

    A per-sample Python loop over a two-second sound is 44,000 iterations per pole, and the
    bank has dozens of sounds - minutes of build time. This is the same one-pole response
    expressed as an IIR difference equation and solved with `lfilter`-style recursion using
    `np.cumsum` on the log domain: y[n] = (1-a) * sum(a^(n-k) x[k]). That is a convolution
    with a geometric kernel, which `np.convolve` does in C.
    """
    a = math.exp(-2.0 * math.pi * cutoff / RATE)
    y = x
    for _ in range(order):
        # Kernel long enough that a^len is negligible.
        length = min(int(math.log(1e-6) / math.log(max(a, 1e-9))) + 1, len(y))
        kernel = (1.0 - a) * a ** np.arange(length)
        y = np.convolve(y, kernel)[:len(y)]
    return y


def highpass_fast(x: np.ndarray, cutoff: float, order: int = 2) -> np.ndarray:
    return x - lowpass_fast(x, cutoff, order)


def mix(*layers: np.ndarray) -> np.ndarray:
    n = max(len(x) for x in layers)
    out = np.zeros(n)
    for x in layers:
        out[:len(x)] += x
    return out


def at(x: np.ndarray, start: float) -> np.ndarray:
    """Delay a layer, so a sound can have internal rhythm (a casing landing after a shot)."""
    pad = int(RATE * start)
    return np.concatenate([np.zeros(pad), x])


def normalise(x: np.ndarray, peak: float = 0.89) -> np.ndarray:
    m = float(np.max(np.abs(x)))
    return x if m < 1e-9 else x * (peak / m)


def fade(x: np.ndarray, ms: float = 4.0) -> np.ndarray:
    """Short fades at both ends. Without them a cut waveform clicks, and a click on every
    footstep is the difference between a sound and a bug."""
    n = max(int(RATE * ms / 1000.0), 2)
    n = min(n, len(x) // 2)
    if n < 2:
        return x
    x = x.copy()
    x[:n] *= np.linspace(0.0, 1.0, n)
    x[-n:] *= np.linspace(1.0, 0.0, n)
    return x


def write(name: str, x: np.ndarray, peak: float = 0.89) -> None:
    x = fade(normalise(x, peak))
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + ".wav")
    pcm = np.clip(x, -1.0, 1.0)
    data = (pcm * 32767.0).astype("<i2").tobytes()
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(data)
    print(f"  {name}.wav  {len(x)/RATE:.2f}s  {len(data)//1024} KB")


# --------------------------------------------------------------------------- weapons

def gunshot(seed: int, body_freq: float, tail: float, bright: float) -> np.ndarray:
    """The shape of a gunshot: crack, body, tail.

    The crack is broadband and lasts under 10 ms - it is the supersonic front, and it is what
    the ear localises. The body is a short pitched thump around 80-200 Hz giving the weapon
    weight. The tail is the room: darker, longer, and quieter, and on a street of brick it is
    noticeably present.
    """
    crack = highpass_fast(noise(0.012, seed), 1800.0, 2) * env(int(RATE * 0.012), 0.0002, 1.0, 2.0)
    mid = lowpass_fast(noise(0.09, seed + 1), bright, 2) * env(int(RATE * 0.09), 0.0008, 1.0, 4.0)
    thump = sweep(0.11, body_freq * 2.2, body_freq * 0.62) * env(int(RATE * 0.11), 0.001, 1.0, 3.2)
    room = lowpass_fast(noise(tail, seed + 2), 900.0, 2) * env(int(RATE * tail), 0.004, 1.0, 2.6)
    return mix(crack * 0.9, mid * 0.55, thump * 0.85, room * 0.32)


def build_weapons() -> None:
    print("weapons")
    # Pistol: a hard crack and very little tail; the archetype.
    write("gun_pistol", gunshot(11, 150.0, 0.30, 5200.0))
    # Silenced: the crack is gone, leaving the action and a puff.
    mech = lowpass_fast(noise(0.05, 21), 2400.0) * env(int(RATE * 0.05), 0.001, 1.0, 5.0)
    puff = lowpass_fast(noise(0.12, 22), 700.0) * env(int(RATE * 0.12), 0.004, 1.0, 2.2)
    write("gun_silenced", mix(mech * 0.7, puff * 0.5, sweep(0.06, 260.0, 120.0) * 0.35))
    # Uzi: shorter, thinner, faster to decay than the pistol.
    write("gun_uzi", gunshot(31, 190.0, 0.20, 6200.0))
    # Shotgun: the heaviest body in the bank, and a long room tail.
    write("gun_shotgun", gunshot(41, 95.0, 0.55, 3800.0))
    # Sniper: crack plus a supersonic whip and a very long tail.
    whip = highpass_fast(noise(0.18, 51), 3000.0) * env(int(RATE * 0.18), 0.0005, 1.0, 1.6)
    write("gun_sniper", mix(gunshot(52, 120.0, 0.85, 4200.0) * 1.0, whip * 0.5))
    # Machine gun: tighter than the uzi, meant to be fired in bursts.
    write("gun_mg", gunshot(61, 170.0, 0.24, 5600.0))


def build_melee() -> None:
    print("melee")
    # Fist on a body: a low thud with almost no high end.
    write("melee_hit", mix(
        lowpass_fast(noise(0.10, 71), 420.0) * env(int(RATE * 0.10), 0.001, 1.0, 3.5) * 0.9,
        sweep(0.09, 190.0, 70.0) * env(int(RATE * 0.09), 0.001, 1.0, 3.0) * 0.7))
    # Fist on air: a whoosh. Band-passed noise that rises then falls.
    whoosh = lowpass_fast(highpass_fast(noise(0.16, 72), 500.0), 2600.0)
    write("melee_swing", whoosh * env(int(RATE * 0.16), 0.02, 1.0, 2.2) * 0.55)
    # Knife: brighter, thinner, faster.
    write("knife_swing", lowpass_fast(highpass_fast(noise(0.12, 73), 1400.0), 5200.0)
          * env(int(RATE * 0.12), 0.008, 1.0, 2.6) * 0.5)
    write("knife_hit", mix(
        lowpass_fast(noise(0.12, 74), 900.0) * env(int(RATE * 0.12), 0.001, 1.0, 4.0) * 0.8,
        sweep(0.10, 320.0, 110.0) * env(int(RATE * 0.10), 0.001, 1.0, 3.0) * 0.5))


def build_impacts() -> None:
    print("impacts")
    # Bullet hitting brick: a short, dry, gritty tick.
    write("impact_brick", mix(
        highpass_fast(noise(0.07, 81), 1200.0) * env(int(RATE * 0.07), 0.0004, 1.0, 4.5) * 0.85,
        lowpass_fast(noise(0.09, 82), 600.0) * env(int(RATE * 0.09), 0.002, 1.0, 3.0) * 0.4))
    # Bullet on sheet metal: a pitched ring on top of the tick.
    write("impact_metal", mix(
        highpass_fast(noise(0.05, 83), 2000.0) * env(int(RATE * 0.05), 0.0003, 1.0, 5.0) * 0.7,
        sine(0.30, 2400.0) * env(int(RATE * 0.30), 0.001, 1.0, 5.5) * 0.28,
        sine(0.30, 3650.0) * env(int(RATE * 0.30), 0.001, 1.0, 6.5) * 0.16))
    # Bullet in flesh - deliberately unpleasant, low and wet.
    write("impact_flesh", mix(
        lowpass_fast(noise(0.10, 84), 800.0) * env(int(RATE * 0.10), 0.001, 1.0, 3.0) * 0.9,
        sweep(0.09, 150.0, 60.0) * env(int(RATE * 0.09), 0.001, 1.0, 2.6) * 0.55))
    # Shell casing on road: two bright ticks, the second quieter and later.
    casing = highpass_fast(noise(0.03, 85), 3200.0) * env(int(RATE * 0.03), 0.0004, 1.0, 6.0)
    write("shell_road", mix(casing * 0.8, at(casing * 0.35, 0.085), at(casing * 0.15, 0.16)))
    # Glass breaking.
    shards = mix(*[at(highpass_fast(noise(0.05, 90 + i), 2600.0)
                      * env(int(RATE * 0.05), 0.0005, 1.0, 5.0) * (0.5 / (i + 1)), i * 0.021)
                   for i in range(8)])
    write("glass_break", mix(shards, lowpass_fast(noise(0.25, 99), 1400.0)
                             * env(int(RATE * 0.25), 0.002, 1.0, 2.6) * 0.4))


def build_body() -> None:
    print("body")
    # Footstep: heel strike plus a little grit. This is the sound the player hears most, so it
    # is the one that must not be annoying - short, dry, and quiet.
    write("step_concrete", mix(
        lowpass_fast(noise(0.06, 101), 1600.0) * env(int(RATE * 0.06), 0.001, 1.0, 5.0) * 0.55,
        sweep(0.05, 120.0, 70.0) * env(int(RATE * 0.05), 0.001, 1.0, 4.0) * 0.3), peak=0.6)
    # Grunt on taking a hit - a short voiced vowel, filtered noise through two formants.
    def grunt(seed: int, f0: float) -> np.ndarray:
        src = sweep(0.22, f0, f0 * 0.72) + 0.35 * noise(0.22, seed)
        f1 = lowpass_fast(highpass_fast(src, 380.0), 720.0)
        f2 = lowpass_fast(highpass_fast(src, 1000.0), 1500.0)
        return (f1 * 0.9 + f2 * 0.35) * env(int(RATE * 0.22), 0.006, 1.0, 2.4)
    write("grunt_hit", grunt(111, 150.0))
    write("grunt_hurt", grunt(112, 128.0))
    # Body falling to the ground.
    write("body_fall", mix(
        lowpass_fast(noise(0.26, 113), 500.0) * env(int(RATE * 0.26), 0.002, 1.0, 3.0) * 0.9,
        sweep(0.22, 110.0, 48.0) * env(int(RATE * 0.22), 0.002, 1.0, 2.4) * 0.6))


def build_car() -> None:
    print("car")
    # Engine idle: a low firing frequency with its harmonics, plus mechanical noise. A four
    # cylinder at idle fires about 30 times a second, which is the 30 Hz fundamental here.
    def engine(f0: float, seconds: float, rough: float = 1.0) -> np.ndarray:
        tt = _t(seconds)
        base = (np.sin(2 * math.pi * f0 * tt)
                + 0.5 * np.sin(2 * math.pi * f0 * 2 * tt)
                + 0.28 * np.sin(2 * math.pi * f0 * 3 * tt)
                + 0.14 * np.sin(2 * math.pi * f0 * 5 * tt))
        wobble = 1.0 + 0.05 * np.sin(2 * math.pi * 3.1 * tt)
        mech = lowpass_fast(noise(seconds, 121), 900.0) * 0.22 * rough
        return (base * wobble + mech) * env(len(tt), 0.05, 1.0, 0.0)
    write("engine_idle", engine(30.0, 1.2), peak=0.7)
    write("engine_rev", engine(52.0, 1.0), peak=0.7)
    # Tyre screech: narrow-band noise around 1.6 kHz with a slow pitch drift.
    tt = _t(1.0)
    band = lowpass_fast(highpass_fast(noise(1.0, 131), 1300.0), 2100.0)
    write("tyre_screech", band * (0.7 + 0.3 * np.sin(2 * math.pi * 5.0 * tt))
          * env(len(tt), 0.04, 1.0, 1.2) * 0.8)
    # Door open/close: a latch click then a hollow clunk.
    latch = highpass_fast(noise(0.03, 141), 2200.0) * env(int(RATE * 0.03), 0.0004, 1.0, 5.0)
    clunk = mix(lowpass_fast(noise(0.16, 142), 700.0) * env(int(RATE * 0.16), 0.002, 1.0, 3.2),
                sweep(0.14, 180.0, 90.0) * 0.5)
    write("car_door", mix(latch * 0.7, at(clunk * 0.9, 0.02)))
    write("horn", mix(sine(0.55, 392.0) + 0.6 * sine(0.55, 494.0))
          * env(int(RATE * 0.55), 0.01, 1.0, 0.35) * 0.55)


def build_world() -> None:
    print("world")
    # City ambience: distant traffic (dark noise) plus a wind layer and occasional far horns.
    tt = _t(6.0)
    traffic = lowpass_fast(noise(6.0, 151), 260.0) * 0.55
    wind = lowpass_fast(noise(6.0, 152), 700.0) * (0.22 + 0.1 * np.sin(2 * math.pi * 0.18 * tt))
    far = mix(*[at(lowpass_fast(mix(sine(0.4, 380.0 + i * 30), sine(0.4, 470.0 + i * 20)),
                                900.0) * env(int(RATE * 0.4), 0.02, 1.0, 2.0) * 0.05, s)
                for i, s in enumerate((0.7, 2.4, 4.1))])
    write("amb_city", mix(traffic, wind, far), peak=0.6)
    # A single bird chirp: a fast frequency slide, repeated.
    def chirp(seed: int, f0: float) -> np.ndarray:
        c = sweep(0.06, f0, f0 * 1.9) * env(int(RATE * 0.06), 0.003, 1.0, 2.0)
        return mix(c, at(c * 0.7, 0.09), at(c * 0.5, 0.15))
    write("bird_chirp", chirp(161, 2100.0), peak=0.5)
    # Butterfly/wing flutter - very quiet, very high; only audible up close.
    flutter = highpass_fast(noise(0.5, 171), 2400.0)
    rate = 18.0
    ampmod = (0.5 + 0.5 * np.sin(2 * math.pi * rate * _t(0.5))) ** 3
    write("wing_flutter", flutter * ampmod * 0.35, peak=0.4)
    # Thunder, for weather.
    write("thunder", mix(
        lowpass_fast(noise(3.0, 181), 180.0, 2) * env(int(RATE * 3.0), 0.25, 1.0, 1.3) * 0.95,
        lowpass_fast(noise(1.2, 182), 700.0) * env(int(RATE * 1.2), 0.01, 1.0, 2.2) * 0.4),
        peak=0.8)
    # Rain on a street: dense high noise, slowly varying.
    r = highpass_fast(noise(4.0, 191), 1200.0)
    write("rain", r * (0.55 + 0.15 * np.sin(2 * math.pi * 0.3 * _t(4.0))) * 0.5, peak=0.5)


def build_ui() -> None:
    print("ui")
    # Phone ring: the game's signature sound. Two tones alternating, like a ringback.
    def beep(f: float, seconds: float) -> np.ndarray:
        return (sine(seconds, f) + 0.3 * sine(seconds, f * 2)) * env(int(RATE * seconds), 0.005, 1.0, 0.5)
    write("phone_ring", mix(beep(440.0, 0.35), at(beep(480.0, 0.35), 0.4),
                            at(beep(440.0, 0.35), 1.1), at(beep(480.0, 0.35), 1.5)), peak=0.6)
    # Objective complete: a short rising major third.
    write("ui_complete", mix(sine(0.12, 660.0) * env(int(RATE * 0.12), 0.004, 1.0, 1.5),
                             at(sine(0.28, 880.0) * env(int(RATE * 0.28), 0.004, 1.0, 1.8), 0.1)),
          peak=0.55)
    # Objective advance: a soft tick.
    write("ui_tick", sine(0.06, 1200.0) * env(int(RATE * 0.06), 0.002, 1.0, 4.0), peak=0.45)
    # Failure sting.
    write("ui_fail", mix(sweep(0.7, 320.0, 110.0) * env(int(RATE * 0.7), 0.006, 1.0, 1.4),
                         lowpass_fast(noise(0.7, 201), 500.0) * env(int(RATE * 0.7), 0.02, 1.0, 1.6) * 0.35),
          peak=0.6)


def main() -> int:
    os.makedirs(OUT, exist_ok=True)
    build_weapons()
    build_melee()
    build_impacts()
    build_body()
    build_car()
    build_world()
    build_ui()
    total = sum(os.path.getsize(os.path.join(OUT, f)) for f in os.listdir(OUT) if f.endswith(".wav"))
    print(f"\n{len([f for f in os.listdir(OUT) if f.endswith('.wav')])} sounds, {total//1024} KB total")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
