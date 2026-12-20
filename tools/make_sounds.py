#!/usr/bin/env python3
"""Synthesises every sound in audio/ from code, so the game needs no sound
files from anywhere else and anyone can tweak them.

    python3 tools/make_sounds.py        # writes audio/*.wav

Pure standard library (no numpy). Loops are crossfaded end-into-start so they
repeat without a click. Re-run after editing; Godot re-imports on next launch.
"""
import math
import os
import random
import struct
import wave

SR = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "audio")


def lowpass(xs, fc):
    a = 1.0 - math.exp(-2.0 * math.pi * fc / SR)
    y, out = 0.0, []
    for x in xs:
        y += a * (x - y)
        out.append(y)
    return out


def highpass(xs, fc):
    lp = lowpass(xs, fc)
    return [x - l for x, l in zip(xs, lp)]


def sweep_lowpass(xs, fc_at):
    """Lowpass whose cutoff follows fc_at(t) -- for whooshes."""
    y, out = 0.0, []
    for i, x in enumerate(xs):
        a = 1.0 - math.exp(-2.0 * math.pi * fc_at(i / SR) / SR)
        y += a * (x - y)
        out.append(y)
    return out


def noise(n, rng):
    return [rng.uniform(-1.0, 1.0) for _ in range(n)]


def loopify(xs, fade_s):
    """Crossfade the last `fade_s` seconds into the start; returns the loop."""
    f = int(fade_s * SR)
    body = xs[: len(xs) - f]
    tail = xs[len(xs) - f :]
    for i in range(f):
        t = i / f
        body[i] = body[i] * t + tail[i] * (1.0 - t)
    return body


def normalize(xs, peak=0.8):
    m = max(1e-9, max(abs(x) for x in xs))
    return [x * peak / m for x in xs]


def write(name, xs):
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(
            struct.pack("<h", int(max(-1.0, min(1.0, x)) * 32767)) for x in xs))
    print("wrote", os.path.relpath(path))


def env(t, attack, decay):
    return min(1.0, t / attack) * math.exp(-t / decay) if attack > 0 else math.exp(-t / decay)


def wind(rng):
    n = int(3.5 * SR)
    base = lowpass(noise(n, rng), 380)
    airy = highpass(lowpass(noise(n, rng), 1400), 600)
    xs = [(b * 2.2 + a * 0.6) * (0.75 + 0.25 * math.sin(2 * math.pi * 0.4 * i / SR))
          for i, (b, a) in enumerate(zip(base, airy))]
    return normalize(loopify(xs, 0.5), 0.7)


def rain(rng):
    n = int(3.5 * SR)
    hiss = highpass(noise(n, rng), 2500)
    xs = [h * 0.35 for h in hiss]
    # Individual drops: tiny clicks.
    for _ in range(900):
        at = rng.randrange(n - 200)
        amp = rng.uniform(0.2, 0.9)
        for k in range(120):
            xs[at + k] += amp * math.exp(-k / 18.0) * rng.uniform(-1, 1)
    xs = lowpass(xs, 7000)
    return normalize(loopify(xs, 0.5), 0.6)


def drone():
    # Every frequency fits a whole number of cycles in 6 s, so it loops clean.
    n = 6 * SR
    freqs = [(247 / 6, 0.5), (330 / 6, 1.0), (495 / 6, 0.6), (661 / 6, 0.35), (991 / 6, 0.12)]
    xs = []
    for i in range(n):
        t = i / SR
        wob = 0.8 + 0.2 * math.sin(2 * math.pi * t / 6.0)
        xs.append(wob * sum(a * math.sin(2 * math.pi * f * t) for f, a in freqs))
    return normalize(xs, 0.6)


def drip(rng):
    n = int(0.6 * SR)
    xs, ph = [], 0.0
    for i in range(n):
        t = i / SR
        f = 900 + 1300 * math.exp(-t / 0.02)
        ph += 2 * math.pi * f / SR
        xs.append(math.sin(ph) * env(t, 0.001, 0.05))
    # A faint cave echo.
    d = int(0.13 * SR)
    for i in range(n - 1, d - 1, -1):
        xs[i] += xs[i - d] * 0.35
    return normalize(xs, 0.6)


def thunder(rng):
    n = int(4.0 * SR)
    crack = sweep_lowpass(noise(n, rng), lambda t: 200 + 2500 * math.exp(-t / 0.08))
    rumble = lowpass(lowpass(noise(n, rng), 160), 120)
    xs = []
    for i in range(n):
        t = i / SR
        swell = 1.0 + 0.6 * math.sin(2 * math.pi * 0.9 * t + 1.0) * math.exp(-t / 1.5)
        xs.append(crack[i] * 1.6 * math.exp(-t / 0.25) + rumble[i] * 9.0 * env(t, 0.05, 1.3) * swell)
    return normalize(xs, 0.85)


def fireball(rng):
    """A game fireball: a fast "fwoosh" of rushing air, a low rumble under it
    and fire crackle on top. Has its own generator so retuning it never
    changes the sounds made after it."""
    noise(int(0.5 * SR), rng)            # keep the shared sequence as it was
    r = random.Random(4242)
    n = int(0.65 * SR)
    # Rush: cutoff jumps up fast and falls slowly -- the air being shoved.
    def fc(t):
        return 450 + 3200 * math.exp(-t / 0.12) * min(t / 0.025, 1.0)
    rush = sweep_lowpass(noise(n, r), fc)
    # Rumble: heavy low noise, the body of the flame.
    rumble = lowpass(lowpass(noise(n, r), 160), 160)
    # Crackle: sparse pops, highpassed so they spit.
    pops = [0.0] * n
    for _ in range(70):
        at = int(r.uniform(0.0, 0.45) * SR)
        amp = r.uniform(0.4, 1.0) * math.exp(-at / SR / 0.2)
        for k in range(min(90, n - at)):
            pops[at + k] += amp * math.exp(-k / 14.0) * (1 if k % 2 else -1)
    crackle = highpass(pops, 1800)
    xs = []
    for i in range(n):
        t = i / SR
        thump = math.sin(2 * math.pi * (95 - 45 * t) * t) * env(t, 0.004, 0.06)
        x = rush[i] * 1.6 * env(t, 0.012, 0.16) \
            + rumble[i] * 9.0 * env(t, 0.02, 0.22) \
            + crackle[i] * 0.5 \
            + thump * 0.6
        xs.append(math.tanh(1.8 * x))    # saturate: warmer, louder
    return normalize(xs, 0.75)


def kill(rng):
    n = int(0.5 * SR)
    xs, ph = [], 0.0
    for i in range(n):
        t = i / SR
        f = 260 + 700 * math.exp(-t / 0.09)          # goblin squeal, falling
        ph += 2 * math.pi * f / SR
        squeal = math.tanh(2.5 * math.sin(ph)) * env(t, 0.005, 0.12) * 0.6
        thump = math.sin(2 * math.pi * 70 * t) * env(t, 0.002, 0.07)
        xs.append(squeal + thump)
    xs = [x + c * 0.15 * math.exp(-i / 600) for i, (x, c) in enumerate(zip(xs, noise(n, rng)))]
    return normalize(xs, 0.8)


def hit(rng):
    n = int(0.3 * SR)
    nz = noise(n, rng)
    xs = []
    for i in range(n):
        t = i / SR
        xs.append(math.sin(2 * math.pi * 85 * t) * env(t, 0.002, 0.06)
                  + nz[i] * 0.8 * math.exp(-t / 0.012))
    return normalize(lowpass(xs, 3000), 0.85)


def fall(rng):
    n = int(0.9 * SR)
    xs, ph = [], 0.0
    for i in range(n):
        t = i / SR
        f = 520 * math.exp(-t * 1.9) + 70
        ph += 2 * math.pi * f / SR
        trem = 0.75 + 0.25 * math.sin(2 * math.pi * 11 * t)
        xs.append(math.sin(ph) * trem * env(t, 0.01, 0.45))
    return normalize(xs, 0.6)


def main():
    rng = random.Random(1337)   # fixed: same sounds every run
    write("wind_loop", wind(rng))
    write("rain_loop", rain(rng))
    write("drone_loop", drone())
    write("drip", drip(rng))
    write("thunder", thunder(rng))
    write("fireball", fireball(rng))
    write("kill", kill(rng))
    write("hit", hit(rng))
    write("fall", fall(rng))


if __name__ == "__main__":
    main()
